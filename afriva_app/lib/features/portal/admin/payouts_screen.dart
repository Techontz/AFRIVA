import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'company_form.dart' show providerLabel;
import 'users_screen.dart' show loadCompanyOptions;

/// Admin > Payouts: money sent to studios. Create, mark paid / pending.
class AdminPayoutsScreen extends StatefulWidget {
  const AdminPayoutsScreen({super.key});

  @override
  State<AdminPayoutsScreen> createState() => _AdminPayoutsScreenState();
}

class _AdminPayoutsScreenState extends State<AdminPayoutsScreen> {
  final _list = PagedListController();
  String? _status;
  int? _companyId;
  List<(int, String)> _companies = const [];

  @override
  void initState() {
    super.initState();
    loadCompanyOptions(context).then((v) {
      if (mounted) setState(() => _companies = v);
    }, onError: (_) {});
  }

  Future<void> _create() async {
    final saved = await showAdminSheet<Json>(
      context,
      title: tr(context, 'New payout', 'Malipo mapya kwa studio'),
      builder: (_) => _PayoutForm(companies: _companies),
    );
    if (saved != null) _list.reload();
  }

  Future<void> _edit(Json p) async {
    final saved = await showAdminSheet<Json>(
      context,
      title: tr(context, 'Payout', 'Malipo kwa studio'),
      builder: (_) => _PayoutForm(companies: _companies, payout: p),
    );
    if (saved != null) _list.replace(saved);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Payouts', 'Malipo kwa studio'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, 'New payout', 'Malipo mapya')),
      ),
      body: PagedList(
        path: '/admin/payouts',
        controller: _list,
        query: {'status': _status, 'company_id': _companyId},
        emptyIcon: Icons.payments_outlined,
        emptyTitle: tr(context, 'No payouts yet', 'Hakuna malipo bado'),
        header: Column(children: [
          const SizedBox(height: 4),
          FilterChips(
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              (null, tr(context, 'All', 'Zote')),
              ('pending', StatusPill.labelFor(context, 'pending')),
              ('paid', StatusPill.labelFor(context, 'paid')),
            ],
          ),
          if (_companies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: AdminDropdown<int?>(
                label: tr(context, 'Company', 'Kampuni'),
                value: _companyId,
                items: [(null, tr(context, 'All companies', 'Kampuni zote')), ..._companies],
                onChanged: (v) => setState(() => _companyId = v),
              ),
            ),
          const SizedBox(height: 4),
        ]),
        itemBuilder: (context, p) {
          final text = Theme.of(context).textTheme;
          final company = asMap(p['company']);
          return AdminCard(
            onTap: () => _edit(p),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(company['name']),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                  Text('${str(p['reference']).isEmpty ? '-' : str(p['reference'])} · ${fmtDate(p['created_at'])}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
                  if (str(p['notes']).isNotEmpty)
                    Text(str(p['notes']), maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelSmall!.copyWith(color: AppColors.textDim)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(money(asNum(p['amount'])), style: text.labelLarge!.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                StatusPill(str(p['status'])),
              ]),
            ]),
          );
        },
      ),
    );
  }
}

class _PayoutForm extends StatefulWidget {
  const _PayoutForm({required this.companies, this.payout});
  final List<(int, String)> companies;
  final Json? payout;

  @override
  State<_PayoutForm> createState() => _PayoutFormState();
}

class _PayoutFormState extends State<_PayoutForm> with AdminFormState {
  late final Json p = widget.payout ?? {};
  bool get editing => widget.payout != null;
  late int? _companyId = asNum(p['company_id'])?.toInt() ?? (widget.companies.isEmpty ? null : widget.companies.first.$1);
  late final _amount = TextEditingController(text: str(p['amount']));
  late final _reference = TextEditingController(text: str(p['reference']));
  late final _notes = TextEditingController(text: str(p['notes']));
  late String _status = str(p['status']).isEmpty ? 'pending' : str(p['status']);
  Json? _balance;

  @override
  void initState() {
    super.initState();
    _loadBalance();
  }

  Future<void> _loadBalance() async {
    final id = _companyId;
    if (id == null) return;
    setState(() => _balance = null);
    try {
      final s = asMap(await PortalApi.of(context).data('/admin/companies/$id/stats'));
      if (mounted && id == _companyId) setState(() => _balance = asMap(s['earnings']));
    } catch (_) {}
  }

  Future<void> _save() async {
    final body = <String, dynamic>{
      if (!editing) 'company_id': _companyId,
      'amount': intOrNull(_amount),
      'status': _status,
      'reference': textOrNull(_reference),
      'notes': textOrNull(_notes),
    };
    final api = PortalApi.of(context);
    Json? saved;
    final ok = await submit(() async {
      saved = asMap(editing ? await api.put('/admin/payouts/${p['id']}', body: body) : await api.post('/admin/payouts', body: body));
    });
    if (ok && mounted) {
      portalToast(context, tr(context, 'Payout saved', 'Malipo yamehifadhiwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = asMap(asMap(p['company'])['payout']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (editing)
        InfoRow(tr(context, 'Company', 'Kampuni'), str(asMap(p['company'])['name']))
      else
        AdminDropdown<int?>(
          label: tr(context, 'Company', 'Kampuni'),
          value: _companyId,
          error: err('company_id'),
          items: widget.companies,
          onChanged: (v) {
            setState(() => _companyId = v);
            _loadBalance();
          },
        ),
      if (_balance != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AdminCard(
            child: Column(children: [
              InfoRow(tr(context, 'Earned', 'Mapato'), money(asNum(_balance!['total']))),
              InfoRow(tr(context, 'Paid out', 'Yaliyolipwa'), money(asNum(_balance!['paid_out']))),
              InfoRow(tr(context, 'Balance due', 'Salio linalodaiwa'), money(asNum(_balance!['pending_payout']))),
            ]),
          ),
        ),
      if (account.isNotEmpty && str(account['method']).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AdminCard(
            child: Column(children: [
              InfoRow(
                tr(context, 'Send to', 'Tuma kwa'),
                str(account['method']) == 'bank' ? str(account['bank_name']) : providerLabel(str(account['provider'])),
              ),
              InfoRow(tr(context, 'Account name', 'Jina la akaunti'), str(account['account_name'])),
              InfoRow(tr(context, 'Account number', 'Namba ya akaunti'), str(account['account_number']), mono: true, copy: true),
            ]),
          ),
        ),
      AdminField(controller: _amount, label: tr(context, 'Amount (TZS)', 'Kiasi (TZS)'), error: err('amount'), keyboard: TextInputType.number),
      AdminDropdown<String>(
        label: tr(context, 'Status', 'Hali'),
        value: _status,
        error: err('status'),
        items: [('pending', StatusPill.labelFor(context, 'pending')), ('paid', StatusPill.labelFor(context, 'paid'))],
        onChanged: (v) => setState(() => _status = v ?? _status),
      ),
      AdminField(
        controller: _reference,
        label: tr(context, 'Transaction reference', 'Kumbukumbu ya muamala'),
        hint: 'TXN-…',
        helper: editing ? null : tr(context, 'Generated when empty', 'Hutengenezwa ikiwa tupu'),
        error: err('reference'),
        mono: true,
      ),
      AdminField(controller: _notes, label: tr(context, 'Notes', 'Maelezo'), error: err('notes'), maxLines: 3),
      if (editing && p['paid_at'] != null) InfoRow(tr(context, 'Paid at', 'Ililipwa'), fmtDate(p['paid_at'], time: true)),
      SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
    ]);
  }
}
