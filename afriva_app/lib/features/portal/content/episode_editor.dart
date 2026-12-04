import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../portal_kit.dart';
import 'content_kit.dart';
import 'episodes_screen.dart';
import 'image_pick.dart';
import 'markdown_field.dart';
import 'tus_upload.dart';

/// Add / edit one episode, then (optionally) upload its video straight to
/// Bunny with TUS. Pops `true` when something changed.
class EpisodeEditorPage extends StatefulWidget {
  const EpisodeEditorPage({
    super.key,
    required this.base,
    this.episode,
    required this.defaultNumber,
    required this.freeEpisodes,
  });

  /// `{prefix}/dramas/{d}/episodes`.
  final String base;
  final Map<String, dynamic>? episode;
  final int defaultNumber;
  final int freeEpisodes;

  @override
  State<EpisodeEditorPage> createState() => _EpisodeEditorPageState();
}

class _EpisodeEditorPageState extends State<EpisodeEditorPage> {
  Map<String, dynamic>? _ep;
  late final _number = TextEditingController(
    text:
        '${widget.episode == null ? widget.defaultNumber : asInt(widget.episode!['number'])}',
  );
  late final _title = TextEditingController(
    text: asStr(widget.episode?['title']),
  );
  late final _description = TextEditingController(
    text: asStr(widget.episode?['description']),
  );
  late final _duration = TextEditingController(
    text: asInt(widget.episode?['duration_seconds']) > 0
        ? '${asInt(widget.episode!['duration_seconds'])}'
        : '',
  );
  late final String _initialUrl =
      asStr(widget.episode?['bunny_video_id']).isNotEmpty
      ? ''
      : asStr(widget.episode?['video_url']);
  late final _videoUrl = TextEditingController(text: _initialUrl);
  late final _thumbUrl = TextEditingController(
    text: asStr(widget.episode?['thumbnail_url']),
  );
  late String _orientation = asStr(widget.episode?['orientation']).isEmpty
      ? 'portrait'
      : asStr(widget.episode!['orientation']);
  late bool _isFree = widget.episode == null
      ? widget.defaultNumber <= widget.freeEpisodes
      : widget.episode!['is_free'] == true;
  late String _videoMode = _initialUrl.isNotEmpty ? 'url' : 'upload';
  PlatformFile? _video;
  int _videoSize = 0;
  PickedImage? _thumb;

  bool _saving = false;
  bool _changed = false;
  Object? _error;
  TusUpload? _upload;

  @override
  void initState() {
    super.initState();
    _ep = widget.episode;
  }

  @override
  void dispose() {
    for (final c in [
      _number,
      _title,
      _description,
      _duration,
      _videoUrl,
      _thumbUrl,
    ]) {
      c.dispose();
    }
    _upload?.dispose();
    super.dispose();
  }

  String? _err(String f) => fieldErr(_error, f);

  Future<void> _pickVideo() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.video);
      if (files.isEmpty) return;
      final f = files.first;
      final size = f.lengthSync() ?? await f.length() ?? 0;
      setState(() {
        _video = f;
        _videoSize = size;
      });
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final creating = _ep == null;
    if (creating &&
        (_videoMode == 'upload'
            ? _video == null
            : _videoUrl.text.trim().isEmpty)) {
      portalToast(
        context,
        tr(
          context,
          'Choose a video for this episode.',
          'Chagua video ya episode hii.',
        ),
      );
      return;
    }
    final number = int.tryParse(_number.text.trim());
    if (number == null || number < 1) {
      portalToast(
        context,
        tr(
          context,
          'Enter a valid episode number.',
          'Weka namba sahihi ya episode.',
        ),
      );
      return;
    }
    final body = <String, dynamic>{
      'number': number,
      'title': _title.text.trim().isEmpty ? null : _title.text.trim(),
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text,
      'duration_seconds': int.tryParse(_duration.text.trim()) ?? 0,
      'is_free': _isFree,
      'orientation': _orientation,
      if (_thumb == null)
        'thumbnail_url': _thumbUrl.text.trim().isEmpty
            ? null
            : _thumbUrl.text.trim(),
    };
    // Only send video_url when the URL path is used and it changed, so saving
    // metadata never clobbers a Bunny-hosted video.
    final url = _videoUrl.text.trim();
    if (_videoMode == 'url' && url != _initialUrl) {
      body['video_url'] = url.isEmpty ? null : url;
    }

    Object payload = body;
    if (_thumb != null) {
      final fd = FormData();
      body.forEach(
        (k, v) => fd.fields.add(
          MapEntry(k, v == null ? '' : (v is bool ? (v ? '1' : '0') : '$v')),
        ),
      );
      fd.files.add(MapEntry('thumbnail', _thumb!.toMultipart()));
      if (!creating) fd.fields.add(const MapEntry('_method', 'PUT'));
      payload = fd;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = PortalApi.of(context);
    try {
      final path = creating ? widget.base : '${widget.base}/${_ep!['id']}';
      final res = asMap(
        creating || payload is FormData
            ? await api.post(path, body: payload)
            : await api.put(path, body: payload),
      );
      if (!mounted) return;
      _changed = true;
      setState(() {
        _ep = res.isEmpty ? _ep : res;
        _thumb = null;
      });
      portalToast(
        context,
        creating
            ? tr(
                context,
                'Episode $number added.',
                'Episode $number imeongezwa.',
              )
            : tr(context, 'Episode saved.', 'Episode imehifadhiwa.'),
      );
      if (_videoMode == 'upload' && _video != null && _ep != null) {
        await _startUpload();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      portalError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startUpload() async {
    _upload?.dispose();
    final up = TusUpload(
      portal: PortalApi.of(context),
      path: '${widget.base}/${_ep!['id']}/video-upload',
    );
    setState(() => _upload = up);
    final done = await up.start(_video!);
    if (done != null && mounted) {
      setState(() => _ep = done);
      portalToast(
        context,
        tr(
          context,
          'Video uploaded. It is processing now.',
          'Video imepakiwa. Inachakatwa sasa.',
        ),
      );
    }
  }

  Future<bool> _confirmLeave() async {
    final up = _upload;
    if (up == null || !up.active) return true;
    final ok = await portalConfirm(
      context,
      tr(context, 'Stop the upload?', 'Sitisha upakiaji?'),
      message: tr(
        context,
        'The video upload is still running. Leaving cancels it.',
        'Video bado inapakiwa. Ukiondoka itasitishwa.',
      ),
      danger: true,
    );
    if (ok) up.cancel();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final editing = _ep != null;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            editing
                ? tr(
                    context,
                    'Episode ${asInt(_ep!['number'])}',
                    'Episode ${asInt(_ep!['number'])}',
                  )
                : tr(context, 'Add episode', 'Ongeza episode'),
          ),
        ),
        body: _upload != null ? _uploadView(_upload!) : _form(),
      ),
    );
  }

  // ---- Upload progress ---------------------------------------------------------

  Widget _uploadView(TusUpload up) {
    return ListenableBuilder(
      listenable: up,
      builder: (context, _) {
        final pct = (up.progress * 100).toStringAsFixed(
          up.progress < 0.1 ? 1 : 0,
        );
        final (label, color) = switch (up.phase) {
          UploadPhase.preparing => (
            tr(context, 'Preparing upload...', 'Inaandaa upakiaji...'),
            infoColor,
          ),
          UploadPhase.uploading => (
            tr(context, 'Uploading $pct%', 'Inapakia $pct%'),
            AppColors.primary,
          ),
          UploadPhase.retrying => (
            tr(
              context,
              'Connection lost, retrying...',
              'Mtandao umekatika, inajaribu tena...',
            ),
            goldColor,
          ),
          UploadPhase.completing => (
            tr(context, 'Finishing...', 'Inakamilisha...'),
            infoColor,
          ),
          UploadPhase.done => (
            tr(context, 'Upload complete', 'Upakiaji umekamilika'),
            successColor,
          ),
          UploadPhase.cancelled => (
            tr(context, 'Upload cancelled', 'Upakiaji umesitishwa'),
            AppColors.textMuted,
          ),
          UploadPhase.error => (
            tr(context, 'Upload failed', 'Upakiaji umeshindwa'),
            AppColors.danger,
          ),
          UploadPhase.idle => ('', AppColors.textMuted),
        };
        final eta = up.speed > 0
            ? ((up.total - up.sent) / up.speed).round()
            : null;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PortalCard(
              title: tr(context, 'Video upload', 'Upakiaji wa video'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _video?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: up.phase == UploadPhase.preparing
                          ? null
                          : up.progress,
                      minHeight: 8,
                      backgroundColor: AppColors.surface2,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '${formatBytes(up.sent)} / ${formatBytes(up.total)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      if (up.phase == UploadPhase.uploading && up.speed > 0)
                        Text(
                          '${formatBytes(up.speed)}/s${eta != null ? ' · ${eta ~/ 60}m ${eta % 60}s' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                  if (up.error != null && up.phase != UploadPhase.done) ...[
                    const SizedBox(height: 10),
                    Text(
                      up.error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: up.phase == UploadPhase.retrying
                            ? goldColor
                            : AppColors.danger,
                      ),
                    ),
                  ],
                  if (up.phase == UploadPhase.done) ...[
                    const SizedBox(height: 10),
                    Text(
                      tr(
                        context,
                        'Bunny is encoding the video. The episode shows "Ready" when it can be played.',
                        'Bunny inachakata video. Episode itaonyesha "Tayari" ikiwa tayari kuchezwa.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                  if (up.phase == UploadPhase.error ||
                      up.phase == UploadPhase.cancelled) ...[
                    const SizedBox(height: 10),
                    Text(
                      tr(
                        context,
                        'The episode is saved. You can upload its video again any time.',
                        'Episode imehifadhiwa. Unaweza kupakia video yake tena wakati wowote.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (up.active)
              PillButton(
                label: tr(context, 'Cancel upload', 'Sitisha upakiaji'),
                secondary: true,
                expand: true,
                onPressed: up.phase == UploadPhase.completing
                    ? null
                    : up.cancel,
              ),
            if (up.resumable) ...[
              PillButton(
                label: tr(context, 'Resume', 'Endelea'),
                icon: Icons.play_arrow_rounded,
                expand: true,
                onPressed: up.resume,
              ),
              const SizedBox(height: 10),
            ],
            if (up.phase == UploadPhase.error ||
                up.phase == UploadPhase.cancelled) ...[
              PillButton(
                label: tr(context, 'Start again', 'Anza upya'),
                icon: Icons.refresh_rounded,
                secondary: up.resumable,
                expand: true,
                onPressed: _startUpload,
              ),
              const SizedBox(height: 10),
            ],
            if (!up.active)
              PillButton(
                label: tr(context, 'Done', 'Maliza'),
                secondary: up.phase != UploadPhase.done,
                expand: true,
                onPressed: () => Navigator.of(context).pop(true),
              ),
          ],
        );
      },
    );
  }

  // ---- Form ----------------------------------------------------------------------

  Widget _form() {
    final ep = _ep;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        PortalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FieldLabel(tr(context, 'Number', 'Namba')),
                        TextField(
                          controller: _number,
                          keyboardType: TextInputType.number,
                          decoration: portalInput(error: _err('number')),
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
                          tr(context, 'Title (optional)', 'Jina (si lazima)'),
                        ),
                        TextField(
                          controller: _title,
                          maxLength: 190,
                          decoration: portalInput(
                            hint: 'Episode ${_number.text}',
                            error: _err('title'),
                            counter: '',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FieldLabel(tr(context, 'Orientation', 'Mwelekeo')),
              Segmented<String>(
                value: _orientation,
                options: [
                  ('portrait', tr(context, 'Portrait 9:16', 'Wima 9:16')),
                  ('landscape', tr(context, 'Landscape 16:9', 'Mlalo 16:9')),
                ],
                onChanged: (v) => setState(() => _orientation = v),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: FieldLabel(tr(context, 'Video', 'Video'))),
                  if (ep != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: VideoStatusChip(ep),
                    ),
                ],
              ),
              Segmented<String>(
                value: _videoMode,
                options: [
                  ('upload', tr(context, 'Upload video', 'Pakia video')),
                  ('url', tr(context, 'Paste a URL', 'Bandika kiungo')),
                ],
                onChanged: (v) => setState(() => _videoMode = v),
              ),
              const SizedBox(height: 10),
              if (_videoMode == 'upload') ...[
                InkWell(
                  onTap: _pickVideo,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.video_file_outlined,
                          color: _video == null
                              ? AppColors.textDim
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _video == null
                                ? tr(
                                    context,
                                    'Choose a video file',
                                    'Chagua faili la video',
                                  )
                                : '${_video!.name} · ${formatBytes(_videoSize)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _video == null
                                  ? AppColors.textMuted
                                  : AppColors.text,
                            ),
                          ),
                        ),
                        if (_video != null)
                          Text(
                            tr(context, 'Change', 'Badilisha'),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  ep != null && episodeVideoStatus(ep) != 'none'
                      ? tr(
                          context,
                          'Choosing a file replaces the current video once the new one is ready.',
                          'Ukichagua faili, video ya sasa itabadilishwa mpya ikiwa tayari.',
                        )
                      : tr(
                          context,
                          'MP4 or MOV. It uploads straight to our video server and resumes if the connection drops.',
                          'MP4 au MOV. Inapakiwa moja kwa moja kwenye seva ya video na inaendelea mtandao ukikatika.',
                        ),
                  style: TextStyle(fontSize: 11.5, color: AppColors.textDim),
                ),
              ] else
                TextField(
                  controller: _videoUrl,
                  keyboardType: TextInputType.url,
                  decoration: portalInput(
                    hint: 'https://.../video.mp4 or .m3u8',
                    error: _err('video_url'),
                  ),
                ),
              if (_err('video') != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _err('video')!,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ImagePickBox(
                label: tr(
                  context,
                  'Thumbnail (optional)',
                  'Picha ndogo (si lazima)',
                ),
                url: _thumb != null
                    ? ''
                    : (asStr(ep?['thumbnail_preview_url']).isNotEmpty &&
                              _thumbUrl.text == asStr(ep?['thumbnail_url'])
                          ? asStr(ep?['thumbnail_preview_url'])
                          : _thumbUrl.text),
                picked: _thumb,
                aspectRatio: _orientation == 'landscape' ? 16 / 9 : 9 / 16,
                width: _orientation == 'landscape' ? 160 : 90,
                error: _err('thumbnail') ?? _err('thumbnail_url'),
                onPicked: (p) => setState(() => _thumb = p),
                onCleared: () => setState(() {
                  _thumb = null;
                  _thumbUrl.clear();
                }),
              ),
              const SizedBox(height: 14),
              FieldLabel(
                tr(
                  context,
                  'Duration (seconds, optional)',
                  'Muda (sekunde, si lazima)',
                ),
              ),
              TextField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: portalInput(
                  hint: '90',
                  error: _err('duration_seconds'),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isFree,
                activeThumbColor: AppColors.primary,
                title: Text(tr(context, 'Free to watch', 'Bure kutazama')),
                subtitle: Text(
                  tr(
                    context,
                    'The first ${widget.freeEpisodes} episodes are free by default.',
                    'Episode ${widget.freeEpisodes} za kwanza ni bure kwa kawaida.',
                  ),
                  style: TextStyle(fontSize: 12, color: AppColors.textDim),
                ),
                onChanged: (v) => setState(() => _isFree = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PortalCard(
          title: tr(context, 'Description (optional)', 'Maelezo (si lazima)'),
          child: MarkdownField(
            controller: _description,
            maxLength: 20000,
            minLines: 4,
            error: _err('description'),
          ),
        ),
        const SizedBox(height: 18),
        PillButton(
          label: ep == null
              ? tr(context, 'Add episode', 'Ongeza episode')
              : (_videoMode == 'upload' && _video != null
                    ? tr(context, 'Save and upload', 'Hifadhi na pakia')
                    : tr(context, 'Save', 'Hifadhi')),
          loading: _saving,
          expand: true,
          onPressed: _save,
        ),
      ],
    );
  }
}
