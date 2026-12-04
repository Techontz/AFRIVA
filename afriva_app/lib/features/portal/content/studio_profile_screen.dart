import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../portal_kit.dart';
import 'content_kit.dart';
import 'image_pick.dart';

const _countries = ['TZ', 'KE', 'UG', 'RW', 'NG', 'GH', 'ZA', 'ET'];
const _providers = {
  'mpesa': 'M-Pesa',
  'mixx': 'Mixx by Yas',
  'airtel': 'Airtel Money',
  'halopesa': 'HaloPesa',
  'tpesa': 'T-Pesa',
};

/// `/portal/profile` (studio): GET / PUT /studio/profile, incl. logo upload
/// and the payout account.
class StudioProfileScreen extends StatelessWidget {
  const StudioProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = PortalApi.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Studio profile', 'Wasifu wa studio')),
      ),
      body: PortalLoader<Map<String, dynamic>>(
        load: () async =>
            asMap(asMap(await api.data('/studio/profile'))['company']),
        builder: (context, company, reload) =>
            _ProfileForm(key: ValueKey(company['id']), company: company),
      ),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({super.key, required this.company});
  final Map<String, dynamic> company;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late Map<String, dynamic> _c = widget.company;
  late final Map<String, dynamic> _p = asMap(widget.company['payout']);
  late final _name = TextEditingController(text: asStr(_c['name']));
  late final _email = TextEditingController(text: asStr(_c['email']));
  late final _phone = TextEditingController(text: asStr(_c['phone']));
  late final _about = TextEditingController(text: asStr(_c['description']));
  late final _bank = TextEditingController(text: asStr(_p['bank_name']));
  late final _accName = TextEditingController(text: asStr(_p['account_name']));
  late final _accNumber = TextEditingController(
    text: asStr(_p['account_number']),
  );
  late String _country = asStr(_c['country']).isEmpty
      ? 'TZ'
      : asStr(_c['country']).toUpperCase();
  late String _method = asStr(_p['method']);
  late String _provider = _providers.containsKey(asStr(_p['provider']))
      ? asStr(_p['provider'])
      : 'mpesa';
  late String _logoUrl = asStr(_c['logo_url']);
  PickedImage? _logo;
  bool _saving = false;
  Object? _error;

  @override
  void dispose() {
    for (final c in [
      _name,
      _email,
      _phone,
      _about,
      _bank,
      _accName,
      _accNumber,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _err(String f) => fieldErr(_error, f);

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      portalToast(
        context,
        tr(context, 'Studio name is required.', 'Jina la studio linahitajika.'),
      );
      return;
    }
    final fields = <String, String>{
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'phone': _phone.text.trim(),
      'country': _country,
      'description': _about.text.trim(),
      // Payout fields only when a method is chosen, and only those that belong to it.
      if (_method.isNotEmpty) ...{
        'payout_method': _method,
        'payout_account_name': _accName.text.trim(),
        'payout_account_number': _accNumber.text.trim(),
        if (_method == 'bank')
          'payout_bank_name': _bank.text.trim()
        else
          'payout_provider': _provider,
      },
    };
    Object body;
    if (_logo != null) {
      final fd = FormData();
      fields.forEach((k, v) => fd.fields.add(MapEntry(k, v)));
      fd.files.add(MapEntry('logo', _logo!.toMultipart()));
      fd.fields.add(const MapEntry('_method', 'PUT'));
      body = fd;
    } else {
      body = {
        for (final e in fields.entries)
          e.key: e.value.isEmpty && e.key != 'name' ? null : e.value,
        'logo_url': _logoUrl.isEmpty ? null : _logoUrl,
      };
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = PortalApi.of(context);
      final res = asMap(
        body is FormData
            ? await api.post('/studio/profile', body: body)
            : await api.put('/studio/profile', body: body),
      );
      if (!mounted) return;
      final company = asMap(res['company']);
      setState(() {
        if (company.isNotEmpty) _c = company;
        _logo = null;
        _logoUrl = asStr(_c['logo_url']);
      });
      portalToast(
        context,
        tr(context, 'Profile updated.', 'Wasifu umesasishwa.'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      portalError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController c,
    String key, {
    TextInputType? type,
    int lines = 1,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(label),
          TextField(
            controller: c,
            keyboardType: type,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 3,
            decoration: portalInput(hint: hint, error: _err(key)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final share = asNum(_c['revenue_share_percent']);
    return PortalList(
      children: [
        PortalCard(
          title: tr(context, 'Partnership', 'Ushirikiano'),
          child: Column(
            children: [
              KvRow(
                tr(context, 'Revenue share', 'Mgao wa mapato'),
                '${share.toStringAsFixed(0)}%',
                valueColor: AppColors.primary,
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(context, 'Status', 'Hali'),
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                  StatusChip(asStr(_c['status'])),
                ],
              ),
              if (_c['dramas_count'] != null)
                KvRow(
                  tr(context, 'Dramas', 'Tamthilia'),
                  count(_c['dramas_count']),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Logo', 'Nembo'),
          child: ImagePickBox(
            label: tr(
              context,
              'Studio logo (square)',
              'Nembo ya studio (mraba)',
            ),
            url: _logoUrl,
            picked: _logo,
            aspectRatio: 1,
            width: 100,
            error: _err('logo') ?? _err('logo_url'),
            onPicked: (p) => setState(() => _logo = p),
            onCleared: () => setState(() {
              _logo = null;
              _logoUrl = '';
            }),
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Details', 'Maelezo'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                tr(context, 'Studio name', 'Jina la studio'),
                _name,
                'name',
              ),
              _field(
                tr(context, 'Email', 'Barua pepe'),
                _email,
                'email',
                type: TextInputType.emailAddress,
              ),
              _field(
                tr(context, 'Phone', 'Simu'),
                _phone,
                'phone',
                type: TextInputType.phone,
                hint: '+255 7xx xxx xxx',
              ),
              FieldLabel(tr(context, 'Country', 'Nchi')),
              DropdownButtonFormField<String>(
                initialValue: _country,
                isExpanded: true,
                items: [
                  for (final c in {..._countries, _country})
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() => _country = v ?? 'TZ'),
                decoration: portalInput(error: _err('country')),
              ),
              const SizedBox(height: 14),
              _field(
                tr(context, 'About the studio', 'Kuhusu studio'),
                _about,
                'description',
                lines: 4,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Payout account', 'Akaunti ya malipo'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(
                  context,
                  'Where Afriva sends your share.',
                  'Mahali Afriva inapotuma mgao wako.',
                ),
                style: TextStyle(fontSize: 12, color: AppColors.textDim),
              ),
              const SizedBox(height: 10),
              FieldLabel(tr(context, 'Method', 'Njia')),
              DropdownButtonFormField<String>(
                initialValue: _method,
                isExpanded: true,
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(tr(context, 'Not set', 'Haijawekwa')),
                  ),
                  DropdownMenuItem(
                    value: 'mobile_money',
                    child: Text(tr(context, 'Mobile money', 'Pesa kwa simu')),
                  ),
                  DropdownMenuItem(
                    value: 'bank',
                    child: Text(tr(context, 'Bank', 'Benki')),
                  ),
                ],
                onChanged: (v) => setState(() => _method = v ?? ''),
                decoration: portalInput(error: _err('payout_method')),
              ),
              const SizedBox(height: 14),
              if (_method == 'bank')
                _field(
                  tr(context, 'Bank name', 'Jina la benki'),
                  _bank,
                  'payout_bank_name',
                ),
              if (_method == 'mobile_money') ...[
                FieldLabel(tr(context, 'Provider', 'Mtandao')),
                DropdownButtonFormField<String>(
                  initialValue: _provider,
                  isExpanded: true,
                  items: [
                    for (final e in _providers.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _provider = v ?? 'mpesa'),
                  decoration: portalInput(error: _err('payout_provider')),
                ),
                const SizedBox(height: 14),
              ],
              if (_method.isNotEmpty) ...[
                _field(
                  tr(context, 'Account name', 'Jina la akaunti'),
                  _accName,
                  'payout_account_name',
                ),
                _field(
                  _method == 'bank'
                      ? tr(context, 'Account number', 'Namba ya akaunti')
                      : tr(context, 'Wallet number', 'Namba ya simu ya malipo'),
                  _accNumber,
                  'payout_account_number',
                  type: _method == 'bank'
                      ? TextInputType.text
                      : TextInputType.phone,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        PillButton(
          label: tr(context, 'Save profile', 'Hifadhi wasifu'),
          loading: _saving,
          expand: true,
          onPressed: _save,
        ),
      ],
    );
  }
}
