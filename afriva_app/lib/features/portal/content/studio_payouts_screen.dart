import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

/// `/portal/payouts` (studio): GET /studio/payouts with totals and the list.
class StudioPayoutsScreen extends StatefulWidget {
  const StudioPayoutsScreen({super.key});

  @override
  State<StudioPayoutsScreen> createState() => _StudioPayoutsScreenState();
}

class _StudioPayoutsScreenState extends State<StudioPayoutsScreen> {
  final List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _meta = {};
  int _page = 1;
  bool _loading = true;
  bool _more = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = _meta.isEmpty;
      _error = null;
    });
    try {
      final (rows, meta) = await PortalApi.of(context)
          .page('/studio/payouts', query: {'page': 1, 'per_page': 30});
      if (!mounted) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        _meta = meta;
        _page = 1;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_more || _page >= asInt(_meta['last_page'] ?? 1)) return;
    setState(() => _more = true);
    try {
      final (rows, meta) = await PortalApi.of(context)
          .page('/studio/payouts', query: {'page': _page + 1, 'per_page': 30});
      if (!mounted) return;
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
      appBar: AppBar(title: Text(tr(context, 'Payouts', 'Malipo'))),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _meta.isEmpty) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    final last = _rows.where((p) => asStr(p['paid_at']).isNotEmpty).toList()
      ..sort((a, b) => asStr(b['paid_at']).compareTo(asStr(a['paid_at'])));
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
                  label: tr(context, 'Paid out', 'Imelipwa'),
                  value: money(asNum(_meta['total_paid'])),
                  icon: Icons.check_circle_outline,
                  color: successColor,
                ),
                PortalStat(
                  label: tr(context, 'Pending', 'Inasubiri'),
                  value: money(asNum(_meta['total_pending'])),
                  icon: Icons.schedule_rounded,
                  color: goldColor,
                ),
              ],
            ),
            if (last.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  tr(
                    context,
                    'Last payout: ${money(asNum(last.first['amount']))} on ${shortDate(last.first['paid_at'])}',
                    'Malipo ya mwisho: ${money(asNum(last.first['amount']))} tarehe ${shortDate(last.first['paid_at'])}',
                  ),
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 14),
            if (_rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: StateMessage(
                  icon: Icons.payments_outlined,
                  title: tr(context, 'No payouts yet', 'Bado hakuna malipo'),
                  message: tr(
                    context,
                    'Afriva sends your share to the payout account in your studio profile.',
                    'Afriva hutuma mgao wako kwenye akaunti ya malipo iliyo kwenye wasifu wa studio.',
                  ),
                  compact: true,
                ),
              )
            else
              for (final p in _rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PortalCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                money(asNum(p['amount'])),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            StatusChip(asStr(p['status'])),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${tr(context, 'Requested', 'Iliombwa')}: ${shortDate(p['created_at'])} · ${tr(context, 'Paid', 'Ililipwa')}: ${shortDate(p['paid_at'])}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                        if (asStr(p['reference']).isNotEmpty)
                          Text(
                            '${tr(context, 'Reference', 'Kumbukumbu')}: ${p['reference']}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        if (asStr(p['notes']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              asStr(p['notes']),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textDim,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            if (_page < asInt(_meta['last_page'] ?? 1))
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
