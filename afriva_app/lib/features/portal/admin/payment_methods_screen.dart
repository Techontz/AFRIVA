import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

/// Config keys per method type, as on the website (secret = obscured input).
const _configFields = <String, List<(String, bool)>>{
  'mobile_money': [('api_key', true), ('api_secret', true), ('shortcode', false), ('callback_url', false)],
  'card': [('public_key', false), ('secret_key', true), ('merchant_id', false)],
  'bank': [('api_key', true), ('account_number', false), ('merchant_id', false)],
};

String _configLabel(BuildContext context, String k) => switch (k) {
      'api_key' => tr(context, 'API key', 'Ufunguo wa API'),
      'api_secret' => tr(context, 'API secret', 'Siri ya API'),
      'shortcode' => tr(context, 'Shortcode', 'Shortcode'),
      'callback_url' => tr(context, 'Callback URL', 'URL ya callback'),
      'public_key' => tr(context, 'Public key', 'Ufunguo wa umma'),
      'secret_key' => tr(context, 'Secret key', 'Ufunguo wa siri'),
      'merchant_id' => tr(context, 'Merchant ID', 'Kitambulisho cha mfanyabiashara'),
      'account_number' => tr(context, 'Account number', 'Namba ya akaunti'),
      _ => k,
    };

/// Admin > Payment methods: enable at checkout, mark integrated, API keys.
class AdminPaymentMethodsScreen extends StatefulWidget {
  const AdminPaymentMethodsScreen({super.key});

  @override
  State<AdminPaymentMethodsScreen> createState() => _AdminPaymentMethodsScreenState();
}

class _AdminPaymentMethodsScreenState extends State<AdminPaymentMethodsScreen> {
  Key _key = UniqueKey();
  List<Json>? _rows;

  Future<List<Json>> _load() async {
    final rows = asList(await PortalApi.of(context).data('/admin/payment-methods'));
    _rows = rows;
    return rows;
  }

  Future<void> _update(Json m, Json body, String msg) async {
    final i = _rows?.indexWhere((x) => x['id'] == m['id']) ?? -1;
    final before = Json.from(m);
    if (i >= 0) setState(() => _rows![i] = {...m, ...body});
    try {
      await PortalApi.of(context).put('/admin/payment-methods/${m['id']}', body: body);
      if (mounted) portalToast(context, msg);
    } catch (e) {
      if (i >= 0 && mounted) setState(() => _rows![i] = before);
      if (mounted) portalError(context, e);
    }
  }

  Future<void> _configure(Json m) async {
    final saved = await showAdminSheet<Json>(
      context,
      title: tr(context, 'Configure ${m['name']}', 'Sanidi ${m['name']}'),
      builder: (_) => _ConfigForm(method: m),
    );
    if (saved != null) setState(() => _key = UniqueKey());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Payment methods', 'Njia za malipo'))),
      body: PortalLoader<List<Json>>(
        key: _key,
        load: _load,
        builder: (context, _, _) {
          final rows = _rows ?? const <Json>[];
          if (rows.isEmpty) {
            return ScrollableFill(
              child: StateMessage(icon: Icons.account_balance_wallet_outlined, title: tr(context, 'No payment methods', 'Hakuna njia za malipo')),
            );
          }
          final text = Theme.of(context).textTheme;
          final groups = [
            ('mobile_money', Icons.phone_android_rounded, tr(context, 'Mobile money', 'Pesa ya simu')),
            ('card', Icons.credit_card_rounded, tr(context, 'Cards', 'Kadi')),
            ('bank', Icons.account_balance_rounded, tr(context, 'Bank', 'Benki')),
          ];
          final known = groups.map((g) => g.$1).toSet();
          final other = rows.where((m) => !known.contains(m['type'])).toList();
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              for (final (type, icon, title) in groups) ...[
                if (rows.any((m) => m['type'] == type)) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 0, 8),
                    child: Row(children: [
                      Icon(icon, size: 18, color: AppColors.textMuted),
                      const SizedBox(width: 8),
                      Text(title, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  for (final m in (rows.where((m) => m['type'] == type).toList()
                    ..sort((a, b) => ((asNum(a['sort_order']) ?? 0) - (asNum(b['sort_order']) ?? 0)).toInt())))
                    _tile(context, m),
                ],
              ],
              for (final m in other) _tile(context, m),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, Json m) {
    final text = Theme.of(context).textTheme;
    final name = str(m['name']);
    Color bg = AppColors.surface2;
    final hex = str(m['color']).replaceAll('#', '');
    if (hex.length == 6) bg = Color(int.tryParse('FF$hex', radix: 16) ?? 0xFF262626);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AdminCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 44,
                height: 44,
                color: bg,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(4),
                child: str(m['logo_url']).isNotEmpty
                    ? NetImage(str(m['logo_url']), fit: BoxFit.contain)
                    : Text(name.length >= 2 ? name.substring(0, 2).toUpperCase() : name,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                Text(str(m['code']), style: text.labelSmall!.copyWith(color: AppColors.textDim, fontFamily: 'monospace')),
              ]),
            ),
            m['is_integrated'] == true
                ? StatusPill('live', label: tr(context, 'Live', 'Hai'))
                : StatusPill('pending', label: tr(context, 'Not connected', 'Haijaunganishwa')),
          ]),
          const SizedBox(height: 6),
          _switchRow(
            context,
            tr(context, 'Enabled at checkout', 'Inapatikana wakati wa kulipa'),
            m['is_enabled'] == true,
            (v) => _update(m, {'is_enabled': v},
                v ? tr(context, '$name enabled', '$name imewashwa') : tr(context, '$name disabled', '$name imezimwa')),
          ),
          _switchRow(
            context,
            tr(context, 'Provider integrated', 'Mtoa huduma ameunganishwa'),
            m['is_integrated'] == true,
            (v) => _update(m, {'is_integrated': v},
                v ? tr(context, '$name marked integrated', '$name imewekwa kuunganishwa') : tr(context, '$name marked not integrated', '$name imewekwa haijaunganishwa')),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _configure(m),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: Text(tr(context, 'Configure', 'Sanidi')),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _switchRow(BuildContext context, String label, bool value, ValueChanged<bool> onChanged) => Row(children: [
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: AppColors.textMuted))),
        Switch.adaptive(value: value, activeTrackColor: AppColors.primary, onChanged: onChanged),
      ]);
}

class _ConfigForm extends StatefulWidget {
  const _ConfigForm({required this.method});
  final Json method;

  @override
  State<_ConfigForm> createState() => _ConfigFormState();
}

class _ConfigFormState extends State<_ConfigForm> with AdminFormState {
  late final _fields = _configFields[str(widget.method['type'])] ?? const <(String, bool)>[];
  late final _config = asMap(widget.method['config']);
  late final _ctrl = {
    for (final (k, secret) in _fields) k: TextEditingController(text: secret ? '' : str(_config[k])),
  };
  late final _name = TextEditingController(text: str(widget.method['name']));
  late final _logo = TextEditingController(text: str(widget.method['logo_url']));
  late final _color = TextEditingController(text: str(widget.method['color']));
  late final _sort = TextEditingController(text: str(widget.method['sort_order'] ?? 0));

  Future<void> _save() async {
    // Only send filled keys so blank secrets don't wipe stored values (as on the web).
    final config = <String, String>{
      for (final e in _ctrl.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    };
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'logo_url': textOrNull(_logo),
      'color': textOrNull(_color),
      'sort_order': intOrNull(_sort) ?? 0,
      if (config.isNotEmpty) 'config': {..._config.map((k, v) => MapEntry(k, v)), ...config},
    };
    final api = PortalApi.of(context);
    Json? saved;
    final ok = await submit(() async => saved = asMap(await api.put('/admin/payment-methods/${widget.method['id']}', body: body)));
    if (ok && mounted) {
      portalToast(context, tr(context, '${_name.text.trim()} saved', '${_name.text.trim()} imehifadhiwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.shield_outlined, size: 18, color: Color(0xFF22C55E)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr(context,
                  'Keys are stored encrypted. Secret fields are never shown; leave them empty to keep the saved value. Server environment variables (e.g. MPESA_API_KEY) take priority.',
                  'Funguo huhifadhiwa kwa usimbaji fiche. Sehemu za siri hazionyeshwi; ziache tupu kubaki na thamani iliyohifadhiwa. Vigezo vya mazingira ya seva (k.m. MPESA_API_KEY) hupewa kipaumbele.'),
              style: text.bodySmall!.copyWith(color: AppColors.textMuted),
            ),
          ),
        ]),
      ),
      for (final (k, secret) in _fields)
        AdminField(
          controller: _ctrl[k]!,
          label: _configLabel(context, k),
          hint: secret && str(_config[k]).isNotEmpty ? '•••••••• ${tr(context, '(saved)', '(imehifadhiwa)')}' : null,
          error: err('config.$k') ?? err('config'),
          obscure: secret,
          mono: true,
        ),
      const SizedBox(height: 6),
      AdminField(controller: _name, label: tr(context, 'Display name', 'Jina linaloonekana'), error: err('name')),
      AdminField(controller: _logo, label: tr(context, 'Logo URL', 'URL ya nembo'), error: err('logo_url'), keyboard: TextInputType.url),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: AdminField(controller: _color, label: tr(context, 'Colour (#hex)', 'Rangi (#hex)'), error: err('color'), mono: true)),
        const SizedBox(width: 10),
        Expanded(
          child: AdminField(
            controller: _sort,
            label: tr(context, 'Sort order', 'Mpangilio'),
            error: err('sort_order'),
            keyboard: const TextInputType.numberWithOptions(signed: true),
          ),
        ),
      ]),
      SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
    ]);
  }
}
