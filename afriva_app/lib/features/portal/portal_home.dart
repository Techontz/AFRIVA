import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/haptics.dart';
import '../../core/theme.dart';
import 'package:provider/provider.dart';

import '../../state/auth_state.dart';
import 'portal_kit.dart';

/// Entry to the in-app Admin / Studio portal: the same sections as the
/// website's admin.afriva.co.tz and studio.afriva.co.tz.
class PortalHomeScreen extends StatelessWidget {
  const PortalHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<AuthState>();
    final scope = portalScopeOf(context);
    if (scope == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(tr(context, 'No access', 'Huna ruhusa'))));
    }
    final admin = scope == PortalScope.admin;
    final items = <(IconData, String, String)>[
      (Icons.dashboard_outlined, tr(context, 'Dashboard', 'Dashibodi'), '/portal/dashboard'),
      (Icons.movie_outlined, tr(context, 'Dramas & episodes', 'Tamthilia na episode'), '/portal/dramas'),
      if (admin) ...[
        (Icons.fact_check_outlined, tr(context, 'Reviews: approve uploads', 'Ukaguzi: idhinisha video'), '/portal/admin/reviews'),
        (Icons.business_outlined, tr(context, 'Companies', 'Makampuni'), '/portal/admin/companies'),
        (Icons.people_outline, tr(context, 'Users', 'Watumiaji'), '/portal/admin/users'),
        (Icons.category_outlined, tr(context, 'Categories', 'Makundi'), '/portal/admin/categories'),
        (Icons.workspace_premium_outlined, tr(context, 'Plans', 'Vifurushi'), '/portal/admin/plans'),
        (Icons.receipt_long_outlined, tr(context, 'Payments', 'Malipo'), '/portal/admin/payments'),
        (Icons.payments_outlined, tr(context, 'Payouts', 'Malipo kwa studio'), '/portal/admin/payouts'),
        (Icons.account_balance_wallet_outlined, tr(context, 'Payment methods', 'Njia za malipo'), '/portal/admin/payment-methods'),
        (Icons.settings_outlined, tr(context, 'Settings & ads', 'Mipangilio na matangazo'), '/portal/admin/settings'),
        (Icons.dns_outlined, tr(context, 'Infrastructure', 'Miundombinu'), '/portal/admin/infrastructure'),
      ] else ...[
        (Icons.trending_up_rounded, tr(context, 'Earnings', 'Mapato'), '/portal/earnings'),
        (Icons.payments_outlined, tr(context, 'Payouts', 'Malipo'), '/portal/payouts'),
        (Icons.storefront_outlined, tr(context, 'Studio profile', 'Wasifu wa studio'), '/portal/profile'),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: Text(admin ? 'Afriva Admin' : 'Afriva Studio')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final (icon, label, path) = items[i];
          return Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: Icon(icon, color: AppColors.primary),
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
              onTap: () {
                Haptics.tap();
                context.push(path);
              },
            ),
          );
        },
      ),
    );
  }
}
