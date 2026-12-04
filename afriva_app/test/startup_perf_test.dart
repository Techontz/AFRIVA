// Cold start budget: what the app asks the API for while it opens, and when.
// A returning viewer (saved session + saved home feed) must reach Home
// without waiting for the network, and non-critical requests (ads config,
// ...) must stay off the first seconds.
import 'dart:convert';
import 'dart:typed_data';

import 'package:afriva_app/app.dart';
import 'package:afriva_app/core/api_client.dart';
import 'package:afriva_app/core/disk_cache.dart';
import 'package:afriva_app/services/ads_platform.dart';
import 'package:afriva_app/services/ads_service.dart';
import 'package:afriva_app/services/token_storage.dart';
import 'package:afriva_app/state/settings_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder implements HttpClientAdapter {
  _Recorder(this.now);
  final Duration Function() now;
  final log = <(Duration, String)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    log.add((now(), '${o.method} ${o.path}'));
    final Object body = switch (o.path) {
      '/home' => {'data': _home},
      '/auth/me' => {'data': _user},
      '/categories' => {'data': []},
      '/ads/config' => {
          'data': {'enabled': false}
        },
      _ => {'data': []},
    };
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _user = {'id': 7, 'name': 'Asha', 'coins': 10};
final _home = {
  'banners': [],
  'sections': [
    {
      'key': 'trending',
      'title': 'Trending',
      'layout': 'row',
      'dramas': [
        for (var i = 1; i < 6; i++) {'id': i, 'slug': 'd$i', 'title': 'Drama $i', 'poster_url': ''}
      ],
    }
  ],
};

void main() {
  testWidgets('returning viewer: Home from cache, ads config deferred', (tester) async {
    SharedPreferences.setMockInitialValues({
      'cache.auth.user': jsonEncode(_user),
      'cache.home.en': jsonEncode(_home),
    });
    await DiskCache.init();
    var elapsed = Duration.zero;
    final rec = _Recorder(() => elapsed);
    final api = ApiClient(dio: Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = rec);
    final storage = MemoryTokenStorage();
    await storage.write('t');
    final settings = SettingsState();
    await tester.runAsync(settings.load);

    await tester.pumpWidget(AfrivaApp(
      api: api,
      tokenStorage: storage,
      settings: settings,
      useGoogleFonts: false,
      ads: AdsService(api, platform: const NoAdsPlatform(), os: TargetPlatform.android),
    ));
    Duration? homeAt;
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      elapsed += const Duration(milliseconds: 100);
      if (homeAt == null && find.text('Drama 1').evaluate().isNotEmpty) homeAt = elapsed;
    }
    final lines = [for (final (t, r) in rec.log) '${t.inMilliseconds.toString().padLeft(5)} ms  $r'];
    // ignore: avoid_print
    print('Home with content at: ${homeAt?.inMilliseconds} ms\n${lines.join('\n')}');

    expect(homeAt, isNotNull);
    expect(homeAt!, lessThanOrEqualTo(const Duration(milliseconds: 600)));
    final early = rec.log.where((e) => e.$1 < const Duration(seconds: 2)).map((e) => e.$2).toList();
    expect(early.where((r) => r.contains('/ads/config')), isEmpty, reason: 'ads config is not needed at launch');
  });
}
