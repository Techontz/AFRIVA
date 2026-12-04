import 'package:go_router/go_router.dart';

import 'dashboard_screen.dart';
import 'drama_edit_screen.dart';
import 'dramas_screen.dart';
import 'episodes_screen.dart';
import 'studio_earnings_screen.dart';
import 'studio_payouts_screen.dart';
import 'studio_profile_screen.dart';

/// Routes for dashboards, dramas, episodes (video upload), reviews, studio
/// earnings / payouts / profile. Paths live under `/portal/...`.
List<RouteBase> contentRoutes() => [
  GoRoute(
    path: '/portal/dashboard',
    builder: (_, _) => const PortalDashboardScreen(),
  ),
  GoRoute(
    path: '/portal/dramas',
    builder: (_, s) => PortalDramasScreen(
      initialStatus: s.uri.queryParameters['status'] ?? '',
    ),
  ),
  GoRoute(
    path: '/portal/dramas/new',
    builder: (_, _) => const DramaEditScreen(),
  ),
  GoRoute(
    path: '/portal/dramas/:id',
    builder: (_, s) =>
        DramaEditScreen(dramaId: int.tryParse(s.pathParameters['id'] ?? '')),
  ),
  GoRoute(
    path: '/portal/dramas/:id/episodes',
    builder: (_, s) => EpisodesScreen(
      dramaId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0,
    ),
  ),
  GoRoute(
    path: '/portal/earnings',
    builder: (_, _) => const StudioEarningsScreen(),
  ),
  GoRoute(
    path: '/portal/payouts',
    builder: (_, _) => const StudioPayoutsScreen(),
  ),
  GoRoute(
    path: '/portal/profile',
    builder: (_, _) => const StudioProfileScreen(),
  ),
];
