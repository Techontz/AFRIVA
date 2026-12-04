import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/net_image.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

/// `/portal/dashboard`: studio stats (GET /studio/dashboard) or the admin
/// overview (GET /admin/dashboard).
class PortalDashboardScreen extends StatelessWidget {
  const PortalDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = portalScopeOf(context);
    if (scope == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(tr(context, 'No access', 'Huna ruhusa'))),
      );
    }
    final api = PortalApi.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Dashboard', 'Dashibodi'))),
      body: PortalLoader<Map<String, dynamic>>(
        load: () async => asMap(await api.data('${scope.prefix}/dashboard')),
        builder: (context, d, _) => scope == PortalScope.admin
            ? _AdminDashboard(d: d)
            : _StudioDashboard(d: d),
      ),
    );
  }
}

String _sourceLabel(BuildContext context, String s) => switch (s) {
  'subscription_pool' => tr(context, 'VIP pool', 'Mfuko wa VIP'),
  'episode_pack' => tr(context, 'Episode packs', 'Vifurushi vya episode'),
  'coins' => tr(context, 'Coin unlocks', 'Kufungua kwa sarafu'),
  _ => s,
};

// ---- Studio --------------------------------------------------------------------

class _StudioDashboard extends StatelessWidget {
  const _StudioDashboard({required this.d});
  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final views = asMap(d['views']);
    final earn = asMap(d['earnings']);
    final bySource = asMap(earn['by_source']);
    final company = asMap(d['company']);
    final dramas = asMaps(d['dramas']);
    final share = asNum(company['revenue_share_percent']);
    return PortalList(
      children: [
        if (company['name'] != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${company['name']} · ${tr(context, 'revenue share', 'mgao wa mapato')} ${share.toStringAsFixed(0)}%',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
        StatGrid(
          children: [
            PortalStat(
              label: tr(context, 'Total views', 'Jumla ya mitazamo'),
              value: compact(views['total']),
              icon: Icons.visibility_outlined,
            ),
            PortalStat(
              label: tr(context, 'Views today', 'Mitazamo leo'),
              value: compact(views['today']),
              icon: Icons.today_outlined,
            ),
            PortalStat(
              label: tr(context, 'Views (30 days)', 'Mitazamo (siku 30)'),
              value: compact(views['last_30d']),
              icon: Icons.calendar_month_outlined,
            ),
            PortalStat(
              label: tr(context, 'Unique watchers', 'Watazamaji tofauti'),
              value: compact(d['unique_watchers']),
              icon: Icons.people_outline,
            ),
            PortalStat(
              label: tr(context, 'Total earnings', 'Jumla ya mapato'),
              value: money(asNum(earn['total'])),
              icon: Icons.account_balance_wallet_outlined,
              color: successColor,
            ),
            PortalStat(
              label: tr(context, 'This month', 'Mwezi huu'),
              value: money(asNum(earn['month'])),
              icon: Icons.trending_up_rounded,
              color: successColor,
            ),
            PortalStat(
              label: tr(context, 'Paid out', 'Imelipwa'),
              value: money(asNum(earn['paid_out'])),
              icon: Icons.check_circle_outline,
              color: infoColor,
            ),
            PortalStat(
              label: tr(context, 'Pending payout', 'Inasubiri kulipwa'),
              value: money(asNum(earn['pending_payout'])),
              icon: Icons.schedule_rounded,
              color: goldColor,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (asMaps(d['views_chart']).isNotEmpty)
          PortalCard(
            title: tr(
              context,
              'Views, last 30 days',
              'Mitazamo, siku 30 zilizopita',
            ),
            child: MiniBars(series: asMaps(d['views_chart'])),
          ),
        const SizedBox(height: 14),
        if (asMaps(d['earnings_chart']).isNotEmpty)
          PortalCard(
            title: tr(
              context,
              'Earnings, last 30 days',
              'Mapato, siku 30 zilizopita',
            ),
            child: MiniBars(
              series: asMaps(d['earnings_chart']),
              color: successColor,
              format: (v) => money(v),
            ),
          ),
        if (bySource.isNotEmpty) ...[
          const SizedBox(height: 14),
          PortalCard(
            title: tr(context, 'Earnings by source', 'Mapato kwa chanzo'),
            child: Column(
              children: [
                for (final e in bySource.entries)
                  KvRow(_sourceLabel(context, e.key), money(asNum(e.value))),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Your dramas', 'Tamthilia zako'),
          trailing: TextButton(
            onPressed: () => context.push('/portal/dramas'),
            child: Text(tr(context, 'Manage', 'Simamia')),
          ),
          child: dramas.isEmpty
              ? Text(
                  tr(context, 'No dramas yet.', 'Bado hakuna tamthilia.'),
                  style: TextStyle(color: AppColors.textDim),
                )
              : Column(
                  children: [for (final r in dramas) _StudioDramaRow(r: r)],
                ),
        ),
      ],
    );
  }
}

class _StudioDramaRow extends StatelessWidget {
  const _StudioDramaRow({required this.r});
  final Map<String, dynamic> r;

  @override
  Widget build(BuildContext context) {
    final small = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return InkWell(
      onTap: () => context.push('/portal/dramas/${r['id']}'),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetImage(
                asStr(r['poster_url']),
                width: 44,
                height: 62,
                memCacheWidth: 120,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          asStr(r['title']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      DramaStatusChip(asStr(r['status'])),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${count(r['episodes'])} ${tr(context, 'eps', 'ep')} · ${compact(r['views'])} ${tr(context, 'views', 'mitazamo')} · '
                    '${compact(r['views_30d'])} ${tr(context, '30d', 'siku 30')} · ${compact(r['watchers'])} ${tr(context, 'watchers', 'watazamaji')}',
                    style: small,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    money(asNum(r['earnings'])),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: successColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Admin -----------------------------------------------------------------------

class _AdminDashboard extends StatelessWidget {
  const _AdminDashboard({required this.d});
  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final t = asMap(d['totals']);
    final pending = asInt(d['pending_reviews'] ?? t['pending_reviews']);
    final pendingDramas = asInt(d['pending_dramas']);
    final pendingEpisodes = asInt(d['pending_episodes']);
    final split = d.containsKey('pending_episodes') || d.containsKey('pending_dramas');
    final byMethod = asMaps(d['revenue_by_method']);
    final topEarning = asMaps(d['top_earning_dramas']);
    final topDramas = asMaps(d['top_dramas']);
    final payments = asMaps(d['recent_payments']);
    return PortalList(
      children: [
        if (pending > 0) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: goldColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: goldColor.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.pending_actions_outlined, color: goldColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    split
                        ? tr(
                            context,
                            '$pendingEpisodes episode(s) and $pendingDramas series waiting for review',
                            'Episode $pendingEpisodes na tamthilia $pendingDramas zinasubiri ukaguzi',
                          )
                        : tr(
                            context,
                            '$pending item(s) waiting for review',
                            'Vitu $pending vinasubiri ukaguzi',
                          ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                PillButton(
                  label: tr(context, 'Review', 'Kagua'),
                  height: 36,
                  onPressed: () => context.push('/portal/admin/reviews'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        StatGrid(
          children: [
            PortalStat(
              label: tr(context, 'Revenue (all time)', 'Mapato (yote)'),
              value: money(asNum(t['revenue'])),
              icon: Icons.payments_outlined,
              color: successColor,
            ),
            PortalStat(
              label: tr(context, 'Revenue today', 'Mapato leo'),
              value: money(asNum(t['revenue_today'])),
              icon: Icons.today_outlined,
              color: successColor,
            ),
            PortalStat(
              label: tr(context, 'Revenue this month', 'Mapato mwezi huu'),
              value: money(asNum(t['revenue_month'])),
              icon: Icons.calendar_month_outlined,
              color: successColor,
            ),
            PortalStat(
              label: tr(context, 'Active subscribers', 'Wanachama hai'),
              value: compact(t['active_subscribers']),
              icon: Icons.workspace_premium_outlined,
              color: goldColor,
            ),
            PortalStat(
              label: tr(context, 'Users', 'Watumiaji'),
              value: compact(t['users']),
              icon: Icons.people_outline,
            ),
            PortalStat(
              label: tr(context, 'Companies', 'Makampuni'),
              value: compact(t['companies']),
              icon: Icons.business_outlined,
            ),
            PortalStat(
              label: tr(
                context,
                'Dramas (published)',
                'Tamthilia (zilizochapishwa)',
              ),
              value:
                  '${compact(t['dramas'])} (${compact(t['published_dramas'])})',
              icon: Icons.movie_outlined,
            ),
            PortalStat(
              label: tr(context, 'Total views', 'Jumla ya mitazamo'),
              value: compact(t['views']),
              icon: Icons.visibility_outlined,
              color: infoColor,
            ),
            PortalStat(
              label: tr(context, 'Views today', 'Mitazamo leo'),
              value: compact(t['views_today']),
              icon: Icons.bar_chart_rounded,
              color: infoColor,
            ),
            PortalStat(
              label: tr(context, 'Pending reviews', 'Zinasubiri ukaguzi'),
              value: count(pending),
              icon: Icons.pending_actions_outlined,
              color: goldColor,
            ),
            PortalStat(
              label: tr(
                context,
                'Ad unlocks today',
                'Kufungua kwa matangazo leo',
              ),
              value: compact(t['ad_unlocks_today']),
              icon: Icons.ondemand_video_outlined,
            ),
            PortalStat(
              label: tr(context, 'Studio earnings', 'Mapato ya studio'),
              value: money(asNum(t['company_earnings'])),
              icon: Icons.account_balance_outlined,
            ),
          ],
        ),
        if (asMaps(d['revenue_chart']).isNotEmpty) ...[
          const SizedBox(height: 14),
          PortalCard(
            title: tr(
              context,
              'Revenue, last 30 days',
              'Mapato, siku 30 zilizopita',
            ),
            child: MiniBars(
              series: asMaps(d['revenue_chart']),
              color: successColor,
              format: (v) => money(v),
            ),
          ),
        ],
        if (asMaps(d['views_chart']).isNotEmpty) ...[
          const SizedBox(height: 14),
          PortalCard(
            title: tr(
              context,
              'Views, last 30 days',
              'Mitazamo, siku 30 zilizopita',
            ),
            child: MiniBars(series: asMaps(d['views_chart']), color: infoColor),
          ),
        ],
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Top earning series', 'Series zinazoingiza zaidi'),
          child: topEarning.isEmpty
              ? Text(
                  tr(context, 'No earnings yet.', 'Bado hakuna mapato.'),
                  style: TextStyle(color: AppColors.textDim),
                )
              : Column(
                  children: [for (final r in topEarning) _TopEarningRow(r: r)],
                ),
        ),
        if (byMethod.isNotEmpty) ...[
          const SizedBox(height: 14),
          PortalCard(
            title: tr(
              context,
              'Revenue by method',
              'Mapato kwa njia ya malipo',
            ),
            child: Column(
              children: [
                for (final m in byMethod)
                  KvRow(
                    '${asStr(m['name'])} (${count(m['count'])})',
                    money(asNum(m['value'])),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        PortalCard(
          title: tr(
            context,
            'Top dramas by views (30 days)',
            'Tamthilia zinazotazamwa zaidi (siku 30)',
          ),
          child: Column(
            children: [
              for (final (i, r) in topDramas.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => context.push('/portal/dramas/${r['id']}'),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: NetImage(
                      asStr(r['poster_url']),
                      width: 40,
                      height: 56,
                      memCacheWidth: 120,
                    ),
                  ),
                  title: Text(
                    '${asInt(r['rank'] ?? i + 1)}. ${asStr(r['title'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    asStr(asMap(r['company'])['name']),
                    style: TextStyle(color: AppColors.textDim, fontSize: 12),
                  ),
                  trailing: Text(
                    compact(r['period_views'] ?? r['views']),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Recent payments', 'Malipo ya karibuni'),
          child: payments.isEmpty
              ? Text(
                  tr(context, 'No payments yet.', 'Bado hakuna malipo.'),
                  style: TextStyle(color: AppColors.textDim),
                )
              : Column(
                  children: [
                    for (final p in payments)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    asStr(asMap(p['user'])['name']).isEmpty
                                        ? asStr(p['phone'])
                                        : asStr(asMap(p['user'])['name']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${asStr(p['payment_method'])} · ${shortDate(p['paid_at'] ?? p['created_at'])}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textDim,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  money(
                                    asNum(p['amount']),
                                    asStr(p['currency']).isEmpty
                                        ? 'TZS'
                                        : asStr(p['currency']),
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                StatusChip(asStr(p['status'])),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _TopEarningRow extends StatelessWidget {
  const _TopEarningRow({required this.r});
  final Map<String, dynamic> r;

  @override
  Widget build(BuildContext context) {
    final small = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return InkWell(
      onTap: () => context.push('/portal/dramas/${r['id']}'),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              child: Text(
                '${asInt(r['rank'])}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.primary,
                ),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetImage(
                asStr(r['poster_url']),
                width: 44,
                height: 62,
                memCacheWidth: 120,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asStr(r['title']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (asStr(r['company']).isNotEmpty)
                    Text(
                      asStr(r['company']),
                      style: TextStyle(fontSize: 12, color: AppColors.textDim),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '${tr(context, 'Revenue', 'Mapato')}: ${money(asNum(r['revenue']))} · ${tr(context, '30d', 'siku 30')}: ${money(asNum(r['revenue_30d']))}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: successColor,
                    ),
                  ),
                  Text(
                    '${tr(context, 'Studio share', 'Mgao wa studio')}: ${money(asNum(r['studio_share']))}',
                    style: small,
                  ),
                  Text(
                    '${compact(r['views'])} ${tr(context, 'views', 'mitazamo')} · ${compact(r['ad_unlocks'])} ${tr(context, 'ad unlocks', 'kufungua kwa matangazo')}',
                    style: small,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
