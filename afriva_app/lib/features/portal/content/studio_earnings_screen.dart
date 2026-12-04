import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

String earningSourceLabel(BuildContext context, String s) => switch (s) {
  'subscription_pool' => tr(context, 'VIP pool', 'Mfuko wa VIP'),
  'episode_pack' => tr(context, 'Episode pack', 'Kifurushi cha episode'),
  'coins' => tr(context, 'Coin unlocks', 'Kufungua kwa sarafu'),
  _ => s,
};

Color _sourceColor(String s) => switch (s) {
  'subscription_pool' => infoColor,
  'episode_pack' => AppColors.primary,
  'coins' => goldColor,
  _ => AppColors.textMuted,
};

/// `/portal/earnings` (studio): GET /studio/earnings with summary, sources,
/// filters by source / drama, and the paginated ledger.
class StudioEarningsScreen extends StatefulWidget {
  const StudioEarningsScreen({super.key});

  @override
  State<StudioEarningsScreen> createState() => _StudioEarningsScreenState();
}

class _StudioEarningsScreenState extends State<StudioEarningsScreen> {
  String _source = '';
  int? _dramaId;
  List<Map<String, dynamic>> _dramas = [];
  final List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _meta = {};
  int _page = 1;
  bool _loading = true;
  bool _more = false;
  Object? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _loadDramas();
    });
  }

  Future<void> _loadDramas() async {
    try {
      final (rows, _) = await PortalApi.of(context)
          .page('/studio/dramas', query: {'per_page': 100});
      if (mounted) setState(() => _dramas = rows);
    } catch (_) {}
  }

  Map<String, dynamic> _query(int page) => {
    'page': page,
    'per_page': 30,
    'source': _source,
    'drama_id': _dramaId,
  };

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final (rows, meta) = await PortalApi.of(context)
          .page('/studio/earnings', query: _query(1));
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        _meta = meta;
        _page = 1;
      });
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_more || _page >= asInt(_meta['last_page'] ?? 1)) return;
    final gen = _gen;
    setState(() => _more = true);
    try {
      final (rows, meta) = await PortalApi.of(context)
          .page('/studio/earnings', query: _query(_page + 1));
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows.addAll(rows);
        _meta = {..._meta, ...meta};
        _page++;
      });
    } catch (e) {
      if (mounted) portalError(context, e);
    } finally {
      if (mounted) setState(() => _more = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Earnings', 'Mapato'))),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _rows.isEmpty && _meta.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _meta.isEmpty) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    final s = asMap(_meta['summary']);
    final bySource = asMap(s['by_source']);
    final chart = asMaps(_meta['earnings_chart']);
    final hasMore = _page < asInt(_meta['last_page'] ?? 1);
    return RefreshIndicator(
      onRefresh: _load,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _loadMore();
          return false;
        },
        child: PortalList(
          children: [
            StatGrid(
              children: [
                PortalStat(
                  label: tr(context, 'Total earned', 'Jumla ya mapato'),
                  value: money(asNum(s['total'])),
                  icon: Icons.account_balance_wallet_outlined,
                  color: successColor,
                ),
                PortalStat(
                  label: tr(context, 'This month', 'Mwezi huu'),
                  value: money(asNum(s['month'])),
                  icon: Icons.calendar_month_outlined,
                  color: successColor,
                ),
                PortalStat(
                  label: tr(context, 'Paid out', 'Imelipwa'),
                  value: money(asNum(s['paid_out'])),
                  icon: Icons.check_circle_outline,
                  color: infoColor,
                ),
                PortalStat(
                  label: tr(context, 'Awaiting payout', 'Inasubiri kulipwa'),
                  value: money(asNum(s['pending_payout'])),
                  icon: Icons.schedule_rounded,
                  color: goldColor,
                ),
              ],
            ),
            if (s['revenue_share_percent'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  tr(
                    context,
                    'Your revenue share: ${asNum(s['revenue_share_percent']).toStringAsFixed(0)}%',
                    'Mgao wako wa mapato: ${asNum(s['revenue_share_percent']).toStringAsFixed(0)}%',
                  ),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            if (bySource.isNotEmpty) ...[
              const SizedBox(height: 14),
              PortalCard(
                title: tr(context, 'By source', 'Kwa chanzo'),
                child: Column(
                  children: [
                    for (final e in bySource.entries)
                      KvRow(
                        earningSourceLabel(context, e.key),
                        money(asNum(e.value)),
                        valueColor: _sourceColor(e.key),
                      ),
                  ],
                ),
              ),
            ],
            if (chart.isNotEmpty) ...[
              const SizedBox(height: 14),
              PortalCard(
                title: tr(context, 'Last 30 days', 'Siku 30 zilizopita'),
                child: MiniBars(
                  series: chart,
                  color: successColor,
                  format: (v) => money(v),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _source,
                    isExpanded: true,
                    decoration: portalInput(),
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(tr(context, 'All sources', 'Vyanzo vyote')),
                      ),
                      for (final k in const [
                        'subscription_pool',
                        'episode_pack',
                        'coins',
                      ])
                        DropdownMenuItem(
                          value: k,
                          child: Text(earningSourceLabel(context, k)),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => _source = v ?? '');
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _dramaId ?? 0,
                    isExpanded: true,
                    decoration: portalInput(),
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          tr(context, 'All dramas', 'Tamthilia zote'),
                        ),
                      ),
                      for (final d in _dramas)
                        DropdownMenuItem(
                          value: asInt(d['id']),
                          child: Text(
                            asStr(d['title']),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(
                        () => _dramaId = (v == null || v == 0) ? null : v,
                      );
                      _load();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: StateMessage(
                  icon: Icons.account_balance_wallet_outlined,
                  title: tr(context, 'No earnings yet', 'Bado hakuna mapato'),
                  message: tr(
                    context,
                    'Earnings appear here as viewers watch your dramas.',
                    'Mapato yataonekana hapa watazamaji wakitazama tamthilia zako.',
                  ),
                  compact: true,
                ),
              )
            else
              PortalCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    for (final (i, e) in _rows.indexed) ...[
                      if (i > 0) Divider(height: 1, color: AppColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    asStr(asMap(e['drama'])['title']).isEmpty
                                        ? tr(
                                            context,
                                            'All dramas',
                                            'Tamthilia zote',
                                          )
                                        : asStr(asMap(e['drama'])['title']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Chip2(
                                          earningSourceLabel(
                                            context,
                                            asStr(e['source']),
                                          ),
                                          color: _sourceColor(
                                            asStr(e['source']),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        shortDate(
                                          e['period_date'] ?? e['created_at'],
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textDim,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '+${money(asNum(e['amount']))}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: successColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (hasMore)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
