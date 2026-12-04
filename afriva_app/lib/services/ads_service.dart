import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/json.dart';
import 'ads_platform.dart';
import 'ads_platform_stub.dart' if (dart.library.io) 'ads_platform_max.dart';

export 'ads_platform.dart' show RewardedResult;

/// VAST pre-roll settings (`vast` in `GET /ads/config`), played with Google IMA.
class VastConfig {
  const VastConfig({this.enabled = false, this.tagUrl = '', this.skipAfter = 5});

  static const off = VastConfig();

  final bool enabled;
  final String tagUrl;

  /// Seconds before the viewer may skip (0 = right away).
  final int skipAfter;

  bool get active => enabled && tagUrl.isNotEmpty;

  factory VastConfig.fromJson(Json j) => VastConfig(
        enabled: asBool(j['enabled']),
        tagUrl: asString(j['tag_url']).trim(),
        skipAfter: j['skip_after'] == null ? 5 : asInt(j['skip_after']),
      );

  /// [tagUrl] with the common cache-buster macros filled in.
  String tagFor({int? random}) {
    final r = '${random ?? DateTime.now().millisecondsSinceEpoch}';
    return tagUrl
        .replaceAll('[CACHEBUSTER]', r)
        .replaceAll('%%CACHEBUSTER%%', r)
        .replaceAll('[TIMESTAMP]', r)
        .replaceAll('{CACHEBUSTER}', r);
  }
}

/// `GET /ads/config` payload (the AdSense / Adsterra / ads.txt parts are web-only).
///
/// The app serves rewarded + interstitial ads through AppLovin MAX (Unity Ads
/// and other networks mediated by MAX). `app_network: admob` is no longer
/// supported by the app: it then shows no rewarded / interstitial ads.
class AdsConfig {
  const AdsConfig({
    this.enabled = false,
    this.network = 'applovin',
    this.sdkKey = '',
    this.androidRewarded = '',
    this.androidInterstitial = '',
    this.iosRewarded = '',
    this.iosInterstitial = '',
    this.rewardedUnlockEnabled = false,
    this.rewardedPerDay = 0,
    this.interstitialEveryEpisodes = 0,
    this.interstitialMinMinutes = 0,
    this.vast = VastConfig.off,
  });

  /// No ads at all (also used when the endpoint fails).
  static const disabled = AdsConfig();

  final bool enabled;
  final String network;

  /// AppLovin MAX SDK key ('' = the SDK is never started).
  final String sdkKey;
  final String androidRewarded;
  final String androidInterstitial;
  final String iosRewarded;
  final String iosInterstitial;
  final bool rewardedUnlockEnabled;
  final int rewardedPerDay;

  /// 0 turns interstitials off.
  final int interstitialEveryEpisodes;
  final int interstitialMinMinutes;
  final VastConfig vast;

  /// Whether the MAX SDK has anything to do.
  bool get maxEnabled => enabled && network == 'applovin' && sdkKey.isNotEmpty;

  factory AdsConfig.fromJson(Json j) {
    final max = asMap(j['applovin']);
    final android = asMap(max['android']);
    final ios = asMap(max['ios']);
    final rewarded = asMap(j['rewarded_unlock']);
    final inter = asMap(j['interstitial']);
    final network = asString(j['app_network']).trim();
    return AdsConfig(
      enabled: asBool(j['enabled']),
      network: network.isEmpty ? 'applovin' : network,
      sdkKey: asString(max['sdk_key']).trim(),
      androidRewarded: asString(android['rewarded']).trim(),
      androidInterstitial: asString(android['interstitial']).trim(),
      iosRewarded: asString(ios['rewarded']).trim(),
      iosInterstitial: asString(ios['interstitial']).trim(),
      rewardedUnlockEnabled: asBool(rewarded['enabled']),
      rewardedPerDay: asInt(rewarded['per_day']),
      interstitialEveryEpisodes: asInt(inter['every_episodes']),
      interstitialMinMinutes: asInt(inter['min_minutes']),
      vast: VastConfig.fromJson(asMap(j['vast'])),
    );
  }

  /// Rewarded MAX unit for [os] ('' = none).
  String rewardedUnit(TargetPlatform os) {
    if (!maxEnabled || !rewardedUnlockEnabled) return '';
    return os == TargetPlatform.iOS ? iosRewarded : androidRewarded;
  }

  /// Interstitial MAX unit for [os] ('' = none).
  String interstitialUnit(TargetPlatform os) {
    if (!maxEnabled || interstitialEveryEpisodes <= 0) return '';
    return os == TargetPlatform.iOS ? iosInterstitial : androidInterstitial;
  }
}

/// Pacing rule for interstitials (pure, so it is unit tested):
/// at most one every [everyEpisodes] episode switches AND at least
/// [minMinutes] since the last one (or since the session started), never
/// for VIP viewers, never when switched off (`everyEpisodes <= 0`). Since
/// switches are counted from zero, the first episode of a session never
/// gets one.
bool interstitialDue({
  required int switchesSinceLast,
  required int everyEpisodes,
  required int minMinutes,
  required DateTime now,
  required DateTime since,
  required bool vip,
}) {
  if (vip || everyEpisodes <= 0) return false;
  if (switchesSinceLast < everyEpisodes) return false;
  return now.difference(since) >= Duration(minutes: minMinutes < 0 ? 0 : minMinutes);
}

/// Pre-roll pacing on the For You feed (pure, so it is unit tested): the
/// feed autoplays on every swipe, so at most one pre-roll every [every]
/// feed videos, never on the first ones of a session.
bool feedPrerollDue({required int viewsSinceLast, int every = 3}) => viewsSinceLast >= every;

/// Ads for the app: config, AppLovin MAX start (lazy), rewarded "watch an ad
/// to unlock", very sparse interstitials between episodes and the VAST
/// pre-roll pacing.
///
/// No banners, no app-open ads, nothing for VIP subscribers.
class AdsService {
  AdsService(
    this._api, {
    AdsPlatform? platform,
    TargetPlatform? os,
    bool detectOs = true,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        _os = os ?? (detectOs ? _currentOs() : null) {
    _platform = _os == null ? const NoAdsPlatform() : (platform ?? createMaxAdsPlatform());
    _sessionStart = _clock();
  }

  static const _configMaxAge = Duration(minutes: 30);
  static const _configRetryAfter = Duration(minutes: 2);

  final ApiClient _api;
  final DateTime Function() _clock;

  /// Android or iOS; null where the ads SDKs do not exist (web, desktop).
  final TargetPlatform? _os;
  late final AdsPlatform _platform;
  late final DateTime _sessionStart;

  AdsConfig _config = AdsConfig.disabled;
  DateTime? _configAt;
  bool _configOk = false;
  Future<AdsConfig>? _configLoading;
  Future<bool>? _ready;
  String? _userId;

  int _switches = 0;
  DateTime? _lastInterstitial;

  /// Episodes that already had a pre-roll (or were just unlocked with a
  /// rewarded ad) this session.
  final _prerolled = <int>{};
  int _feedViewsSinceLast = 0;

  /// True while a full-screen ad covers the app; the player pauses meanwhile.
  final fullScreenAdShowing = ValueNotifier<bool>(false);

  static TargetPlatform? _currentOs() {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => TargetPlatform.android,
      TargetPlatform.iOS => TargetPlatform.iOS,
      _ => null,
    };
  }

  bool get supported => _os != null;
  AdsConfig get currentConfig => _config;

  /// Fetched once per app session, refreshed when older than 30 minutes.
  /// A failed fetch means "no ads" (retried a little later).
  Future<AdsConfig> config() {
    final at = _configAt;
    final maxAge = _configOk ? _configMaxAge : _configRetryAfter;
    if (at != null && _clock().difference(at) < maxAge) return Future.value(_config);
    return _configLoading ??= _fetchConfig().whenComplete(() => _configLoading = null);
  }

  Future<AdsConfig> _fetchConfig() async {
    try {
      _config = AdsConfig.fromJson(asMap(await _api.get('/ads/config')));
      _configOk = true;
    } catch (e) {
      _config = AdsConfig.disabled;
      _configOk = false;
    }
    _configAt = _clock();
    return _config;
  }

  /// MAX SDK start, once and only when an SDK key is configured; never throws.
  Future<bool> _ensureReady() async {
    final c = await config();
    if (!c.maxEnabled) return false;
    return _ready ??= _platform.initialize(c.sdkKey).then((ok) {
      if (!ok) _ready = null;
      final uid = _userId;
      if (ok && uid != null) _platform.setUserId(uid);
      return ok;
    }, onError: (Object _) {
      _ready = null;
      return false;
    });
  }

  /// The signed-in Afriva user id, passed to MAX as its user id ({USER_ID}
  /// in the S2S reward callback). Null when signed out.
  void setUser(int? userId) {
    final id = userId == null ? null : '$userId';
    if (id == _userId) return;
    _userId = id;
    if (id != null && _ready != null) _platform.setUserId(id);
  }

  /// Called a few seconds after launch: fetches the (small, cached) config
  /// only. The MAX SDK itself starts later, when the player first needs it.
  Future<void> warmUp() async {
    if (!supported) return;
    await config();
  }

  /// Called when the player opens: starts MAX in the background when ads are on.
  void warmUpSdk() {
    if (!supported) return;
    _ensureReady();
  }

  // ---------------------------------------------------------------- rewarded

  Future<String> _rewardedUnit() async {
    final os = _os;
    if (os == null) return '';
    return (await config()).rewardedUnit(os);
  }

  /// Whether "watch an ad to unlock" can be offered right now. Starts
  /// loading the ad so it is ready by the time the viewer taps.
  Future<bool> prepareRewarded() async {
    if (!supported) return false;
    final unit = await _rewardedUnit();
    if (unit.isEmpty || !await _ensureReady()) return false;
    unawaited(_platform.loadRewarded(unit));
    return true;
  }

  /// Loads (if needed) and shows the rewarded ad for [episodeId], with the
  /// S2S callback data: user id = [userId], custom data `episode:<id>`.
  Future<RewardedResult> showRewardedForEpisode({
    required int episodeId,
    required int userId,
    Duration loadTimeout = const Duration(seconds: 15),
  }) async {
    if (!supported) return RewardedResult.failed;
    final unit = await _rewardedUnit();
    if (unit.isEmpty || !await _ensureReady()) return RewardedResult.failed;
    final loaded = await _platform.loadRewarded(unit).timeout(loadTimeout, onTimeout: () => false);
    if (!loaded) return RewardedResult.failed;
    fullScreenAdShowing.value = true;
    try {
      final r = await _platform.showRewarded(unitId: unit, userId: '$userId', customData: 'episode:$episodeId');
      // Just watched an ad for it: no pre-roll on top.
      if (r == RewardedResult.earned) _prerolled.add(episodeId);
      return r;
    } catch (_) {
      return RewardedResult.failed;
    } finally {
      fullScreenAdShowing.value = false;
    }
  }

  // ------------------------------------------------------------ interstitial

  /// Call when the viewer moves to the next / previous episode in the
  /// player. Counts the switch and, when pacing allows, shows an
  /// interstitial (completes once it is closed). Returns whether one showed.
  Future<bool> onEpisodeSwitch({required bool vip, bool targetLocked = false}) async {
    if (!supported || vip) return false;
    _switches++;
    final os = _os!;
    final c = await config();
    final unit = c.interstitialUnit(os);
    if (unit.isEmpty) return false;
    final now = _clock();
    final due = interstitialDue(
      switchesSinceLast: _switches,
      everyEpisodes: c.interstitialEveryEpisodes,
      minMinutes: c.interstitialMinMinutes,
      now: now,
      since: _lastInterstitial ?? _sessionStart,
      vip: vip,
    );
    if (!due) {
      // Get one ready shortly before it may be shown.
      if (_switches >= c.interstitialEveryEpisodes - 1) _preloadInterstitial(unit);
      return false;
    }
    // A paywall is about to open on a locked episode: not on top of that.
    if (targetLocked || fullScreenAdShowing.value) return false;
    if (!_platform.hasInterstitial) {
      _preloadInterstitial(unit);
      return false;
    }
    fullScreenAdShowing.value = true;
    try {
      final shown = await _platform.showInterstitial();
      if (shown) {
        _switches = 0;
        _lastInterstitial = _clock();
      }
      return shown;
    } catch (_) {
      return false;
    } finally {
      fullScreenAdShowing.value = false;
    }
  }

  void _preloadInterstitial(String unit) {
    _ensureReady().then((ok) {
      if (ok) _platform.loadInterstitial(unit);
    });
  }

  // ------------------------------------------------------------ VAST pre-roll

  /// The pre-roll to play before [episodeId] starts, or null for none.
  ///
  /// At most once per episode per session, never for VIP, never right after
  /// a rewarded unlock of that episode, never while another full-screen ad
  /// shows. On the For You feed ([feed]) at most once every 3 videos. Only
  /// uses the config already fetched (or arriving within [wait]), so a slow
  /// config request never holds the episode back.
  Future<VastConfig?> prerollFor(
    int episodeId, {
    required bool vip,
    bool feed = false,
    Duration wait = const Duration(milliseconds: 800),
  }) async {
    if (!supported || vip) return null;
    if (feed) _feedViewsSinceLast++;
    if (_prerolled.contains(episodeId) || fullScreenAdShowing.value) return null;
    final c = await config().timeout(wait, onTimeout: () => AdsConfig.disabled);
    if (!c.enabled || !c.vast.active || fullScreenAdShowing.value) return null;
    // An interstitial just played: not another ad straight after it.
    final last = _lastInterstitial;
    if (last != null && _clock().difference(last) < const Duration(minutes: 1)) return null;
    if (feed && !feedPrerollDue(viewsSinceLast: _feedViewsSinceLast)) return null;
    _prerolled.add(episodeId);
    if (feed) _feedViewsSinceLast = 0;
    return c.vast;
  }
}
