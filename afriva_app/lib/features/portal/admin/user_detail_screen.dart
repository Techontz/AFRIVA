import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'users_screen.dart';

/// Admin > User detail with an edit sheet (name, role, status, studio, coins, password).
class AdminUserDetailScreen extends StatefulWidget {
  const AdminUserDetailScreen({super.key, required this.id, this.onUpdated});
  final int id;
  final ValueChanged<Json>? onUpdated;

  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  Key _key = UniqueKey();
  Json? _user;

  Future<Json> _load() async {
    final u = asMap(await PortalApi.of(context).data('/admin/users/${widget.id}'));
    if (mounted) setState(() => _user = u);
    return u;
  }

  Future<void> _edit() async {
    if (_user == null) return;
    final saved = await showAdminSheet<Json>(
      context,
      title: tr(context, 'Edit user', 'Hariri mtumiaji'),
      builder: (_) => _UserForm(user: _user!),
    );
    if (saved != null) {
      widget.onUpdated?.call(saved);
      setState(() => _key = UniqueKey());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(str(_user?['name']).isEmpty ? tr(context, 'User', 'Mtumiaji') : str(_user!['name'])),
        actions: [IconButton(tooltip: tr(context, 'Edit', 'Hariri'), icon: const Icon(Icons.edit_outlined), onPressed: _edit)],
      ),
      body: PortalLoader<Json>(
        key: _key,
        load: _load,
        builder: (context, u, _) {
          final text = Theme.of(context).textTheme;
          final sub = u['active_subscription'] == null ? null : asMap(u['active_subscription']);
          final company = asMap(u['company']);
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Row(children: [
                UserAvatar(user: u, size: 64),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(u['name']), style: text.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, children: [
                      StatusPill(str(u['role'])),
                      StatusPill(str(u['status']).isEmpty ? 'active' : str(u['status'])),
                      if (u['is_vip'] == true) const StatusPill('vip', label: 'VIP'),
                    ]),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              StatGrid(children: [
                PortalStat(label: tr(context, 'Coins', 'Sarafu'), value: fmtInt(asNum(u['coins'])), icon: Icons.monetization_on_outlined),
                PortalStat(label: tr(context, 'Joined', 'Alijiunga'), value: fmtDate(u['created_at']), icon: Icons.event_outlined),
              ]),
              const SizedBox(height: 12),
              AdminSection(title: tr(context, 'Account', 'Akaunti'), children: [
                InfoRow('ID', '${u['id']}', mono: true),
                InfoRow(tr(context, 'Email', 'Barua pepe'), str(u['email']), copy: true),
                InfoRow(tr(context, 'Phone', 'Simu'), str(u['phone']), copy: true),
                InfoRow(tr(context, 'Studio', 'Studio'), str(company['name'])),
              ]),
              AdminSection(title: tr(context, 'Subscription', 'Usajili'), children: [
                if (sub == null)
                  Text(tr(context, 'No active subscription.', 'Hakuna usajili unaoendelea.'),
                      style: text.bodySmall!.copyWith(color: AppColors.textDim))
                else ...[
                  InfoRow(tr(context, 'Plan', 'Kifurushi'), str(asMap(sub['plan'])['name']).isEmpty ? str(sub['type']) : str(asMap(sub['plan'])['name'])),
                  InfoRow(tr(context, 'Type', 'Aina'), str(sub['type'])),
                  InfoRow(tr(context, 'Started', 'Ilianza'), fmtDate(sub['starts_at'])),
                  InfoRow(tr(context, 'Ends', 'Inaisha'), fmtDate(sub['ends_at'])),
                  if (sub['episodes_remaining'] != null)
                    InfoRow(tr(context, 'Episodes left', 'Episode zilizobaki'), '${sub['episodes_remaining']}'),
                ],
              ]),
            ],
          );
        },
      ),
    );
  }
}

class _UserForm extends StatefulWidget {
  const _UserForm({required this.user});
  final Json user;

  @override
  State<_UserForm> createState() => _UserFormState();
}

class _UserFormState extends State<_UserForm> with AdminFormState {
  late final Json u = widget.user;
  late final _name = TextEditingController(text: str(u['name']));
  late String _role = str(u['role']);
  late String _status = str(u['status']).isEmpty ? 'active' : str(u['status']);
  late int? _companyId = asNum(u['company_id'])?.toInt();
  final _adjust = TextEditingController();
  final _password = TextEditingController();
  List<(int, String)>? _companies;

  @override
  void initState() {
    super.initState();
    _adjust.addListener(() => setState(() {}));
    loadCompanyOptions(context).then((v) {
      if (mounted) setState(() => _companies = v);
    }, onError: (_) {
      if (mounted) setState(() => _companies = const []);
    });
  }

  Future<void> _save() async {
    final adjust = intOrNull(_adjust) ?? 0;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      if (_role != str(u['role'])) 'role': _role,
      if (_status != str(u['status'])) 'status': _status,
      'company_id': _role == 'company' ? _companyId : null,
      if (adjust != 0) 'coins_adjust': adjust,
      if (_password.text.isNotEmpty) 'password': _password.text,
    };
    final api = PortalApi.of(context);
    Json? saved;
    final ok = await submit(() async => saved = asMap(await api.put('/admin/users/${u['id']}', body: body)));
    if (ok && mounted) {
      portalToast(context, tr(context, 'User updated', 'Mtumiaji amesasishwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coins = (asNum(u['coins']) ?? 0).toInt();
    final adjust = intOrNull(_adjust) ?? 0;
    final next = (coins + adjust) < 0 ? 0 : coins + adjust;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdminField(controller: _name, label: tr(context, 'Name', 'Jina'), error: err('name')),
      AdminDropdown<String>(
        label: tr(context, 'Role', 'Jukumu'),
        value: _role,
        error: err('role'),
        items: [
          ('viewer', StatusPill.labelFor(context, 'viewer')),
          ('company', StatusPill.labelFor(context, 'company')),
          ('super_admin', StatusPill.labelFor(context, 'super_admin')),
        ],
        onChanged: (v) => setState(() => _role = v ?? _role),
      ),
      if (_role == 'company')
        _companies == null
            ? const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
            : AdminDropdown<int?>(
                label: tr(context, 'Studio', 'Studio'),
                value: _companyId,
                error: err('company_id'),
                items: [(null, '-'), for (final (id, name) in _companies!) (id, name)],
                onChanged: (v) => setState(() => _companyId = v),
              ),
      AdminDropdown<String>(
        label: tr(context, 'Status', 'Hali'),
        value: _status,
        error: err('status'),
        items: [
          ('active', StatusPill.labelFor(context, 'active')),
          ('suspended', StatusPill.labelFor(context, 'suspended')),
        ],
        onChanged: (v) => setState(() => _status = v ?? _status),
      ),
      AdminField(
        controller: _adjust,
        label: tr(context, 'Adjust coins (+/-)', 'Rekebisha sarafu (+/-)'),
        helper: tr(context, '${fmtInt(coins)} → ${fmtInt(next)} coins', 'Sarafu ${fmtInt(coins)} → ${fmtInt(next)}'),
        error: err('coins_adjust') ?? err('coins'),
        keyboard: const TextInputType.numberWithOptions(signed: true),
      ),
      AdminField(
        controller: _password,
        label: tr(context, 'New password (optional)', 'Nenosiri jipya (si lazima)'),
        error: err('password'),
        obscure: true,
      ),
      SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
    ]);
  }
}
