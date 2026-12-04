import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

/// Admin > Payments: search and filter by status, method and date.
class AdminPaymentsScreen extends StatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  State<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends State<AdminPaymentsScreen> {
  String _q = '';
  String? _status;
  String? _method;
  DateTimeRange? _range;
  List<(String, String)> _methods = const [];
  Json _meta = const {};

  @override
  void initState() {
    super.initState();
    PortalApi.of(context).data('/admin/payment-methods').then((v) {
      if (mounted) setState(() => _methods = [for (final m in asList(v)) (str(m['code']), str(m['name']))]);
    }, onError: (_) {});
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now,
      initialDateRange: _range,
    );
    if (r != null) setState(() => _range = r);
  }

  String _d(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Payments', 'Malipo'))),
      body: PagedList(
        path: '/admin/payments',
        query: {
          'q': _q,
          'status': _status,
          'method': _method,
          'date_from': _range == null ? null : _d(_range!.start),
          'date_to': _range == null ? null : _d(_range!.end),
        },
        emptyIcon: Icons.receipt_long_outlined,
        emptyTitle: tr(context, 'No payments found', 'Hakuna malipo'),
        onMeta: (m) {
          if (mounted) setState(() => _meta = m);
        },
        header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AdminSearchField(
            hint: tr(context, 'Reference, phone, name or email', 'Kumbukumbu, simu, jina au barua pepe'),
            onChanged: (v) => setState(() => _q = v),
          ),
          FilterChips(
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              (null, tr(context, 'All statuses', 'Hali zote')),
              for (final s in ['success', 'pending', 'failed', 'cancelled']) (s, StatusPill.labelFor(context, s)),
            ],
          ),
          const SizedBox(height: 6),
          if (_methods.isNotEmpty) ...[
            FilterChips(
              value: _method,
              onChanged: (v) => setState(() => _method = v),
              options: [(null, tr(context, 'All methods', 'Njia zote')), ..._methods.map((m) => (m.$1, m.$2))],
            ),
            const SizedBox(height: 6),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range_rounded, size: 18),
                  label: Text(
                    _range == null
                        ? tr(context, 'Any date', 'Tarehe yoyote')
                        : '${fmtDate(_range!.start.toIso8601String())} - ${fmtDate(_range!.end.toIso8601String())}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_range != null)
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _range = null)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              '${tr(context, 'Successful total', 'Jumla iliyofanikiwa')}: ${money(asNum(_meta['total_success_amount']))}'
              ' · ${fmtInt(asNum(_meta['total']))} ${tr(context, 'payments', 'malipo')}',
              style: text.labelMedium!.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        itemBuilder: (context, p) => _PaymentTile(payment: p),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});
  final Json payment;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = payment;
    final user = asMap(p['user']);
    final plan = asMap(p['plan']);
    return AdminCard(
      onTap: () => _showDetail(context, p),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(user['name']).isEmpty ? str(p['phone']) : str(user['name']),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
            Text('${str(plan['name']).isEmpty ? '-' : str(plan['name'])} · ${str(p['payment_method']).toUpperCase()}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
            const SizedBox(height: 2),
            Text('${str(p['reference'])} · ${fmtDate(p['created_at'], time: true)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelSmall!.copyWith(color: AppColors.textDim)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(money(asNum(p['amount']), str(p['currency']).isEmpty ? 'TZS' : str(p['currency'])),
              style: text.labelLarge!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          StatusPill(str(p['status'])),
        ]),
      ]),
    );
  }

  static void _showDetail(BuildContext context, Json p) {
    final user = asMap(p['user']);
    final plan = asMap(p['plan']);
    showAdminSheet<void>(
      context,
      title: tr(context, 'Payment', 'Malipo'),
      builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(money(asNum(p['amount']), str(p['currency']).isEmpty ? 'TZS' : str(p['currency'])),
                style: Theme.of(c).textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
          ),
          StatusPill(str(p['status'])),
        ]),
        const SizedBox(height: 12),
        InfoRow(tr(c, 'Reference', 'Kumbukumbu'), str(p['reference']), mono: true, copy: true),
        InfoRow(tr(c, 'Provider reference', 'Kumbukumbu ya mtoa huduma'), str(p['provider_reference']), mono: true, copy: true),
        InfoRow(tr(c, 'Method', 'Njia'), str(p['payment_method'])),
        InfoRow(tr(c, 'Phone', 'Simu'), str(p['phone']), copy: true),
        InfoRow(tr(c, 'Created', 'Imeundwa'), fmtDate(p['created_at'], time: true)),
        InfoRow(tr(c, 'Paid', 'Imelipwa'), p['paid_at'] == null ? '' : fmtDate(p['paid_at'], time: true)),
        const Divider(height: 24),
        InfoRow(tr(c, 'Plan', 'Kifurushi'), str(plan['name'])),
        InfoRow(tr(c, 'Plan type', 'Aina'), str(plan['type'])),
        const Divider(height: 24),
        InfoRow(tr(c, 'User', 'Mtumiaji'), str(user['name'])),
        InfoRow('User ID', str(user['id']), mono: true),
        InfoRow(tr(c, 'Email', 'Barua pepe'), str(user['email']), copy: true),
        InfoRow(tr(c, 'User phone', 'Simu ya mtumiaji'), str(user['phone']), copy: true),
      ]),
    );
  }
}
