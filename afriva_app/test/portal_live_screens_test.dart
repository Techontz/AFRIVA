// Opens every in-app portal screen against a running local API and fails on
// any exception or error state. Skipped unless PORTAL_LIVE_API is set, e.g.
//   PORTAL_LIVE_API=http://127.0.0.1:8000/api/v1 flutter test test/portal_live_screens_test.dart
import 'dart:io';

import 'package:afriva_app/core/api_client.dart';
import 'package:afriva_app/core/theme.dart';
import 'package:afriva_app/features/portal/portal_routes.dart';
import 'package:afriva_app/l10n/l10n.dart';
import 'package:afriva_app/services/auth_service.dart';
import 'package:afriva_app/services/token_storage.dart';
import 'package:afriva_app/state/auth_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

final _base = Platform.environment['PORTAL_LIVE_API'];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _check(WidgetTester tester, String email, List<String> paths) async {
  HttpOverrides.global = null; // allow real HTTP to the local API
  final tmp = Directory.systemTemp.createTempSync('portal_test').path;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp);
  final api = ApiClient(baseUrl: _base);
  final auth = AuthState(api: api, service: AuthService(api), storage: MemoryTokenStorage());
  await tester.runAsync(() => auth.login(email, 'password'));
  AppTheme.init(useGoogleFonts: false);
  final router = GoRouter(initialLocation: '/portal', routes: portalRoutes());
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<AuthState>.value(value: auth),
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark,
      routerConfig: router,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
    ),
  ));
  final failures = <String>[];
  for (final p in paths) {
    router.go(p);
    await _settle(tester);
    var ex = tester.takeException();
    // The image disk cache (sqflite/path_provider) has no plugin under tests.
    if (ex is StateError && '$ex'.contains('databaseFactory')) ex = null;
    if (ex is MissingPluginException) ex = null;
    final errorState = find.textContaining('Something went wrong').evaluate().isNotEmpty ||
        find.textContaining('Hitilafu').evaluate().isNotEmpty;
    final noAccess = find.text('No access').evaluate().isNotEmpty ||
        find.textContaining('no routes for location').evaluate().isNotEmpty ||
        find.text('Page Not Found').evaluate().isNotEmpty;
    if (ex != null || errorState || noAccess) failures.add('$p -> ${ex ?? (noAccess ? 'no access' : 'error state')}');
    // ignore: avoid_print
    print('${ex == null && !errorState && !noAccess ? 'OK  ' : 'FAIL'} $p');
  }
  expect(failures, isEmpty);
}

void main() {
  testWidgets('admin portal screens load', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    await _check(tester, 'admin@afriva.com', [
      '/portal',
      '/portal/dashboard',
      '/portal/dramas',
      '/portal/dramas?status=pending',
      '/portal/dramas/new',
      '/portal/dramas/1',
      '/portal/dramas/1/episodes',
      '/portal/admin/reviews',
      '/portal/admin/companies',
      '/portal/admin/companies/1',
      '/portal/admin/users',
      '/portal/admin/users/1',
      '/portal/admin/categories',
      '/portal/admin/plans',
      '/portal/admin/payments',
      '/portal/admin/payouts',
      '/portal/admin/payment-methods',
      '/portal/admin/settings',
      '/portal/admin/infrastructure',
    ]);
  }, skip: _base == null);

  testWidgets('studio portal screens load', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    await _check(tester, 'kilima-studios@afriva.com', [
      '/portal',
      '/portal/dashboard',
      '/portal/dramas',
      '/portal/dramas/new',
      '/portal/earnings',
      '/portal/payouts',
      '/portal/profile',
    ]);
  }, skip: _base == null);
}
