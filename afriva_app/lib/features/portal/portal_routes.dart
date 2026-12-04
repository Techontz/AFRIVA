import 'package:go_router/go_router.dart';

import 'admin/admin_routes.dart';
import 'content/content_routes.dart';
import 'portal_home.dart';

/// All in-app portal routes (Admin + Studio). Pushed on the root navigator.
List<RouteBase> portalRoutes() => [
      GoRoute(path: '/portal', builder: (_, _) => const PortalHomeScreen()),
      ...contentRoutes(),
      ...adminRoutes(),
    ];
