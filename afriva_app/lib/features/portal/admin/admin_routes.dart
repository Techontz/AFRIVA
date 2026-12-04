import 'package:go_router/go_router.dart';

import 'admin_kit.dart';
import 'categories_screen.dart';
import 'companies_screen.dart';
import 'company_detail_screen.dart';
import 'infrastructure_screen.dart';
import 'payment_methods_screen.dart';
import 'payments_screen.dart';
import 'payouts_screen.dart';
import 'plans_screen.dart';
import 'reviews_screen.dart';
import 'settings_screen.dart';
import 'user_detail_screen.dart';
import 'users_screen.dart';

int _id(GoRouterState s) => int.tryParse(s.pathParameters['id'] ?? '') ?? 0;

/// Admin-only management routes under `/portal/admin/...`.
List<RouteBase> adminRoutes() => [
      GoRoute(path: '/portal/admin/reviews', builder: (_, _) => const AdminReviewsScreen()),
      GoRoute(path: '/portal/admin/companies', builder: (_, _) => const AdminCompaniesScreen()),
      GoRoute(path: '/portal/admin/companies/:id', builder: (_, s) => AdminCompanyDetailScreen(id: _id(s))),
      GoRoute(path: '/portal/admin/users', builder: (_, _) => const AdminUsersScreen()),
      GoRoute(
        path: '/portal/admin/users/:id',
        builder: (_, s) => AdminUserDetailScreen(
          id: _id(s),
          onUpdated: s.extra is void Function(Json) ? s.extra as void Function(Json) : null,
        ),
      ),
      GoRoute(path: '/portal/admin/categories', builder: (_, _) => const AdminCategoriesScreen()),
      GoRoute(path: '/portal/admin/plans', builder: (_, _) => const AdminPlansScreen()),
      GoRoute(path: '/portal/admin/payments', builder: (_, _) => const AdminPaymentsScreen()),
      GoRoute(path: '/portal/admin/payouts', builder: (_, _) => const AdminPayoutsScreen()),
      GoRoute(path: '/portal/admin/payment-methods', builder: (_, _) => const AdminPaymentMethodsScreen()),
      GoRoute(path: '/portal/admin/settings', builder: (_, _) => const AdminSettingsScreen()),
      GoRoute(path: '/portal/admin/infrastructure', builder: (_, _) => const AdminInfrastructureScreen()),
    ];
