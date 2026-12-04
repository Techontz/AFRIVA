// AdMob integration: config parsing, test units outside release, interstitial
// pacing, rewarded unlock confirmation (409 retry) and the paywall option.
// The plugin is always replaced by a fake AdsPlatform (no platform channels).
import 'dart:convert';
import 'dart:typed_data';

import 'package:afriva_app/core/api_client.dart';
import 'package:afriva_app/core/theme.dart';
import 'package:afriva_app/features/player/paywall_sheet.dart';
import 'package:afriva_app/l10n/l10n.dart';
import 'package:afriva_app/models/drama.dart';
import 'package:afriva_app/models/episode.dart';
import 'package:afriva_app/services/ads_platform.dart';
import 'package:afriva_app/services/ads_service.dart';
import 'package:afriva_app/services/auth_service.dart';
import 'package:afriva_app/services/player_service.dart';
import 'package:afriva_app/services/token_storage.dart';
import 'package:afriva_app/state/auth_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final (int, Object?) Function(RequestOptions o) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    requests.add(options);
    final (status, body) = respond(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}

  int count(String method, String path) => requests.where((r) => r.method == method && r.path == path).length;
}

ApiClient _api(_Adapter a) => ApiClient(dio: Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = a);

class _FakeAds implements AdsPlatform {
  _FakeAds({this.reward = RewardedResult.earned});
  bool fill = true;
  RewardedResult reward;
  int inits = 0;
  final rewardedLoads = <String>[];
  final interstitialLoads = <String>[];
  final shownRewarded = <(String, String)>[];
  int interstitialsShown = 0;
  bool _inter = false;

  String? userId;

  @override
  Future<bool> initialize(String sdkKey) async {
    inits++;
    return true;
  }

  @override
  void setUserId(String id) => userId = id;

  @override
  Future<bool> loadRewarded(String unitId) async {
    rewardedLoads.add(unitId);
    return fill;
  }

  @override
  Future<RewardedResult> showRewarded({required String unitId, required String userId, required String customData}) async {
    shownRewarded.add((userId, customData));
    return reward;
  }

  @override
  Future<bool> loadInterstitial(String unitId) async {
    interstitialLoads.add(unitId);
    _inter = fill;
    return fill;
  }

  @override
  bool get hasInterstitial => _inter;

  @override
  Future<bool> showInterstitial() async {
    if (!_inter) return false;
    _inter = false;
    interstitialsShown++;
    return true;
  }
}

Map<String, dynamic> _config({
  bool enabled = true,
  bool rewarded = true,
  int every = 4,
  int minMinutes = 5,
}) =>
    {
      'data': {
        'enabled': enabled,
        'app_network': 'applovin',
        'applovin': {
          'sdk_key': 'test-sdk-key',
          'android': {'rewarded': 'aaaaaaaaaaaaaaa1', 'interstitial': 'aaaaaaaaaaaaaaa2'},
          'ios': {'rewarded': 'aaaaaaaaaaaaaaa3', 'interstitial': ''},
        },
        'rewarded_unlock': {'enabled': rewarded, 'per_day': 5},
        'interstitial': {'every_episodes': every, 'min_minutes': minMinutes},
        'adsense': {'client': 'ca-pub-x'},
        'ads_txt': 'google.com, pub-x, DIRECT',
        'app_ads_txt': '',
      },
    };

void main() {
  group('UnlockInfo.ad_unlock', () {
    test('parses ad_unlock from a 402 episode_locked', () async {
      final api = _api(_Adapter((_) => (402, {
            'message': 'Locked',
            'code': 'episode_locked',
            'unlock': {
              'coins_required': 30,
              'user_coins': 0,
              'ad_unlock': {'available': true, 'remaining_today': 4, 'per_day': 5},
            },
          })));
      await expectLater(
        PlayerService(api).play(12),
        throwsA(isA<EpisodeLockedException>()
            .having((e) => e.info.adUnlock.available, 'available', isTrue)
            .having((e) => e.info.adUnlock.remainingToday, 'remaining', 4)
            .having((e) => e.info.adUnlock.perDay, 'perDay', 5)),
      );
    });

    test('defaults to unavailable when absent', () {
      final info = UnlockInfo.fromJson({'coins_required': 30});
      expect(info.adUnlock.available, isFalse);
      expect(info.adUnlock.remainingToday, 0);
      expect(const UnlockInfo().adUnlock.available, isFalse);
    });
  });

  group('descriptions on models', () {
    test('drama and episode carry description', () {
      final d = DramaDetail.fromJson({
        'id': 1,
        'slug': 's',
        'title': 'T',
        'description': '## Story\n\nHello',
        'episodes': [
          {'id': 2, 'number': 1, 'description': 'Ep **one**'},
          {'id': 3, 'number': 2},
        ],
      });
      expect(d.drama.description, '## Story\n\nHello');
      expect(d.episodes.first.description, 'Ep **one**');
      expect(d.episodes.last.description, '');
      expect(Drama.fromJson({'id': 1, 'description': null}).description, '');
    });
  });

  group('rewarded unlock confirmation', () {
    test('retries 409 ad_reward_pending until the unlock succeeds', () async {
      var calls = 0;
      final adapter = _Adapter((o) {
        calls++;
        if (calls < 3) return (409, {'message': 'Pending', 'code': 'ad_reward_pending'});
        return (200, {
          'data': {'unlocked': true, 'user_coins': 10}
        });
      });
      final waits = <Duration>[];
      final data = await PlayerService(_api(adapter)).unlockWithAd(7, wait: (d) async => waits.add(d));
      expect(data['unlocked'], isTrue);
      expect(calls, 3);
      expect(waits, [const Duration(milliseconds: 1500), const Duration(milliseconds: 1500)]);
      final body = adapter.requests.first.data as Map;
      expect(body['method'], 'ad');
      expect(adapter.requests.first.path, '/episodes/7/unlock');
    });

    test('gives up after ~20 s of pending', () async {
      final adapter = _Adapter((_) => (409, {'message': 'Pending', 'code': 'ad_reward_pending'}));
      var waited = Duration.zero;
      await expectLater(
        PlayerService(_api(adapter)).unlockWithAd(7, wait: (d) async => waited += d),
        throwsA(isA<AdRewardPendingException>()),
      );
      expect(waited, lessThanOrEqualTo(const Duration(seconds: 20)));
      expect(waited, greaterThanOrEqualTo(const Duration(seconds: 18)));
    });

    test('other errors are rethrown immediately', () async {
      final adapter = _Adapter((_) => (429, {'message': 'Limit', 'code': 'ad_limit_reached'}));
      await expectLater(
        PlayerService(_api(adapter)).unlockWithAd(7, wait: (_) async {}),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'ad_limit_reached')),
      );
      expect(adapter.requests, hasLength(1));
    });
  });

  group('AdsConfig', () {
    test('parses the AppLovin MAX units', () {
      final c = AdsConfig.fromJson(_config()['data'] as Map<String, dynamic>);
      expect(c.enabled, isTrue);
      expect(c.maxEnabled, isTrue);
      expect(c.interstitialEveryEpisodes, 4);
      expect(c.interstitialMinMinutes, 5);
      expect(c.rewardedUnit(TargetPlatform.android), 'aaaaaaaaaaaaaaa1');
      expect(c.rewardedUnit(TargetPlatform.iOS), 'aaaaaaaaaaaaaaa3');
      expect(c.interstitialUnit(TargetPlatform.android), 'aaaaaaaaaaaaaaa2');
      expect(c.interstitialUnit(TargetPlatform.iOS), '');
    });

    test('switches turn units off', () {
      Map<String, dynamic> d(Map<String, dynamic> j) => j['data'] as Map<String, dynamic>;
      expect(AdsConfig.fromJson(d(_config(enabled: false))).rewardedUnit(TargetPlatform.android), '');
      expect(AdsConfig.fromJson(d(_config(rewarded: false))).rewardedUnit(TargetPlatform.android), '');
      expect(AdsConfig.fromJson(d(_config(every: 0))).interstitialUnit(TargetPlatform.android), '');
      final admob = Map<String, dynamic>.from(d(_config()))..['app_network'] = 'admob';
      expect(AdsConfig.fromJson(admob).maxEnabled, isFalse);
    });
  });

  group('interstitial pacing', () {
    final t0 = DateTime(2026, 1, 1, 12);
    bool due(int switches, {int every = 4, int minMinutes = 5, int minutes = 10, bool vip = false}) =>
        interstitialDue(
          switchesSinceLast: switches,
          everyEpisodes: every,
          minMinutes: minMinutes,
          now: t0.add(Duration(minutes: minutes)),
          since: t0,
          vip: vip,
        );

    test('needs enough switches and enough time', () {
      expect(due(0), isFalse); // first episode of a session
      expect(due(3), isFalse);
      expect(due(4), isTrue);
      expect(due(4, minutes: 4), isFalse);
      expect(due(9, minutes: 5), isTrue);
    });

    test('off for VIP and when every_episodes is 0', () {
      expect(due(10, vip: true), isFalse);
      expect(due(10, every: 0), isFalse);
    });

    test('AdsService shows at most one per window', () async {
      var now = DateTime(2026, 1, 1, 12);
      final adapter = _Adapter((_) => (200, _config(every: 2, minMinutes: 5)));
      final fake = _FakeAds();
      final ads = AdsService(_api(adapter), platform: fake, os: TargetPlatform.android, clock: () => now);

      expect(await ads.onEpisodeSwitch(vip: false), isFalse); // 1 switch: preloads
      await Future<void>.delayed(Duration.zero);
      expect(fake.interstitialLoads, ['aaaaaaaaaaaaaaa2']);
      expect(await ads.onEpisodeSwitch(vip: false), isFalse); // 2 switches but < 5 min
      now = now.add(const Duration(minutes: 6));
      expect(await ads.onEpisodeSwitch(vip: false, targetLocked: true), isFalse); // paywall next
      expect(await ads.onEpisodeSwitch(vip: false), isTrue);
      expect(fake.interstitialsShown, 1);
      expect(ads.fullScreenAdShowing.value, isFalse);
      // Counter + timer reset.
      now = now.add(const Duration(minutes: 1));
      expect(await ads.onEpisodeSwitch(vip: false), isFalse);
      expect(await ads.onEpisodeSwitch(vip: false), isFalse);
      expect(await ads.onEpisodeSwitch(vip: true), isFalse);
      expect(fake.interstitialsShown, 1);
      expect(adapter.count('GET', '/ads/config'), 1); // fetched once per session
    });

    test('a failing config endpoint means no ads', () async {
      final adapter = _Adapter((_) => (500, {'message': 'boom'}));
      final fake = _FakeAds();
      final ads = AdsService(_api(adapter), platform: fake, os: TargetPlatform.android);
      for (var i = 0; i < 10; i++) {
        expect(await ads.onEpisodeSwitch(vip: false), isFalse);
      }
      expect(await ads.prepareRewarded(), isFalse);
      expect(fake.inits, 0);
      expect(fake.interstitialLoads, isEmpty);
    });

    test('unsupported platforms never touch the ads SDK', () async {
      final adapter = _Adapter((_) => (200, _config()));
      final ads = AdsService(_api(adapter), platform: _FakeAds(), detectOs: false);
      expect(ads.supported, isFalse);
      expect(await ads.prepareRewarded(), isFalse);
      expect(adapter.requests, isEmpty);
    });
  });

  test('rewarded ad carries server-side verification options', () async {
    final fake = _FakeAds();
    final ads = AdsService(_api(_Adapter((_) => (200, _config()))), platform: fake, os: TargetPlatform.iOS);
    expect(await ads.prepareRewarded(), isTrue);
    final r = await ads.showRewardedForEpisode(episodeId: 42, userId: 7);
    expect(r, RewardedResult.earned);
    expect(fake.shownRewarded.single, ('7', 'episode:42'));
    expect(fake.rewardedLoads.toSet(), {'aaaaaaaaaaaaaaa3'});

    fake.fill = false;
    expect(await ads.showRewardedForEpisode(episodeId: 42, userId: 7), RewardedResult.failed);
  });

  group('paywall', () {
    const drama = Drama(id: 1, slug: 'd', title: 'Siri', coinsPerEpisode: 30);
    const episode = Episode(id: 12, number: 6);
    const info = UnlockInfo(
      coinsRequired: 30,
      adUnlock: AdUnlockInfo(available: true, remainingToday: 4, perDay: 5),
    );

    Future<(_Adapter, _FakeAds, List<PaywallResult?>)> pump(
      WidgetTester tester, {
      required (int, Object?) Function(RequestOptions o) unlock,
      UnlockInfo unlockInfo = info,
      RewardedResult reward = RewardedResult.earned,
    }) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AppTheme.init(useGoogleFonts: false);
      final adapter = _Adapter((o) => switch (o.path) {
            '/auth/login' => (200, {
                'data': {
                  'token': 't',
                  'user': {'id': 7, 'name': 'Asha', 'coins': 0},
                }
              }),
            '/auth/me' => (200, {
                'data': {'id': 7, 'name': 'Asha', 'coins': 0}
              }),
            '/ads/config' => (200, _config()),
            '/episodes/12/unlock' => unlock(o),
            _ => (404, {'message': 'nope'}),
          });
      final api = _api(adapter);
      final fake = _FakeAds(reward: reward);
      final auth = AuthState(api: api, service: AuthService(api), storage: MemoryTokenStorage());
      await tester.runAsync(() => auth.login('asha', 'secret'));
      final results = <PaywallResult?>[];
      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider(create: (_) => PlayerService(api)),
          Provider(create: (_) => AdsService(api, platform: fake, os: TargetPlatform.android)),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async =>
                    results.add(await showPaywallSheet(c, drama: drama, episode: episode, info: unlockInfo)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (adapter, fake, results);
    }

    testWidgets('watch an ad unlocks the episode', (tester) async {
      final (adapter, fake, results) = await pump(tester, unlock: (_) => (200, {
            'data': {'unlocked': true}
          }));
      expect(find.text('Watch an ad to unlock Episode 6'), findsOneWidget);
      expect(find.text('Free · 4 left today'), findsOneWidget);
      await tester.tap(find.text('Watch an ad to unlock Episode 6'));
      await tester.pumpAndSettle();
      expect(fake.shownRewarded.single, ('7', 'episode:12'));
      expect(adapter.count('POST', '/episodes/12/unlock'), 1);
      expect(results, [PaywallResult.unlocked]);
    });

    testWidgets('no fill shows a snack and keeps the sheet', (tester) async {
      final (adapter, fake, results) = await pump(tester, unlock: (_) => (500, {}));
      fake.fill = false;
      await tester.tap(find.text('Watch an ad to unlock Episode 6'));
      await tester.pumpAndSettle();
      expect(find.text('No ad available right now, try again later'), findsOneWidget);
      expect(adapter.count('POST', '/episodes/12/unlock'), 0);
      expect(results, isEmpty);
    });

    testWidgets('hidden when the server says ad unlock is unavailable', (tester) async {
      await pump(tester, unlock: (_) => (500, {}), unlockInfo: const UnlockInfo(coinsRequired: 30));
      expect(find.textContaining('Watch an ad'), findsNothing);
      expect(find.text('Unlock with coins'), findsOneWidget);
    });
  });
}
