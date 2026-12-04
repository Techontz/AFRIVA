import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/foundation.dart';

import 'ads_platform.dart';

AdsPlatform createMaxAdsPlatform() => MaxAdsPlatform();

/// [AdsPlatform] backed by the AppLovin MAX plugin (Android / iOS only).
/// Unity Ads (and any other network switched on in the MAX dashboard) is
/// served through MAX mediation; the adapters are native dependencies only.
///
/// MAX has one listener per ad format, so events are routed by ad unit id.
class MaxAdsPlatform implements AdsPlatform {
  Future<bool>? _init;
  bool _listening = false;

  // Rewarded
  String? _rewardedUnit;
  bool _rewardedReady = false;
  Completer<bool>? _rewardedLoading;
  Completer<RewardedResult>? _rewardedShowing;
  bool _earned = false;

  // Interstitial
  String? _interstitialUnit;
  bool _interstitialReady = false;
  Completer<bool>? _interstitialLoading;
  Completer<bool>? _interstitialShowing;

  @override
  Future<bool> initialize(String sdkKey) {
    if (sdkKey.isEmpty) return Future.value(false);
    return _init ??= _initialize(sdkKey).then((ok) {
      if (!ok) _init = null; // Try again next time (e.g. offline at start).
      return ok;
    }, onError: (Object e) {
      _init = null;
      debugPrint('[ads] MAX init failed: $e');
      return false;
    });
  }

  Future<bool> _initialize(String sdkKey) async {
    _listen();
    if (kDebugMode) AppLovinMAX.setVerboseLogging(true);
    final conf = await AppLovinMAX.initialize(sdkKey);
    return conf != null;
  }

  @override
  void setUserId(String userId) {
    try {
      AppLovinMAX.setUserId(userId);
    } catch (_) {}
  }

  void _listen() {
    if (_listening) return;
    _listening = true;
    AppLovinMAX.setRewardedAdListener(RewardedAdListener(
      onAdLoadedCallback: (ad) {
        if (ad.adUnitId != _rewardedUnit) return;
        _rewardedReady = true;
        _complete(_rewardedLoading, true);
        _rewardedLoading = null;
      },
      onAdLoadFailedCallback: (unit, e) {
        debugPrint('[ads] rewarded failed to load: ${e.code} ${e.message}');
        if (unit != _rewardedUnit) return;
        _rewardedReady = false;
        _complete(_rewardedLoading, false);
        _rewardedLoading = null;
      },
      onAdDisplayedCallback: (_) {},
      onAdDisplayFailedCallback: (ad, e) {
        debugPrint('[ads] rewarded failed to show: ${e.code} ${e.message}');
        _rewardedReady = false;
        _complete(_rewardedShowing, RewardedResult.failed);
      },
      onAdClickedCallback: (_) {},
      onAdReceivedRewardCallback: (_, _) => _earned = true,
      onAdHiddenCallback: (_) async {
        _rewardedReady = false;
        // The reward callback can trail the dismissal by a moment.
        if (!_earned) await Future<void>.delayed(const Duration(milliseconds: 300));
        _complete(_rewardedShowing, _earned ? RewardedResult.earned : RewardedResult.dismissed);
      },
    ));
    AppLovinMAX.setInterstitialListener(InterstitialListener(
      onAdLoadedCallback: (ad) {
        if (ad.adUnitId != _interstitialUnit) return;
        _interstitialReady = true;
        _complete(_interstitialLoading, true);
        _interstitialLoading = null;
      },
      onAdLoadFailedCallback: (unit, e) {
        debugPrint('[ads] interstitial failed to load: ${e.code} ${e.message}');
        if (unit != _interstitialUnit) return;
        _interstitialReady = false;
        _complete(_interstitialLoading, false);
        _interstitialLoading = null;
      },
      onAdDisplayedCallback: (_) {},
      onAdDisplayFailedCallback: (_, _) {
        _interstitialReady = false;
        _complete(_interstitialShowing, false);
      },
      onAdClickedCallback: (_) {},
      onAdHiddenCallback: (_) {
        _interstitialReady = false;
        _complete(_interstitialShowing, true);
      },
    ));
  }

  static void _complete<T>(Completer<T>? c, T value) {
    if (c != null && !c.isCompleted) c.complete(value);
  }

  @override
  Future<bool> loadRewarded(String unitId) async {
    if (_init == null) return false;
    if (_rewardedUnit == unitId && _rewardedReady) {
      // MAX may expire an ad; trust the SDK's answer.
      if (await AppLovinMAX.isRewardedAdReady(unitId) ?? false) return true;
      _rewardedReady = false;
    }
    final inflight = _rewardedLoading;
    if (inflight != null && _rewardedUnit == unitId) return inflight.future;
    _complete(inflight, false);
    _rewardedUnit = unitId;
    final c = _rewardedLoading = Completer<bool>();
    try {
      AppLovinMAX.loadRewardedAd(unitId);
    } catch (_) {
      _complete(c, false);
      _rewardedLoading = null;
    }
    return c.future;
  }

  @override
  Future<RewardedResult> showRewarded({
    required String unitId,
    required String userId,
    required String customData,
  }) async {
    if (_rewardedUnit != unitId || !(await AppLovinMAX.isRewardedAdReady(unitId) ?? false)) {
      return RewardedResult.failed;
    }
    _earned = false;
    final result = _rewardedShowing = Completer<RewardedResult>();
    try {
      // {USER_ID} in the S2S callback.
      AppLovinMAX.setUserId(userId);
      // {CUSTOM_DATA} in the S2S callback: "episode:<id>".
      AppLovinMAX.showRewardedAd(unitId, customData: customData);
    } catch (_) {
      _complete(result, RewardedResult.failed);
    }
    return result.future.whenComplete(() => _rewardedShowing = null);
  }

  @override
  bool get hasInterstitial => _interstitialReady && _interstitialUnit != null;

  @override
  Future<bool> loadInterstitial(String unitId) {
    if (_init == null) return Future.value(false);
    if (_interstitialUnit == unitId && _interstitialReady) return Future.value(true);
    final inflight = _interstitialLoading;
    if (inflight != null && _interstitialUnit == unitId) return inflight.future;
    _complete(inflight, false);
    _interstitialUnit = unitId;
    final c = _interstitialLoading = Completer<bool>();
    try {
      AppLovinMAX.loadInterstitial(unitId);
    } catch (_) {
      _complete(c, false);
      _interstitialLoading = null;
    }
    return c.future;
  }

  @override
  Future<bool> showInterstitial() async {
    final unit = _interstitialUnit;
    if (unit == null || !_interstitialReady) return false;
    if (!(await AppLovinMAX.isInterstitialReady(unit) ?? false)) {
      _interstitialReady = false;
      return false;
    }
    _interstitialReady = false;
    final closed = _interstitialShowing = Completer<bool>();
    try {
      AppLovinMAX.showInterstitial(unit);
    } catch (_) {
      _complete(closed, false);
    }
    return closed.future.whenComplete(() => _interstitialShowing = null);
  }
}
