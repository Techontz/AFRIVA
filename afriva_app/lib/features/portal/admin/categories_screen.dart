import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

/// Admin > Categories: create, rename, reorder (sort order), delete.
class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  Key _key = UniqueKey();

  Future<List<Json>> _load() async => asList(await PortalApi.of(context).data('/admin/categories'));

  Future<void> _open([Json? category]) async {
    final saved = await showAdminSheet<Json>(
      context,
      title: category == null ? tr(context, 'New category', 'Kundi jipya') : tr(context, 'Edit category', 'Hariri kundi'),
      builder: (_) => _CategoryForm(category: category),
    );
    if (saved != null) setState(() => _key = UniqueKey());
  }

  Future<void> _delete(Json c) async {
    final ok = await portalConfirm(
      context,
      tr(context, 'Delete "${c['name']}"?', 'Futa "${c['name']}"?'),
      message: tr(context, 'Dramas keep existing but lose this category.', 'Tamthilia zitabaki lakini zitaondolewa kundi hili.'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await PortalApi.of(context).delete('/admin/categories/${c['id']}');
      if (!mounted) return;
      portalToast(context, tr(context, 'Category deleted', 'Kundi limefutwa'));
      setState(() => _key = UniqueKey());
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Categories', 'Makundi'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _open(),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, 'New category', 'Kundi jipya')),
      ),
      body: PortalLoader<List<Json>>(
        key: _key,
        load: _load,
        builder: (context, rows, reload) {
          if (rows.isEmpty) {
            return ScrollableFill(
              child: StateMessage(icon: Icons.category_outlined, title: tr(context, 'No categories yet', 'Hakuna makundi bado')),
            );
          }
          final text = Theme.of(context).textTheme;
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final c = rows[i];
              return AdminCard(
                onTap: () => _open(c),
                padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                child: Row(children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
                    child: Text('${c['sort_order'] ?? 0}', style: text.labelMedium!.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(str(c['name']), style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                      Text(
                        '${str(c['slug'])} · ${fmtInt(asNum(c['dramas_count']))} ${tr(context, 'dramas', 'tamthilia')}',
                        style: text.bodySmall!.copyWith(color: AppColors.textDim),
                      ),
                    ]),
                  ),
                  IconButton(
                    tooltip: tr(context, 'Delete', 'Futa'),
                    icon: Icon(Icons.delete_outline_rounded, color: AppColors.textMuted),
                    onPressed: () => _delete(c),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({this.category});
  final Json? category;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> with AdminFormState {
  late final Json c = widget.category ?? {};
  late final _name = TextEditingController(text: str(c['name']));
  late final _slug = TextEditingController(text: str(c['slug']));
  late final _sort = TextEditingController(text: str(c['sort_order'] ?? 0));

  Future<void> _save() async {
    final body = {
      'name': _name.text.trim(),
      if (_slug.text.trim().isNotEmpty) 'slug': _slug.text.trim(),
      'sort_order': intOrNull(_sort) ?? 0,
    };
    final api = PortalApi.of(context);
    Json? saved;
    final ok = await submit(() async {
      saved = asMap(widget.category == null
          ? await api.post('/admin/categories', body: body)
          : await api.put('/admin/categories/${c['id']}', body: body));
    });
    if (ok && mounted) {
      portalToast(context, tr(context, 'Category saved', 'Kundi limehifadhiwa'));
      context.pop(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AdminField(controller: _name, label: tr(context, 'Name', 'Jina'), error: err('name')),
      AdminField(
        controller: _slug,
        label: tr(context, 'Slug (optional)', 'Slug (si lazima)'),
        helper: tr(context, 'Made from the name when empty', 'Hutengenezwa kutoka kwa jina likiwa tupu'),
        error: err('slug'),
        mono: true,
      ),
      AdminField(
        controller: _sort,
        label: tr(context, 'Sort order', 'Mpangilio'),
        error: err('sort_order'),
        keyboard: const TextInputType.numberWithOptions(signed: true),
      ),
      SheetSaveButton(label: tr(context, 'Save', 'Hifadhi'), busy: busy, onPressed: _save),
    ]);
  }
}
