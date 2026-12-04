import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../core/api_client.dart';
import '../../../core/config.dart';
import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

/// Opens a URL outside the app (browser / system viewer).
Future<void> openExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) portalToast(context, tr(context, 'Could not open the link', 'Imeshindikana kufungua kiungo'));
  }
}

/// Plays a sample video (signed HLS URL) in a full-screen dialog.
Future<void> playSample(BuildContext context, String title, String url) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => _SamplePlayer(title: title, url: url)),
  );
}

class _SamplePlayer extends StatefulWidget {
  const _SamplePlayer({required this.title, required this.url});
  final String title;
  final String url;

  @override
  State<_SamplePlayer> createState() => _SamplePlayerState();
}

class _SamplePlayerState extends State<_SamplePlayer> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  Object? _error;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (mounted) {
        setState(() {});
        _c.play();
      }
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
    });
    _c.addListener(_tick);
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: tr(context, 'Open in browser', 'Fungua kwenye kivinjari'),
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => openExternal(context, widget.url),
          ),
        ],
      ),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tr(context, 'This video could not be played here. Open it in the browser instead.',
                      'Video hii haiwezi kuchezwa hapa. Ifungue kwenye kivinjari.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              )
            : !_c.value.isInitialized
                ? const CircularProgressIndicator()
                : GestureDetector(
                    onTap: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                    child: Stack(alignment: Alignment.bottomCenter, children: [
                      AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
                      if (!_c.value.isPlaying)
                        const Positioned.fill(
                          child: Center(child: Icon(Icons.play_circle_fill_rounded, size: 72, color: Colors.white70)),
                        ),
                      VideoProgressIndicator(
                        _c,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(playedColor: AppColors.primary),
                      ),
                    ]),
                  ),
      ),
    );
  }
}

/// Shows the applicant's ID document. Cloud storage returns a short-lived
/// signed URL (`?as=url`); local storage streams the file through the API.
Future<void> showIdDocument(BuildContext context, int companyId) async {
  final apiClient = context.read<ApiClient>();
  final path = '/admin/companies/$companyId/id-document';
  final notFound = tr(context, 'No ID document was uploaded.', 'Hakuna kitambulisho kilichopakiwa.');
  showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
  String? url;
  bool pdf = false;
  Uint8List? bytes;
  String? contentType;
  Object? error;
  try {
    final dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiUrl,
      responseType: ResponseType.bytes,
      headers: {
        'Accept': 'application/json',
        if (apiClient.token != null) 'Authorization': 'Bearer ${apiClient.token}',
      },
    ));
    final res = await dio.get<List<int>>(path, queryParameters: {'as': 'url'});
    contentType = res.headers.value('content-type') ?? '';
    final data = Uint8List.fromList(res.data ?? const []);
    if (contentType.contains('json')) {
      final body = asMap(_decodeJson(data));
      final d = asMap(body['data']);
      url = str(d['url']);
      pdf = d['pdf'] == true;
    } else {
      bytes = data;
      pdf = contentType.contains('pdf');
    }
  } on DioException catch (e) {
    error = e.response?.statusCode == 404 ? notFound : e.message ?? e;
  } catch (e) {
    error = e;
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  if (error != null) {
    portalToast(context, error is String ? error : errorMessage(error));
    return;
  }
  if (url != null && url.isNotEmpty) {
    if (pdf) {
      await openExternal(context, url);
      return;
    }
    await _showImage(context, Image.network(url, fit: BoxFit.contain), externalUrl: url);
    return;
  }
  if (bytes != null) {
    if (pdf) {
      portalToast(
        context,
        tr(context, 'This ID document is a PDF. Open it from the website admin.',
            'Kitambulisho hiki ni PDF. Kifungue kwenye tovuti ya admin.'),
      );
      return;
    }
    await _showImage(context, Image.memory(bytes, fit: BoxFit.contain));
  }
}

Object? _decodeJson(Uint8List data) {
  try {
    return jsonDecode(utf8.decode(data));
  } catch (_) {
    return null;
  }
}

Future<void> _showImage(BuildContext context, Widget image, {String? externalUrl}) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (c) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(tr(c, 'ID document', 'Kitambulisho')),
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => c.pop()),
        actions: [
          if (externalUrl != null)
            IconButton(icon: const Icon(Icons.open_in_new_rounded), onPressed: () => openExternal(c, externalUrl)),
        ],
      ),
      body: InteractiveViewer(maxScale: 5, child: Center(child: image)),
    ),
  ));
}
