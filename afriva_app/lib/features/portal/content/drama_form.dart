import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../portal_kit.dart';
import 'content_kit.dart';
import 'image_pick.dart';
import 'markdown_field.dart';

const _languages = [
  'Swahili',
  'English',
  'Yoruba',
  'Hausa',
  'Igbo',
  'Amharic',
  'French',
  'Zulu',
];

/// Create / edit form for a drama (same fields as the website's DramaForm).
/// Studio: "Draft" or "Submit for review" (the API turns it into `pending`).
/// Admin: any status, plus the owning company, featured flag and review note.
class DramaForm extends StatefulWidget {
  const DramaForm({super.key, this.drama, required this.onSaved});

  /// The drama being edited (ManagedDramaResource) or null to create.
  final Map<String, dynamic>? drama;

  /// Called with the saved drama; [created] is true for a new one.
  final void Function(Map<String, dynamic> drama, bool created) onSaved;

  @override
  State<DramaForm> createState() => DramaFormState();
}

class DramaFormState extends State<DramaForm> {
  Map<String, dynamic>? get _d => widget.drama;
  bool get _admin => portalScopeOf(context) == PortalScope.admin;

  late final _title = TextEditingController(text: asStr(_d?['title']));
  late final _synopsis = TextEditingController(text: asStr(_d?['synopsis']));
  late final _description = TextEditingController(
    text: asStr(_d?['description']),
  );
  late final _free = TextEditingController(
    text: '${_d == null ? 5 : asInt(_d!['free_episodes'])}',
  );
  late final _coins = TextEditingController(
    text: '${_d == null ? 30 : asInt(_d!['coins_per_episode'])}',
  );
  late final _note = TextEditingController(text: asStr(_d?['review_note']));
  final _tagInput = TextEditingController();

  late String _posterUrl = asStr(_d?['poster_url']);
  late String _backdropUrl = asStr(_d?['backdrop_url']);
  PickedImage? _poster;
  PickedImage? _backdrop;
  late final Set<int> _categoryIds = asMaps(_d?['categories'])
      .map((c) => asInt(c['id']))
      .toSet();
  late final List<String> _tags = ((_d?['tags'] as List?) ?? const [])
      .map((e) => '$e')
      .toList();
  late String _language = asStr(_d?['language']).isEmpty
      ? 'Swahili'
      : asStr(_d?['language']);
  late String _releaseDate = asStr(_d?['release_date']);
  late String _badge = asStr(_d?['badge']);
  late bool _featured = _d?['is_featured'] == true;
  late int? _companyId = _d == null
      ? null
      : asInt(asMap(_d!['company'])['id'] ?? _d!['company_id']);
  late String _currentStatus = asStr(_d?['status']).isEmpty
      ? 'draft'
      : asStr(_d?['status']);

  /// Studio intent: 'draft' | 'published' (submit) | null (keep: rejected until resubmitted).
  late String? _intent = _intentFor(_currentStatus);

  /// Admin status pick.
  late String _adminStatus = _currentStatus;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _companies = [];
  bool _saving = false;
  Object? _error;

  static String? _intentFor(String s) => switch (s) {
    'pending' || 'published' => 'published',
    'rejected' => null,
    _ => 'draft',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLookups());
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _synopsis,
      _description,
      _free,
      _coins,
      _note,
      _tagInput,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLookups() async {
    final api = PortalApi.of(context);
    final admin = _admin;
    try {
      final cats = asMaps(await api.data('/categories'));
      if (mounted) setState(() => _categories = cats);
    } catch (_) {}
    if (admin) {
      try {
        final (rows, _) = await api.page(
          '/admin/companies',
          query: {'per_page': 100},
        );
        if (mounted) setState(() => _companies = rows);
      } catch (_) {}
    }
  }

  void _commitTags(String raw) {
    final parts = raw
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty);
    setState(() {
      for (final p in parts) {
        if (!_tags.any((t) => t.toLowerCase() == p.toLowerCase())) _tags.add(p);
      }
      _tagInput.clear();
    });
  }

  String? _err(String f) => fieldErr(_error, f);

  /// Saves the form. [override] = 'published' resubmits a rejected drama.
  Future<void> save({String? override}) async {
    if (_saving) return;
    if (_tagInput.text.trim().isNotEmpty) _commitTags(_tagInput.text);
    if (_title.text.trim().isEmpty) {
      setState(() => _error = null);
      portalToast(
        context,
        tr(context, 'Title is required.', 'Jina linahitajika.'),
      );
      return;
    }
    if (_admin && _d == null && _companyId == null) {
      portalToast(
        context,
        tr(
          context,
          'Choose the company that owns this drama.',
          'Chagua kampuni inayomiliki tamthilia hii.',
        ),
      );
      return;
    }
    final scope = portalScopeOf(context)!;
    final api = PortalApi.of(context);
    final creating = _d == null;
    final status = _admin ? _adminStatus : (override ?? _intent);
    final scalar = <String, dynamic>{
      'title': _title.text.trim(),
      'synopsis': _synopsis.text,
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text,
      'language': _language.isEmpty ? null : _language,
      'release_date': _releaseDate.isEmpty ? null : _releaseDate,
      'badge': _badge.isEmpty ? null : _badge,
      'free_episodes': int.tryParse(_free.text.trim()) ?? 0,
      'coins_per_episode': int.tryParse(_coins.text.trim()) ?? 0,
      if (_admin) 'is_featured': _featured,
      if (_admin && _companyId != null) 'company_id': _companyId,
      if (_admin)
        'review_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      // Studio: only send a status change; editing a published drama keeps it live.
      if (_admin) 'status': status,
      if (!_admin &&
          status != null &&
          (creating || status != _intentFor(_currentStatus)))
        'status': status,
    };
    Object body;
    if (_poster != null || _backdrop != null) {
      final fd = FormData();
      scalar.forEach((k, v) {
        fd.fields.add(
          MapEntry(k, v == null ? '' : (v is bool ? (v ? '1' : '0') : '$v')),
        );
      });
      if (_poster != null) {
        fd.files.add(MapEntry('poster', _poster!.toMultipart()));
      } else {
        fd.fields.add(MapEntry('poster_url', _posterUrl));
      }
      if (_backdrop != null) {
        fd.files.add(MapEntry('backdrop', _backdrop!.toMultipart()));
      } else {
        fd.fields.add(MapEntry('backdrop_url', _backdropUrl));
      }
      if (_categoryIds.isEmpty) {
        fd.fields.add(const MapEntry('category_ids', ''));
      } else {
        for (final id in _categoryIds) {
          fd.fields.add(MapEntry('category_ids[]', '$id'));
        }
      }
      if (_tags.isEmpty) {
        fd.fields.add(const MapEntry('tags', ''));
      } else {
        for (final t in _tags) {
          fd.fields.add(MapEntry('tags[]', t));
        }
      }
      // PHP only parses multipart bodies on POST: Laravel's method spoofing.
      if (!creating) fd.fields.add(const MapEntry('_method', 'PUT'));
      body = fd;
    } else {
      body = {
        ...scalar,
        'poster_url': _posterUrl.isEmpty ? null : _posterUrl,
        'backdrop_url': _backdropUrl.isEmpty ? null : _backdropUrl,
        'category_ids': _categoryIds.toList(),
        'tags': _tags,
      };
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final path = creating
          ? '${scope.prefix}/dramas'
          : '${scope.prefix}/dramas/${_d!['id']}';
      final res = asMap(
        creating || body is FormData
            ? await api.post(path, body: body)
            : await api.put(path, body: body),
      );
      if (!mounted) return;
      final next = asStr(res['status']).isEmpty
          ? _currentStatus
          : asStr(res['status']);
      final submitted = next == 'pending' && _currentStatus != 'pending';
      setState(() {
        _currentStatus = next;
        _intent = _intentFor(next);
        _adminStatus = next;
        _poster = null;
        _backdrop = null;
        _posterUrl = asStr(res['poster_url']);
        _backdropUrl = asStr(res['backdrop_url']);
      });
      portalToast(
        context,
        submitted
            ? tr(
                context,
                'Submitted for review. We will let you know.',
                'Imetumwa kwa ukaguzi. Tutakujulisha.',
              )
            : creating
            ? tr(context, 'Drama created.', 'Tamthilia imeundwa.')
            : tr(context, 'Changes saved.', 'Mabadiliko yamehifadhiwa.'),
      );
      widget.onSaved(res, creating);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      portalError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_releaseDate) ?? now,
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      setState(() => _releaseDate = shortDate(picked.toIso8601String()));
    }
  }

  Widget _gap([double h = 14]) => SizedBox(height: h);

  @override
  Widget build(BuildContext context) {
    final admin = _admin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PortalCard(
          title: tr(context, 'Details', 'Maelezo'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (admin) ...[
                FieldLabel(tr(context, 'Company', 'Kampuni')),
                DropdownButtonFormField<int>(
                  initialValue:
                      _companies.any((c) => asInt(c['id']) == _companyId)
                      ? _companyId
                      : null,
                  isExpanded: true,
                  items: [
                    for (final c in _companies)
                      DropdownMenuItem(
                        value: asInt(c['id']),
                        child: Text(
                          asStr(c['name']),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _companyId = v),
                  decoration: portalInput(
                    hint: _companies.isEmpty && _d != null
                        ? asStr(asMap(_d!['company'])['name'])
                        : tr(context, 'Choose a company', 'Chagua kampuni'),
                    error: _err('company_id'),
                  ),
                ),
                _gap(),
              ],
              FieldLabel(tr(context, 'Title', 'Jina')),
              TextField(
                controller: _title,
                maxLength: 190,
                textCapitalization: TextCapitalization.words,
                decoration: portalInput(
                  hint: tr(
                    context,
                    'e.g. Penzi la Mjini',
                    'mf. Penzi la Mjini',
                  ),
                  error: _err('title'),
                  counter: '',
                ),
              ),
              _gap(4),
              FieldLabel(tr(context, 'Short synopsis', 'Muhtasari mfupi')),
              TextField(
                controller: _synopsis,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: portalInput(
                  hint: tr(
                    context,
                    'One or two lines viewers see first.',
                    'Mstari mmoja au miwili watazamaji wanaona kwanza.',
                  ),
                  error: _err('synopsis'),
                ),
              ),
              _gap(),
              FieldLabel(
                tr(context, 'Full description', 'Maelezo kamili'),
                hint: tr(
                  context,
                  'Optional. Supports ## headings, **bold**, *italic* and - lists.',
                  'Si lazima. Inakubali ## vichwa, **nzito**, *mlalo* na - orodha.',
                ),
              ),
              MarkdownField(
                controller: _description,
                error: _err('description'),
              ),
              _gap(),
              FieldLabel(tr(context, 'Categories', 'Makundi')),
              if (_categories.isEmpty)
                Text(
                  tr(context, 'Loading categories...', 'Inapakia makundi...'),
                  style: TextStyle(color: AppColors.textDim, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _categories)
                      FilterChip(
                        label: Text(asStr(c['name'])),
                        selected: _categoryIds.contains(asInt(c['id'])),
                        onSelected: (on) => setState(
                          () => on
                              ? _categoryIds.add(asInt(c['id']))
                              : _categoryIds.remove(asInt(c['id'])),
                        ),
                        selectedColor: AppColors.primary,
                        checkmarkColor: Colors.white,
                        backgroundColor: AppColors.surface2,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        labelStyle: TextStyle(
                          color: _categoryIds.contains(asInt(c['id']))
                              ? Colors.white
                              : AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              if (_err('category_ids') != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _err('category_ids')!,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12,
                    ),
                  ),
                ),
              _gap(),
              FieldLabel(
                tr(context, 'Tags', 'Lebo'),
                hint: tr(
                  context,
                  'Press enter or comma to add.',
                  'Bonyeza enter au koma kuongeza.',
                ),
              ),
              if (_tags.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in _tags)
                      InputChip(
                        label: Text(t),
                        onDeleted: () => setState(() => _tags.remove(t)),
                        backgroundColor: AppColors.surface2,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                      ),
                  ],
                ),
                _gap(8),
              ],
              TextField(
                controller: _tagInput,
                decoration: portalInput(
                  hint: tr(
                    context,
                    'love, family, comedy',
                    'mapenzi, familia, vichekesho',
                  ),
                  error: _err('tags'),
                ),
                onChanged: (v) {
                  if (v.contains(',')) _commitTags(v);
                },
                onSubmitted: _commitTags,
              ),
              _gap(),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FieldLabel(tr(context, 'Language', 'Lugha')),
                        DropdownButtonFormField<String>(
                          initialValue: _language,
                          isExpanded: true,
                          items: [
                            for (final l in {..._languages, _language})
                              DropdownMenuItem(value: l, child: Text(l)),
                          ],
                          onChanged: (v) =>
                              setState(() => _language = v ?? 'Swahili'),
                          decoration: portalInput(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FieldLabel(tr(context, 'Badge', 'Beji')),
                        DropdownButtonFormField<String>(
                          initialValue: _badge,
                          isExpanded: true,
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(tr(context, 'None', 'Hakuna')),
                            ),
                            const DropdownMenuItem(
                              value: 'hot',
                              child: Text('HOT'),
                            ),
                            const DropdownMenuItem(
                              value: 'new',
                              child: Text('NEW'),
                            ),
                            const DropdownMenuItem(
                              value: 'vip',
                              child: Text('VIP'),
                            ),
                          ],
                          onChanged: (v) => setState(() => _badge = v ?? ''),
                          decoration: portalInput(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _gap(),
              FieldLabel(tr(context, 'Release date', 'Tarehe ya kutoka')),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: portalInput(
                    error: _err('release_date'),
                    suffix: _releaseDate.isEmpty
                        ? const Icon(Icons.calendar_today_outlined, size: 18)
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(() => _releaseDate = ''),
                          ),
                  ),
                  child: Text(
                    _releaseDate.isEmpty
                        ? tr(context, 'Not set', 'Haijawekwa')
                        : _releaseDate,
                    style: TextStyle(
                      color: _releaseDate.isEmpty
                          ? AppColors.textDim
                          : AppColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _gap(),
        PortalCard(
          title: tr(context, 'Artwork', 'Picha'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ImagePickBox(
                label: tr(context, 'Cover (9:16 vertical)', 'Jalada (9:16 wima)'),
                url: _posterUrl,
                picked: _poster,
                error: _err('poster') ?? _err('poster_url'),
                onPicked: (p) => setState(() => _poster = p),
                onCleared: () => setState(() {
                  _poster = null;
                  _posterUrl = '';
                }),
              ),
              _gap(),
              ImagePickBox(
                label: tr(
                  context,
                  'Backdrop (16:9, optional)',
                  'Picha ya nyuma (16:9, si lazima)',
                ),
                url: _backdropUrl,
                picked: _backdrop,
                aspectRatio: 16 / 9,
                width: 170,
                error: _err('backdrop') ?? _err('backdrop_url'),
                onPicked: (p) => setState(() => _backdrop = p),
                onCleared: () => setState(() {
                  _backdrop = null;
                  _backdropUrl = '';
                }),
              ),
            ],
          ),
        ),
        _gap(),
        PortalCard(
          title: tr(context, 'Monetisation', 'Mapato'),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(
                      tr(context, 'Free episodes', 'Episode za bure'),
                      hint: tr(
                        context,
                        'First N are free',
                        'N za kwanza ni bure',
                      ),
                    ),
                    TextField(
                      controller: _free,
                      keyboardType: TextInputType.number,
                      decoration: portalInput(error: _err('free_episodes')),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(
                      tr(context, 'Coins per episode', 'Sarafu kwa episode'),
                      hint: tr(context, 'To unlock one', 'Kufungua moja'),
                    ),
                    TextField(
                      controller: _coins,
                      keyboardType: TextInputType.number,
                      decoration: portalInput(error: _err('coins_per_episode')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _gap(),
        PortalCard(
          title: admin
              ? tr(context, 'Status', 'Hali')
              : tr(context, 'Visibility', 'Uonekanaji'),
          trailing: _d == null ? null : DramaStatusChip(_currentStatus),
          child: admin ? _adminStatusPicker() : _studioStatusPicker(),
        ),
        _gap(18),
        if (_d == null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              const Icon(Icons.video_call_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(
                    context,
                    'Videos are added per episode: after saving, you go straight to Episodes to add each episode and upload its video.',
                    'Video zinaongezwa kwa kila episode: ukihifadhi, utaenda moja kwa moja kwenye Episode kuongeza kila episode na kupakia video yake.',
                  ),
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ),
            ]),
          ),
          _gap(12),
        ],
        PillButton(
          label: _d == null
              ? tr(context, 'Create & add episodes (videos)', 'Unda na ongeza episode (video)')
              : tr(context, 'Save changes', 'Hifadhi mabadiliko'),
          loading: _saving,
          expand: true,
          onPressed: () => save(),
        ),
      ],
    );
  }

  Widget _studioStatusPicker() {
    final hint = _intent == 'draft'
        ? tr(
            context,
            'Only you can see a draft.',
            'Ni wewe tu unayeona rasimu.',
          )
        : _intent == null
        ? tr(
            context,
            'Fix what the reviewer asked for, then resubmit.',
            'Rekebisha alichoomba mkaguzi, kisha tuma tena.',
          )
        : _currentStatus == 'published'
        ? tr(
            context,
            'Live on Afriva. Your edits stay live.',
            'Ipo hewani Afriva. Mabadiliko yako yanabaki hewani.',
          )
        : _currentStatus == 'pending'
        ? tr(
            context,
            'Waiting for Afriva to review it.',
            'Inasubiri Afriva kuikagua.',
          )
        : tr(
            context,
            'Afriva reviews it before it goes live.',
            'Afriva huikagua kabla haijawekwa hewani.',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented<String?>(
          value: _intent,
          options: [
            ('draft', tr(context, 'Draft', 'Rasimu')),
            (
              'published',
              _currentStatus == 'published'
                  ? tr(context, 'Published', 'Imechapishwa')
                  : tr(context, 'Submit for review', 'Tuma kwa ukaguzi'),
            ),
          ],
          onChanged: (v) => setState(() => _intent = v),
        ),
        const SizedBox(height: 8),
        Text(hint, style: TextStyle(fontSize: 12, color: AppColors.textDim)),
      ],
    );
  }

  Widget _adminStatusPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _adminStatus,
          isExpanded: true,
          items: [
            for (final s in const ['draft', 'pending', 'published', 'rejected'])
              DropdownMenuItem(
                value: s,
                child: Text(dramaStatusLabel(context, s)),
              ),
          ],
          onChanged: (v) => setState(() => _adminStatus = v ?? _adminStatus),
          decoration: portalInput(error: _err('status')),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _featured,
          activeThumbColor: AppColors.primary,
          title: Text(tr(context, 'Featured on home', 'Onyesha mwanzoni')),
          onChanged: (v) => setState(() => _featured = v),
        ),
        FieldLabel(
          tr(
            context,
            'Review note (shown to the studio)',
            'Maoni ya ukaguzi (studio wanaona)',
          ),
        ),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          decoration: portalInput(error: _err('review_note')),
        ),
      ],
    );
  }
}
