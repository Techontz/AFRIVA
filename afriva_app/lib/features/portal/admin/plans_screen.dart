import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

const _planTypes = ['weekly', 'monthly', 'yearly', 'episodes', 'coins'];

String planTypeLabel(BuildContext context, String t) => switch (t) {
      'weekly' => tr(context, 'VIP weekly', 'VIP wiki'),
      'monthly' => tr(context, 'VIP monthly', 'VIP mwezi'),
      'yearly' => tr(context, 'VIP yearly', 'VIP mwaka'),
      'episodes' => tr(context, 'Episode pack', 'Kifurushi cha episode'),
      'coins' => tr(context, 'Coin pack', 'Kifurushi cha sarafu'),
      _ => t,
    };

/// Admin > Plans: VIP subscriptions, episode packs and coin packs.
class AdminPlansScreen extends StatefulWidget {
  const AdminPlansScreen({super.key});

  @override
  State<AdminPlansScreen> createState() => _AdminPlansScreenState();
}

class _AdminPlansScreenState extends State<AdminPlansScreen> {
  Key _key = UniqueKey();

  Future<List<Json>> _load() async => asList(await PortalApi.of(context).data('/admin/plans'));

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _open([Json? plan]) async {
    final saved = await showAdminSheet<Json>(
      context,
      title: plan == null ? tr(context, 'New plan', 'Kifurushi kipya') : tr(context, 'Edit plan', 'Hariri kifurushi'),
      builder: (_) => _PlanForm(plan: plan),
    );
    if (saved != null) _reload();
  }

  Future<void> _toggle(Json p, bool v) async {
    try {
      await PortalApi.of(context).put('/admin/plans/${p['id']}', body: {'is_active': v});
      _reload();
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  Future<void> _delete(Json p) async {
    final ok = await portalConfirm(
      context,
      tr(context, 'Delete "${p['name']}"?', 'Futa "${p['name']}"?'),
      message: tr(context, 'Consider switching it off instead if people have bought it.',
          'Fikiria kukizima badala yake kama watu wamekinunua.'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await PortalApi.of(context).delete('/admin/plans/${p['id']}');
      if (!mounted) return;
      portalToast(context, tr(context, 'Plan deleted', 'Kifurushi kimefutwa'));
      _reload();
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Plans', 'Vifurushi'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _open(),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, 'New plan', 'Kifurushi kipya')),
      ),
      body: PortalLoader<List<Json>>(
        key: _key,
        load: _load,
        builder: (context, rows, _) {
          if (rows.isEmpty) {
            return ScrollableFill(
              child: StateMessage(icon: Icons.workspace_premium_outlined, title: tr(context, 'No plans yet', 'Hakuna vifurushi bado')),
            );
          }
          final groups = <(String, List<Json>)>[
            ('vip', rows.where((p) => ['weekly', 'monthly', 'yearly'].contains(p['type'])).toList()),
            ('episodes', rows.where((p) => p['type'] == 'episodes').toList()),
            ('coins', rows.where((p) => p['type'] == 'coins').toList()),
          ];
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              for (final (g, plans) in groups)
                if (plans.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 0, 8),
                    child: Text(
                      switch (g) {
                        'vip' => tr(context, 'VIP subscriptions', 'Usajili wa VIP'),
                        'episodes' => tr(context, 'Episode packs', 'Vifurushi vya episode'),
                        _ => tr(context, 'Coin packs', 'Vifurushi vya sarafu'),
                      },
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  for (final p in plans)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _PlanTile(plan: p, onTap: () => _open(p), onToggle: (v) => _toggle(p, v), onDelete: () => _delete(p)),
                    ),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.plan, required this.onTap, required this.onToggle, required this.onDelete});
  final Json plan;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = plan;
    final type = str(p['type']);
    final detail = switch (type) {
      'episodes' => tr(context, '${p['episode_quota'] ?? '-'} episodes', 'Episode ${p['episode_quota'] ?? '-'}'),
      'coins' => tr(context, '${p['coins'] ?? '-'} coins${(asNum(p['bonus_coins']) ?? 0) > 0 ? ' + ${p['bonus_coins']} bonus' : ''}',
          'Sarafu ${p['coins'] ?? '-'}${(asNum(p['bonus_coins']) ?? 0) > 0 ? ' + ${p['bonus_coins']} za ziada' : ''}'),
      _ => tr(context, '${p['duration_days'] ?? '-'} days', 'Siku ${p['duration_days'] ?? '-'}'),
    };
    return AdminCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(str(p['name']),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (p['is_popular'] == true) ...[
                const SizedBox(width: 6),
                StatusPill('popular', label: tr(context, 'Popular', 'Maarufu')),
              ],
            ]),
            const SizedBox(height: 2),
            Text(money(asNum(p['price']), str(p['currency']).isEmpty ? 'TZS' : str(p['currency'])),
                style: text.bodyMedium!.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
            Text('${planTypeLabel(context, type)} · $detail · #${p['sort_order'] ?? 0}',
                style: text.bodySmall!.copyWith(color: AppColors.textDim)),
            if (str(p['play_product_id']).isNotEmpty)
              Text('Play: ${p['play_product_id']}', style: text.labelSmall!.copyWith(color: AppColors.textDim, fontFamily: 'monospace')),
          ]),
        ),
        Switch.adaptive(value: p['is_active'] == true, activeTrackColor: AppColors.primary, onChanged: onToggle),
        IconButton(icon: Icon(Icons.delete_outline_rounded, color: AppColors.textMuted), onPressed: onDelete),
      ]),
    );
  }
}

class _PlanForm extends StatefulWidget {
  const _PlanForm({this.plan});
  final Json? plan;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> with AdminFormState {
  late final Json p = widget.plan ?? {};
  late final _name = TextEditingController(text: str(p['name']));
  late String _type = str(p['type']).isEmpty ? 'monthly' : str(p['type']);
  late final _price = TextEditingController(text: str(p['price']));
  late final _currency = TextEditingController(text: str(p['currency']).isEmpty ? 'TZS' : str(p['currency']));
  late final _duration = TextEditingController(text: str(p['duration_days']));
  late final _quota = TextEditingController(text: str(p['episode_quota']));
  late final _coins = TextEditingController(text: str(p['coins']));
  late final _bonus = TextEditingController(text: str(p['bonus_coins']));
  late final _description = TextEditingController(text: str(p['description']));
  late final _features = TextEditingController(text: (p['features'] is List ? (p['features'] as List).join('\n') : ''));
  late final _sort = TextEditingController(text: str(p['sort_order'] ?? 0));
  late bool _popular = p['is_popular'] == true;
  late bool _active = widget.plan == null || p['is_active'] == true;

  bool get _vip => ['weekly', 'monthly', 'yearly'].contains(_type);

  Future<void> _save() async {
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'type': _type,
      'price': intOrNull(_price),
      'currency': textOrNull(_currency)?.toUpperCase(),
      'duration_days': intOrNull(_duration),
      'episode_quota': _type == 'episodes' ? intOrNull(_quota) : null,
      'coins': _type == 'coins' ? intOrNull(_coins) : null,
      'bonus_coins': _type == 'coins' ? intOrNull(_bonus) : null,
      'description': textOrNull(_description),
      'features': _features.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      'is_popular': _popular,
      'is_active': _active,
      'sort_order': intOrNull(_sort) ?? 0,
    };
    final api = PortalApi.of(context);
    Json? saved;
    final ok = await submit(() async {
      saved = asMap(widget.plan == null
          ? await api.post('/admin/plans', body: body)
          : await api.put('/admin/plans/${p['id']}', body: body));
    });
    if (ok && mounted) {
      portalToast(context, tr(context, 'Plan saved', 'Kifurushi kimehifadhiwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    const num = TextInputType.number;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdminField(controller: _name, label: tr(context, 'Name', 'Jina'), error: err('name')),
      AdminDropdown<String>(
        label: tr(context, 'Type', 'Aina'),
        value: _type,
        error: err('type'),
        items: [for (final t in _planTypes) (t, planTypeLabel(context, t))],
        onChanged: (v) => setState(() => _type = v ?? _type),
      ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 2, child: AdminField(controller: _price, label: tr(context, 'Price', 'Bei'), error: err('price'), keyboard: num)),
        const SizedBox(width: 10),
        Expanded(child: AdminField(controller: _currency, label: tr(context, 'Currency', 'Sarafu'), error: err('currency'))),
      ]),
      AdminField(
        controller: _duration,
        label: tr(context, 'Duration (days)', 'Muda (siku)'),
        helper: _vip ? null : tr(context, 'Optional: how long the pack stays valid', 'Si lazima: muda kifurushi kinadumu'),
        error: err('duration_days'),
        keyboard: num,
      ),
      if (_type == 'episodes')
        AdminField(controller: _quota, label: tr(context, 'Episodes in pack', 'Episode kwenye kifurushi'), error: err('episode_quota'), keyboard: num),
      if (_type == 'coins')
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AdminField(controller: _coins, label: tr(context, 'Coins', 'Sarafu'), error: err('coins'), keyboard: num)),
          const SizedBox(width: 10),
          Expanded(child: AdminField(controller: _bonus, label: tr(context, 'Bonus coins', 'Sarafu za ziada'), error: err('bonus_coins'), keyboard: num)),
        ]),
      AdminField(controller: _description, label: tr(context, 'Description', 'Maelezo'), error: err('description'), maxLines: 3),
      AdminField(
        controller: _features,
        label: tr(context, 'Features (one per line)', 'Sifa (moja kwa kila mstari)'),
        error: err('features') ?? err('features.0'),
        maxLines: 5,
      ),
      AdminField(
        controller: _sort,
        label: tr(context, 'Sort order', 'Mpangilio'),
        error: err('sort_order'),
        keyboard: const TextInputType.numberWithOptions(signed: true),
      ),
      AdminSwitch(
        label: tr(context, 'Popular badge', 'Alama ya maarufu'),
        value: _popular,
        onChanged: (v) => setState(() => _popular = v),
      ),
      AdminSwitch(
        label: tr(context, 'Active (shown to viewers)', 'Hai (inaonekana kwa watazamaji)'),
        value: _active,
        onChanged: (v) => setState(() => _active = v),
      ),
      if (str(p['play_product_id']).isNotEmpty)
        InfoRow(tr(context, 'Play product id', 'Kitambulisho cha Play'), str(p['play_product_id']), mono: true, copy: true),
      SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
    ]);
  }
}
