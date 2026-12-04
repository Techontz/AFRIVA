import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'companies_screen.dart';

/// Create (company == null) or edit a company. Resolves to the saved company.
Future<Json?> showCompanyForm(BuildContext context, {Json? company}) {
  return showAdminSheet<Json>(
    context,
    title: company == null ? tr(context, 'New company', 'Kampuni mpya') : tr(context, 'Edit company', 'Hariri kampuni'),
    builder: (_) => _CompanyForm(company: company),
  );
}

const payoutProviders = ['mpesa', 'mixx', 'airtel', 'halopesa', 'tpesa'];

String providerLabel(String p) => switch (p) {
      'mpesa' => 'M-Pesa',
      'mixx' => 'Mixx by Yas',
      'airtel' => 'Airtel Money',
      'halopesa' => 'HaloPesa',
      'tpesa' => 'T-Pesa',
      _ => p,
    };

class _CompanyForm extends StatefulWidget {
  const _CompanyForm({this.company});
  final Json? company;

  @override
  State<_CompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends State<_CompanyForm> with AdminFormState {
  late final Json c = widget.company ?? {};
  bool get editing => widget.company != null;

  late final _name = TextEditingController(text: str(c['name']));
  late final _slug = TextEditingController(text: str(c['slug']));
  late final _email = TextEditingController(text: str(c['email']));
  late final _phone = TextEditingController(text: str(c['phone']));
  late final _country = TextEditingController(text: str(c['country']).isEmpty ? 'TZ' : str(c['country']));
  late final _logoUrl = TextEditingController(text: str(c['logo_url']));
  late final _share = TextEditingController(text: c['revenue_share_percent'] == null ? '' : _pct(c['revenue_share_percent']));
  late final _description = TextEditingController(text: str(c['description']));
  late String _status = str(c['status']).isEmpty ? 'active' : str(c['status']);
  late final _payout = asMap(c['payout']);
  late String? _payoutMethod = str(_payout['method']).isEmpty ? null : str(_payout['method']);
  late String? _payoutProvider = str(_payout['provider']).isEmpty ? null : str(_payout['provider']);
  late final _bankName = TextEditingController(text: str(_payout['bank_name']));
  late final _accountName = TextEditingController(text: str(_payout['account_name']));
  late final _accountNumber = TextEditingController(text: str(_payout['account_number']));
  final _ownerName = TextEditingController();
  final _ownerEmail = TextEditingController();
  final _ownerPhone = TextEditingController();
  final _ownerPassword = TextEditingController();
  PlatformFile? _logo;
  bool _showPassword = false;

  static String _pct(Object? v) {
    final n = asNum(v) ?? 0;
    return n == n.roundToDouble() ? '${n.round()}' : '$n';
  }

  Future<void> _pickLogo() async {
    try {
      final f = await FilePicker.pickFile(type: FileType.image);
      if (f != null && mounted) setState(() => _logo = f);
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  Future<void> _save() async {
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      if (_slug.text.trim().isNotEmpty) 'slug': _slug.text.trim(),
      'email': textOrNull(_email),
      'phone': textOrNull(_phone),
      'country': textOrNull(_country)?.toUpperCase(),
      if (_logo == null) 'logo_url': textOrNull(_logoUrl),
      if (_share.text.trim().isNotEmpty) 'revenue_share_percent': numOrNull(_share),
      'status': _status,
      'description': textOrNull(_description),
    };
    if (editing) {
      body.addAll({
        'payout_method': _payoutMethod,
        'payout_provider': _payoutMethod == 'mobile_money' ? _payoutProvider : null,
        'payout_bank_name': _payoutMethod == 'bank' ? textOrNull(_bankName) : null,
        'payout_account_name': textOrNull(_accountName),
        'payout_account_number': textOrNull(_accountNumber),
        if (_ownerPassword.text.isNotEmpty) 'owner_password': _ownerPassword.text,
      });
    } else {
      body.addAll({
        'owner_name': _ownerName.text.trim(),
        'owner_email': _ownerEmail.text.trim(),
        'owner_password': _ownerPassword.text,
        'owner_phone': textOrNull(_ownerPhone),
      });
    }

    final api = PortalApi.of(context);
    final path = editing ? '/admin/companies/${c['id']}' : '/admin/companies';
    Json? saved;
    final ok = await submit(() async {
      Object? res;
      if (_logo != null) {
        // Multipart: Laravel reads files only on POST, so updates spoof PUT.
        final bytes = await _logo!.xFile.readAsBytes();
        final form = FormData.fromMap({
          for (final e in body.entries)
            if (e.value != null) e.key: '${e.value}',
          if (editing) '_method': 'PUT',
          'logo': MultipartFile.fromBytes(bytes, filename: _logo!.name),
        });
        res = await api.post(path, body: form);
      } else {
        res = editing ? await api.put(path, body: body) : await api.post(path, body: body);
      }
      saved = asMap(res);
    });
    if (ok && mounted) {
      portalToast(context, tr(context, 'Company saved', 'Kampuni imehifadhiwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final statuses = [
      ('active', StatusPill.labelFor(context, 'active')),
      ('pending', StatusPill.labelFor(context, 'pending')),
      ('suspended', StatusPill.labelFor(context, 'suspended')),
      if (editing) ('rejected', StatusPill.labelFor(context, 'rejected')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          if (_logo == null)
            CompanyLogo(url: _logoUrl.text, name: _name.text, size: 56)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FutureBuilder(
                future: _logo!.xFile.readAsBytes(),
                builder: (_, s) => s.hasData
                    ? Image.memory(s.data!, width: 56, height: 56, fit: BoxFit.cover)
                    : Container(width: 56, height: 56, color: AppColors.surface2),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextButton.icon(
                onPressed: _pickLogo,
                icon: const Icon(Icons.image_outlined),
                label: Text(tr(context, 'Upload logo', 'Pakia nembo')),
              ),
              if (err('logo') != null) Text(err('logo')!, style: text.bodySmall!.copyWith(color: AppColors.danger)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        AdminField(controller: _name, label: tr(context, 'Company name', 'Jina la kampuni'), error: err('name')),
        AdminField(
          controller: _slug,
          label: tr(context, 'Slug (optional)', 'Slug (si lazima)'),
          error: err('slug'),
          mono: true,
        ),
        AdminField(controller: _email, label: tr(context, 'Email', 'Barua pepe'), error: err('email'), keyboard: TextInputType.emailAddress),
        AdminField(controller: _phone, label: tr(context, 'Phone', 'Simu'), error: err('phone'), keyboard: TextInputType.phone),
        AdminField(controller: _country, label: tr(context, 'Country (2 letters)', 'Nchi (herufi 2)'), error: err('country')),
        if (_logo == null)
          AdminField(controller: _logoUrl, label: tr(context, 'Logo URL', 'URL ya nembo'), error: err('logo_url'), keyboard: TextInputType.url),
        AdminField(
          controller: _share,
          label: tr(context, 'Creator revenue share %', 'Asilimia ya mapato ya mtayarishaji'),
          helper: tr(context, 'Empty = platform default', 'Tupu = chaguo-msingi la jukwaa'),
          error: err('revenue_share_percent'),
          keyboard: const TextInputType.numberWithOptions(decimal: true),
        ),
        AdminDropdown<String>(
          label: tr(context, 'Status', 'Hali'),
          value: _status,
          items: statuses,
          error: err('status'),
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        AdminField(
          controller: _description,
          label: tr(context, 'Description', 'Maelezo'),
          error: err('description'),
          maxLines: 4,
        ),
        if (!editing) ...[
          _subtitle(context, tr(context, 'Owner account', 'Akaunti ya mmiliki')),
          AdminField(controller: _ownerName, label: tr(context, 'Owner name', 'Jina la mmiliki'), error: err('owner_name')),
          AdminField(
            controller: _ownerEmail,
            label: tr(context, 'Owner email', 'Barua pepe ya mmiliki'),
            error: err('owner_email'),
            keyboard: TextInputType.emailAddress,
          ),
          AdminField(
            controller: _ownerPhone,
            label: tr(context, 'Owner phone (optional)', 'Simu ya mmiliki (si lazima)'),
            error: err('owner_phone'),
            keyboard: TextInputType.phone,
          ),
        ],
        if (editing) ...[
          _subtitle(context, tr(context, 'Payout details', 'Taarifa za malipo')),
          AdminDropdown<String?>(
            label: tr(context, 'Payout method', 'Njia ya malipo'),
            value: _payoutMethod,
            error: err('payout_method'),
            items: [
              (null, tr(context, 'Not set', 'Haijawekwa')),
              ('mobile_money', tr(context, 'Mobile money', 'Pesa ya simu')),
              ('bank', tr(context, 'Bank', 'Benki')),
            ],
            onChanged: (v) => setState(() => _payoutMethod = v),
          ),
          if (_payoutMethod == 'mobile_money')
            AdminDropdown<String?>(
              label: tr(context, 'Network', 'Mtandao'),
              value: _payoutProvider,
              error: err('payout_provider'),
              items: [(null, '-'), for (final p in payoutProviders) (p, providerLabel(p))],
              onChanged: (v) => setState(() => _payoutProvider = v),
            ),
          if (_payoutMethod == 'bank')
            AdminField(controller: _bankName, label: tr(context, 'Bank name', 'Jina la benki'), error: err('payout_bank_name')),
          AdminField(controller: _accountName, label: tr(context, 'Account name', 'Jina la akaunti'), error: err('payout_account_name')),
          AdminField(
            controller: _accountNumber,
            label: _payoutMethod == 'mobile_money'
                ? tr(context, 'Wallet number', 'Namba ya simu ya malipo')
                : tr(context, 'Account number', 'Namba ya akaunti'),
            error: err('payout_account_number'),
          ),
          _subtitle(context, tr(context, 'Owner login', 'Kuingia kwa mmiliki')),
        ],
        AdminField(
          controller: _ownerPassword,
          label: editing
              ? tr(context, 'New owner password (optional)', 'Nenosiri jipya la mmiliki (si lazima)')
              : tr(context, 'Owner password', 'Nenosiri la mmiliki'),
          error: err('owner_password'),
          obscure: !_showPassword,
          suffix: IconButton(
            icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _showPassword = !_showPassword),
          ),
        ),
        SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
      ],
    );
  }

  Widget _subtitle(BuildContext context, String s) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 0, 10),
        child: Text(s.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall!.copyWith(color: AppColors.textDim, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
      );
}
