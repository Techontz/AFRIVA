import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config.dart';
import '../../../core/theme.dart';
import '../../../core/video_source.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/net_image.dart';
import '../content/content_kit.dart' show Chip2, goldColor;
import '../portal_kit.dart';
import 'admin_kit.dart';

/// "1 h ago" style age of an ISO time ('-' when unknown).
String _ago(BuildContext context, Object? iso) {
  final d = DateTime.tryParse(str(iso));
  if (d == null) return '-';
  final diff = DateTime.now().difference(d.toLocal());
  if (diff.inMinutes < 1) return tr(context, 'just now', 'sasa hivi');
  if (diff.inHours < 1) return tr(context, '${diff.inMinutes} min ago', 'dakika ${diff.inMinutes} zilizopita');
  if (diff.inDays < 1) return tr(context, '${diff.inHours} h ago', 'saa ${diff.inHours} zilizopita');
  if (diff.inDays < 7) return tr(context, '${diff.inDays} d ago', 'siku ${diff.inDays} zilizopita');
  return fmtDate(iso);
}

/// `/portal/admin/reviews`: studio episodes waiting for approval (and the
/// rejected ones), with an in-app preview to approve or reject each.
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  final _pending = PagedListController();
  final _rejected = PagedListController();
  int? _pendingTotal;
  int? _rejectedTotal;

  Future<void> _open(Json row) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EpisodeReviewPage(episode: row)),
    );
    if (changed == true) {
      _pending.reload();
      _rejected.reload();
    }
  }

  Widget _list(String status, PagedListController c) => PagedList(
        path: '/admin/episodes/review',
        query: {'status': status},
        perPage: 20,
        controller: c,
        emptyIcon: status == 'pending' ? Icons.task_alt_rounded : Icons.inbox_outlined,
        emptyTitle: status == 'pending'
            ? tr(context, 'Nothing waiting for review', 'Hakuna kinachosubiri ukaguzi')
            : tr(context, 'No rejected episodes', 'Hakuna episode zilizokataliwa'),
        onMeta: (m) {
          final t = (asNum(m['total']) ?? 0).toInt();
          if (!mounted) return;
          setState(() => status == 'pending' ? _pendingTotal = t : _rejectedTotal = t);
        },
        header: status == 'pending' ? const _PendingSeriesCard() : null,
        itemBuilder: (context, row) => _ReviewTile(row: row, onTap: () => _open(row)),
      );

  String _tab(String label, int? n) => n == null || n == 0 ? label : '$label ($n)';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr(context, 'Reviews', 'Ukaguzi')),
          bottom: TabBar(
            tabAlignment: TabAlignment.fill,
            indicatorColor: AppColors.primary,
            labelColor: AppColors.text,
            tabs: [
              Tab(text: _tab(tr(context, 'Pending', 'Zinasubiri'), _pendingTotal)),
              Tab(text: _tab(tr(context, 'Rejected', 'Zilizokataliwa'), _rejectedTotal)),
            ],
          ),
        ),
        body: TabBarView(children: [_list('pending', _pending), _list('rejected', _rejected)]),
      ),
    );
  }
}

/// Series submitted for review live on the dramas screen.
class _PendingSeriesCard extends StatelessWidget {
  const _PendingSeriesCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: AdminCard(
        onTap: () => context.push('/portal/dramas?status=pending'),
        child: Row(children: [
          Icon(Icons.movie_filter_outlined, color: goldColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(context, 'Series waiting for review', 'Tamthilia zinazosubiri ukaguzi'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                tr(context, 'Approving a series also approves its pending episodes.',
                    'Kuidhinisha tamthilia kunaidhinisha pia episode zake zinazosubiri.'),
                style: TextStyle(fontSize: 12, color: AppColors.textDim),
              ),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
        ]),
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.row, required this.onTap});
  final Json row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final drama = asMap(row['drama']);
    final landscape = str(row['orientation']) == 'landscape';
    final thumb = str(row['thumbnail_preview_url']).isNotEmpty
        ? str(row['thumbnail_preview_url'])
        : str(drama['poster_url']);
    final title = str(row['title']);
    final rejected = str(row['review_status']) == 'rejected';
    final company = str(drama['company']);
    return AdminCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: landscape ? 88 : 54,
            height: landscape ? 50 : 76,
            child: thumb.isEmpty
                ? Container(color: AppColors.surface2, child: const Icon(Icons.movie_outlined))
                : NetImage(thumb, memCacheWidth: 200),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(drama['title']), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              title.isEmpty ? 'EP ${row['number']}' : 'EP ${row['number']} · $title',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Chip2(landscape ? '16:9' : '9:16'),
              if (company.isNotEmpty) Chip2(company, icon: Icons.business_outlined),
              Text(_ago(context, row['submitted_at'] ?? row['created_at']),
                  style: TextStyle(fontSize: 11, color: AppColors.textDim)),
            ]),
            if (rejected && str(row['review_note']).isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(str(row['review_note']), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            ],
          ]),
        ),
        Icon(Icons.play_circle_outline_rounded, color: AppColors.primary),
      ]),
    );
  }
}

/// Watch a submitted episode, then approve it or reject it with a reason.
/// Pops `true` when the review status changed.
class EpisodeReviewPage extends StatefulWidget {
  const EpisodeReviewPage({super.key, required this.episode});
  final Json episode;

  @override
  State<EpisodeReviewPage> createState() => _EpisodeReviewPageState();
}

class _EpisodeReviewPageState extends State<EpisodeReviewPage> {
  VideoPlayerController? _c;
  Object? _videoError;
  String? _busy;

  Json get _e => widget.episode;
  Json get _drama => asMap(_e['drama']);
  String get _base => '/admin/dramas/${_drama['id'] ?? _e['drama_id']}/episodes/${_e['id']}';

  @override
  void initState() {
    super.initState();
    final url = AppConfig.resolveUrl(str(_e['playback_url']).isNotEmpty ? str(_e['playback_url']) : str(_e['video_url']));
    if (url.isNotEmpty) _start(url);
  }

  Future<void> _start(String url) async {
    final c = networkVideoController(url);
    setState(() => _c = c);
    try {
      await c.initialize();
      if (!mounted) return;
      setState(() {});
      await c.play();
    } catch (e) {
      if (mounted) setState(() => _videoError = e);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    setState(() => _busy = 'approve');
    try {
      await PortalApi.of(context).post('$_base/approve');
      if (!mounted) return;
      portalToast(context, tr(context, 'Episode approved: it is live.', 'Episode imeidhinishwa: iko hewani.'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = null);
        portalError(context, e);
      }
    }
  }

  Future<void> _reject() async {
    _c?.pause();
    final reason = await showDialog<String>(context: context, builder: (_) => const _RejectDialog());
    if (reason == null || !mounted) return;
    setState(() => _busy = 'reject');
    try {
      await PortalApi.of(context).post('$_base/reject', body: {'reason': reason});
      if (!mounted) return;
      portalToast(context, tr(context, 'Episode rejected; the studio sees your note.', 'Episode imekataliwa; studio itaona maelezo yako.'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = null);
        portalError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    final title = str(_e['title']);
    final rejected = str(_e['review_status']) == 'rejected';
    final landscape = str(_e['orientation']) == 'landscape';
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(_drama['title']), style: const TextStyle(fontSize: 16)),
          Text(title.isEmpty ? 'EP ${_e['number']}' : 'EP ${_e['number']} · $title',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: GestureDetector(
            onTap: ready ? () => setState(() => c.value.isPlaying ? c.pause() : c.play()) : null,
            child: Center(
              child: _videoError != null || c == null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        c == null
                            ? tr(context, 'No video uploaded yet.', 'Bado hakuna video iliyopakiwa.')
                            : tr(context, 'The video could not be played (it may still be processing).',
                                'Video imeshindwa kucheza (huenda bado inachakatwa).'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : !ready
                      ? const CircularProgressIndicator(color: Colors.white70)
                      : AspectRatio(
                          aspectRatio: c.value.aspectRatio > 0 ? c.value.aspectRatio : (landscape ? 16 / 9 : 9 / 16),
                          child: Stack(fit: StackFit.expand, children: [
                            VideoPlayer(c),
                            ValueListenableBuilder(
                              valueListenable: c,
                              builder: (_, v, _) => v.isPlaying
                                  ? const SizedBox.shrink()
                                  : const Center(child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 64)),
                            ),
                          ]),
                        ),
            ),
          ),
        ),
        if (ready) VideoProgressIndicator(c, allowScrubbing: true, colors: VideoProgressColors(playedColor: AppColors.primary)),
        Container(
          color: AppColors.bg,
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(
              [
                if (str(_drama['company']).isNotEmpty) str(_drama['company']),
                landscape ? '16:9' : '9:16',
                '${tr(context, 'Submitted', 'Imetumwa')} ${_ago(context, _e['submitted_at'] ?? _e['created_at'])}',
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: AppColors.textDim),
            ),
            if (rejected && str(_e['review_note']).isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('${tr(context, 'Rejected', 'Imekataliwa')}: ${str(_e['review_note'])}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
            ],
            const SizedBox(height: 12),
            Row(children: [
              if (!rejected) ...[
                Expanded(
                  child: PillButton(
                    label: tr(context, 'Reject', 'Kataa'),
                    secondary: true,
                    loading: _busy == 'reject',
                    onPressed: _busy == null ? _reject : null,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: PillButton(
                  label: tr(context, 'Approve', 'Idhinisha'),
                  icon: Icons.check_rounded,
                  loading: _busy == 'approve',
                  onPressed: _busy == null ? _approve : null,
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _c = TextEditingController();
  bool _tried = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final empty = _c.text.trim().isEmpty;
    return AlertDialog(
      title: Text(tr(context, 'Reject episode', 'Kataa episode')),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLines: 4,
        minLines: 2,
        maxLength: 1000,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: tr(context, 'Reason (the studio sees it)', 'Sababu (studio itaiona)'),
          errorText: _tried && empty ? tr(context, 'A reason is required', 'Sababu inahitajika') : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr(context, 'Cancel', 'Ghairi'))),
        TextButton(
          onPressed: () {
            if (empty) return setState(() => _tried = true);
            Navigator.of(context).pop(_c.text.trim());
          },
          child: Text(tr(context, 'Reject', 'Kataa'), style: const TextStyle(color: AppColors.danger)),
        ),
      ],
    );
  }
}
