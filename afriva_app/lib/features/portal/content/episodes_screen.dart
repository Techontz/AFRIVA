import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'content_kit.dart';
import 'episode_editor.dart';

/// Video status of an episode; older rows without `video_status` fall back to the URL.
String episodeVideoStatus(Map<String, dynamic> e) {
  final s = asStr(e['video_status']);
  if (s.isNotEmpty && s != 'none') return s;
  return asStr(e['video_url']).isNotEmpty ? 'ready' : 'none';
}

class VideoStatusChip extends StatelessWidget {
  const VideoStatusChip(this.episode, {super.key});
  final Map<String, dynamic> episode;

  @override
  Widget build(BuildContext context) {
    final s = episodeVideoStatus(episode);
    final (label, color, icon) = switch (s) {
      'uploading' => (
        tr(context, 'Uploading', 'Inapakiwa'),
        infoColor,
        Icons.cloud_upload_outlined,
      ),
      'processing' => (
        tr(context, 'Processing', 'Inachakatwa'),
        infoColor,
        Icons.hourglass_top_rounded,
      ),
      'ready' => (
        tr(context, 'Ready', 'Tayari'),
        successColor,
        Icons.check_rounded,
      ),
      'failed' => (
        tr(context, 'Failed', 'Imeshindwa'),
        AppColors.danger,
        Icons.error_outline_rounded,
      ),
      _ => (
        tr(context, 'No video', 'Hakuna video'),
        AppColors.textMuted,
        Icons.videocam_off_outlined,
      ),
    };
    return Chip2(label, color: color, icon: icon);
  }
}

/// Review state of a studio episode: Live / Waiting for approval / Rejected.
class ReviewStatusChip extends StatelessWidget {
  const ReviewStatusChip(this.episode, {super.key});
  final Map<String, dynamic> episode;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (asStr(episode['review_status'])) {
      'pending' => (
        tr(context, 'Waiting for approval', 'Inasubiri idhini'),
        goldColor,
        Icons.hourglass_top_rounded,
      ),
      'rejected' => (
        tr(context, 'Rejected', 'Imekataliwa'),
        AppColors.danger,
        Icons.block_rounded,
      ),
      _ => (tr(context, 'Live', 'Hewani'), successColor, Icons.public_rounded),
    };
    return Chip2(label, color: color, icon: icon);
  }
}

/// `/portal/dramas/:id/episodes`: episode list with add / edit / delete and
/// direct-to-Bunny video uploads.
class EpisodesScreen extends StatefulWidget {
  const EpisodesScreen({super.key, required this.dramaId});
  final int dramaId;

  @override
  State<EpisodesScreen> createState() => _EpisodesScreenState();
}

class _EpisodesScreenState extends State<EpisodesScreen> {
  Map<String, dynamic>? _drama;
  List<Map<String, dynamic>> _episodes = [];
  bool _loading = true;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  String get _base =>
      '${portalScopeOf(context)?.prefix ?? '/studio'}/dramas/${widget.dramaId}';

  Future<void> _load() async {
    setState(() {
      _loading = _drama == null;
      _error = null;
    });
    try {
      final d = asMap(await PortalApi.of(context).data(_base));
      if (!mounted) return;
      final eps = asMaps(d['episodes'])
        ..sort((a, b) => asInt(a['number']).compareTo(asInt(b['number'])));
      setState(() {
        _drama = d;
        _episodes = eps;
      });
      _schedulePoll();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Keeps refreshing while Bunny is still encoding a video.
  void _schedulePoll() {
    _poll?.cancel();
    final pending = _episodes.any(
      (e) =>
          const ['uploading', 'processing'].contains(asStr(e['video_status'])),
    );
    if (pending) {
      _poll = Timer(
        const Duration(seconds: 10),
        () => mounted ? _load() : null,
      );
    }
  }

  int get _nextNumber => _episodes.isEmpty
      ? 1
      : _episodes
                .map((e) => asInt(e['number']))
                .reduce((a, b) => a > b ? a : b) +
            1;

  Future<void> _edit([Map<String, dynamic>? ep]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EpisodeEditorPage(
          base: '$_base/episodes',
          episode: ep,
          defaultNumber: _nextNumber,
          freeEpisodes: asInt(_drama?['free_episodes']),
        ),
      ),
    );
    if (changed == true && mounted) _load();
  }

  Future<void> _delete(Map<String, dynamic> ep) async {
    final ok = await portalConfirm(
      context,
      tr(
        context,
        'Delete episode ${ep['number']}?',
        'Futa episode ${ep['number']}?',
      ),
      message: tr(
        context,
        'Its video is removed too.',
        'Video yake itafutwa pia.',
      ),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await PortalApi.of(context).delete('$_base/episodes/${ep['id']}');
      if (!mounted) return;
      portalToast(
        context,
        tr(context, 'Episode deleted.', 'Episode imefutwa.'),
      );
      _load();
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = asStr(_drama?['title']);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(context, 'Episodes', 'Episode')),
            if (title.isNotEmpty)
              Text(
                title,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
          ],
        ),
      ),
      floatingActionButton: _drama == null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded),
              label: Text(tr(context, 'Add episode', 'Ongeza episode')),
            ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _drama == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _drama == null) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    final free = asInt(_drama?['free_episodes']);
    return RefreshIndicator(
      onRefresh: _load,
      child: _episodes.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                StateMessage(
                  icon: Icons.video_library_outlined,
                  title: tr(context, 'No episodes yet', 'Bado hakuna episode'),
                  message: tr(
                    context,
                    'Add episode 1 and upload its video.',
                    'Ongeza episode 1 na upakie video yake.',
                  ),
                  actionLabel: tr(context, 'Add episode', 'Ongeza episode'),
                  onAction: () => _edit(),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              itemCount: _episodes.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Text(
                    tr(
                      context,
                      '${_episodes.length} episodes · first $free free',
                      'Episode ${_episodes.length} · $free za kwanza bure',
                    ),
                    style: TextStyle(color: AppColors.textDim, fontSize: 12),
                  );
                }
                final e = _episodes[i - 1];
                return _EpisodeTile(
                  e: e,
                  onTap: () => _edit(e),
                  onDelete: () => _delete(e),
                );
              },
            ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.e,
    required this.onTap,
    required this.onDelete,
  });
  final Map<String, dynamic> e;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final landscape = asStr(e['orientation']) == 'landscape';
    final thumb = asStr(e['thumbnail_preview_url']).isNotEmpty
        ? asStr(e['thumbnail_preview_url'])
        : asStr(e['thumbnail_url']);
    final title = asStr(e['title']);
    final dur = asInt(e['duration_seconds']);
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
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: landscape ? 88 : 50,
                  height: landscape ? 50 : 70,
                  child: thumb.isEmpty
                      ? Container(
                          color: AppColors.surface2,
                          alignment: Alignment.center,
                          child: Text(
                            '${asInt(e['number'])}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                        )
                      : NetImage(thumb, memCacheWidth: 200),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty
                          ? 'EP ${asInt(e['number'])}'
                          : 'EP ${asInt(e['number'])} · $title',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ReviewStatusChip(e),
                        VideoStatusChip(e),
                        if (e['is_free'] == true)
                          Chip2(
                            tr(context, 'Free', 'Bure'),
                            color: successColor,
                          ),
                        Chip2(landscape ? '16:9' : '9:16'),
                        if (dur > 0)
                          Text(
                            '${dur ~/ 60}:${(dur % 60).toString().padLeft(2, '0')}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textDim,
                            ),
                          ),
                        Text(
                          '${compact(e['views'])} ${tr(context, 'views', 'mitazamo')}',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textDim,
                          ),
                        ),
                      ],
                    ),
                    if (asStr(e['review_status']) == 'rejected' && asStr(e['review_note']).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${tr(context, 'Note', 'Maelezo')}: ${asStr(e['review_note'])}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.danger),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded, color: AppColors.textMuted),
                onSelected: (v) => v == 'delete' ? onDelete() : onTap(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(
                      tr(
                        context,
                        'Edit / upload video',
                        'Hariri / pakia video',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      tr(context, 'Delete', 'Futa'),
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
