import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

/// `/portal/dramas[?status=pending]`: searchable, filterable drama list.
class PortalDramasScreen extends StatefulWidget {
  const PortalDramasScreen({super.key, this.initialStatus = ''});
  final String initialStatus;

  @override
  State<PortalDramasScreen> createState() => _PortalDramasScreenState();
}

class _PortalDramasScreenState extends State<PortalDramasScreen> {
  static const _statuses = ['', 'published', 'pending', 'draft', 'rejected'];
  late String _status = _statuses.contains(widget.initialStatus)
      ? widget.initialStatus
      : '';
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  final List<Map<String, dynamic>> _rows = [];
  int _page = 1;
  int _lastPage = 1;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _more();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _prefix => portalScopeOf(context)?.prefix ?? '/studio';

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final (rows, meta) = await PortalApi.of(context).page(
        '$_prefix/dramas',
        query: {
          'q': _search.text.trim(),
          'status': _status,
          'page': 1,
          'per_page': 25,
        },
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        _page = 1;
        _lastPage = asInt(meta['last_page'] ?? 1);
        _total = asInt(meta['total'] ?? rows.length);
      });
    } catch (e, st) {
      debugPrint('[portal] dramas: $e\n$st');
      if (mounted && gen == _gen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    if (_loadingMore || _loading || _page >= _lastPage) return;
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final (rows, meta) = await PortalApi.of(context).page(
        '$_prefix/dramas',
        query: {
          'q': _search.text.trim(),
          'status': _status,
          'page': _page + 1,
          'per_page': 25,
        },
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows.addAll(rows);
        _page++;
        _lastPage = asInt(meta['last_page'] ?? _lastPage);
      });
    } catch (e) {
      if (mounted) portalError(context, e);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setStatus(String s) {
    if (s == _status) return;
    setState(() {
      _status = s;
      _rows.clear();
    });
    _load();
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _load();
  }

  String _label(String s) =>
      s.isEmpty ? tr(context, 'All', 'Zote') : dramaStatusLabel(context, s);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _status == 'pending'
              ? tr(context, 'Pending reviews', 'Zinazosubiri ukaguzi')
              : tr(context, 'Dramas', 'Tamthilia'),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _open('/portal/dramas/new'),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, 'New drama', 'Tamthilia mpya')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration:
                  portalInput(
                    hint: tr(context, 'Search by title', 'Tafuta kwa jina'),
                  ).copyWith(
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: AppColors.textDim,
                    ),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _search.clear();
                              _load();
                            },
                          ),
                  ),
              onChanged: (_) {
                setState(() {});
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _load);
              },
              onSubmitted: (_) => _load(),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final s in _statuses)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_label(s)),
                      selected: _status == s,
                      onSelected: (_) => _setStatus(s),
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: _status == s
                            ? Colors.white
                            : AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: AppColors.surface,
                      side: BorderSide.none,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading && _rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _rows.isEmpty) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _rows.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                StateMessage(
                  icon: Icons.movie_outlined,
                  title: tr(context, 'No dramas here', 'Hakuna tamthilia hapa'),
                  message: tr(
                    context,
                    'Create a drama to start adding episodes.',
                    'Unda tamthilia ili uanze kuongeza episode.',
                  ),
                ),
              ],
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              itemCount: _rows.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                if (i == _rows.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: _loadingMore
                          ? const CircularProgressIndicator()
                          : Text(
                              tr(
                                context,
                                '$_total dramas',
                                'Tamthilia $_total',
                              ),
                              style: TextStyle(
                                color: AppColors.textDim,
                                fontSize: 12,
                              ),
                            ),
                    ),
                  );
                }
                return _DramaTile(
                  d: _rows[i],
                  onTap: () => _open('/portal/dramas/${_rows[i]['id']}'),
                );
              },
            ),
    );
  }
}

class _DramaTile extends StatelessWidget {
  const _DramaTile({required this.d, required this.onTap});
  final Map<String, dynamic> d;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final company = asStr(asMap(d['company'])['name']);
    final admin = portalScopeOf(context) == PortalScope.admin;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: NetImage(
                  asStr(d['poster_url']),
                  width: 58,
                  height: 82,
                  memCacheWidth: 160,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asStr(d['title']),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    if (admin && company.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          company,
                          style: TextStyle(
                            color: AppColors.textDim,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DramaStatusChip(asStr(d['status'])),
                        Text(
                          '${count(d['total_episodes'])} ${tr(context, 'episodes', 'episode')} · ${compact(d['views'])} ${tr(context, 'views', 'mitazamo')}',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Episodes & videos', 'Episode na video'),
                icon: const Icon(Icons.video_library_outlined, color: AppColors.primary),
                onPressed: () => context.push('/portal/dramas/${d['id']}/episodes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
