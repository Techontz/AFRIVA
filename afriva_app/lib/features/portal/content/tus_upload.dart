import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api_client.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

enum UploadPhase {
  idle,
  preparing,
  uploading,
  retrying,
  completing,
  done,
  error,
  cancelled,
}

/// Direct-to-Bunny resumable episode video upload (same flow as the website's
/// `src/lib/videoUpload.ts`):
/// 1. POST `{prefix}/dramas/{d}/episodes/{e}/video-upload` for a signed TUS ticket,
/// 2. TUS (1.0.0) upload straight to Bunny in chunks, streamed from disk,
///    retried with backoff and resumed from the server offset (HEAD),
/// 3. POST `.../video-upload/complete` with `video_id`, which returns the episode.
class TusUpload extends ChangeNotifier {
  TusUpload({required this.portal, required this.path});

  /// API client for the ticket / complete calls.
  final PortalApi portal;

  /// `{prefix}/dramas/{d}/episodes/{e}/video-upload`.
  final String path;

  static const chunkSize = 8 * 1024 * 1024;
  static const _retryDelays = [1, 3, 5, 10, 20, 30];
  static const _fallbackEndpoint = 'https://video.bunnycdn.com/tusupload';

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(minutes: 5),
      receiveTimeout: const Duration(minutes: 2),
      // Status codes are checked by hand (TUS uses 201 / 204 / 409 / 412 ...).
      validateStatus: (_) => true,
    ),
  );

  UploadPhase phase = UploadPhase.idle;
  int sent = 0;
  int total = 0;

  /// Bytes per second, smoothed over the last few seconds.
  double speed = 0;
  String? error;

  /// True once a TUS upload exists on Bunny: [resume] continues instead of restarting.
  bool get resumable => _location != null && phase == UploadPhase.error;
  bool get active => const [
    UploadPhase.preparing,
    UploadPhase.uploading,
    UploadPhase.retrying,
    UploadPhase.completing,
  ].contains(phase);

  /// The updated episode after `/complete`.
  Map<String, dynamic>? episode;

  PlatformFile? _file;
  String _fileType = 'video/mp4';
  Map<String, dynamic>? _ticket;
  Uri? _location;
  CancelToken? _cancel;
  bool _disposed = false;
  final List<(DateTime, int)> _samples = [];

  double get progress => total <= 0 ? 0 : (sent / total).clamp(0, 1).toDouble();

  void _set(UploadPhase p, {String? err}) {
    phase = p;
    error = err;
    if (p != UploadPhase.uploading) speed = 0;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Starts a fresh upload of [file] (name used for the MIME type).
  Future<Map<String, dynamic>?> start(PlatformFile file) async {
    _cancel?.cancel();
    _file = file;
    _fileType = _mimeFor(file.name);
    _ticket = null;
    _location = null;
    episode = null;
    sent = 0;
    total = file.lengthSync() ?? await file.length() ?? 0;
    _samples.clear();
    _set(UploadPhase.preparing);
    try {
      _ticket = asMap(await portal.post(path));
    } catch (e) {
      _set(UploadPhase.error, err: errorMessage(e));
      return null;
    }
    if (phase == UploadPhase.cancelled) return null;
    return _run();
  }

  /// Continues after an error from the bytes Bunny already has.
  Future<Map<String, dynamic>?> resume() async {
    if (_file == null || _ticket == null) return null;
    _samples.clear();
    return _run();
  }

  void cancel() {
    _cancel?.cancel();
    _location = null;
    _set(UploadPhase.cancelled);
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    _dio.close(force: true);
    super.dispose();
  }

  // ---------------------------------------------------------------------------

  Map<String, String> get _authHeaders {
    final t = _ticket!;
    return {
      'AuthorizationSignature': asStr(t['signature']),
      'AuthorizationExpire': asStr(t['expires']),
      'VideoId': asStr(t['video_id']),
      'LibraryId': asStr(t['library_id']),
      'Tus-Resumable': '1.0.0',
    };
  }

  Uri get _endpoint {
    final e = asStr(_ticket?['tus_endpoint']);
    return Uri.parse(e.isEmpty ? _fallbackEndpoint : e);
  }

  Future<Map<String, dynamic>?> _run() async {
    _set(UploadPhase.uploading);
    var attempt = 0;
    while (true) {
      if (phase == UploadPhase.cancelled || _disposed) return null;
      try {
        if (_location == null) {
          await _create();
        } else {
          sent = await _head();
        }
        await _sendChunks();
        break;
      } on _Fatal catch (e) {
        _set(UploadPhase.error, err: e.message);
        return null;
      } catch (e) {
        if (phase == UploadPhase.cancelled || _disposed) return null;
        if (e is DioException && e.type == DioExceptionType.cancel) return null;
        if (attempt >= _retryDelays.length) {
          _set(UploadPhase.error, err: _describe(e));
          return null;
        }
        _set(UploadPhase.retrying, err: _describe(e));
        await Future<void>.delayed(Duration(seconds: _retryDelays[attempt++]));
        if (phase != UploadPhase.retrying) return null;
        _set(UploadPhase.uploading);
      }
    }
    return _complete();
  }

  Future<void> _create() async {
    final title = asStr(_ticket?['title']).isEmpty
        ? (_file?.name ?? 'video')
        : asStr(_ticket?['title']);
    String b64(String s) => base64.encode(utf8.encode(s));
    _cancel = CancelToken();
    final res = await _dio.postUri<dynamic>(
      _endpoint,
      cancelToken: _cancel,
      options: Options(
        headers: {
          ..._authHeaders,
          'Upload-Length': '$total',
          'Upload-Metadata': 'filetype ${b64(_fileType)},title ${b64(title)}',
        },
      ),
    );
    final code = res.statusCode ?? 0;
    if (code != 201 && code != 200) {
      if (code >= 400 && code < 500) throw _Fatal('Upload rejected ($code)');
      throw Exception('Create failed ($code)');
    }
    final loc = res.headers.value('location');
    if (loc == null || loc.isEmpty) {
      throw _Fatal('Upload server sent no location');
    }
    _location = _endpoint.resolve(loc);
    sent = 0;
  }

  /// Current offset on the server.
  Future<int> _head() async {
    _cancel = CancelToken();
    final res = await _dio.headUri<dynamic>(
      _location!,
      cancelToken: _cancel,
      options: Options(headers: _authHeaders),
    );
    final code = res.statusCode ?? 0;
    if (code == 404 || code == 410 || code == 403) {
      _location = null;
      throw _Fatal('The upload expired. Start again.');
    }
    if (code < 200 || code >= 300) throw Exception('HEAD failed ($code)');
    return int.tryParse(res.headers.value('upload-offset') ?? '') ?? 0;
  }

  Future<void> _sendChunks() async {
    while (sent < total) {
      if (phase == UploadPhase.cancelled || _disposed) return;
      final start = sent;
      final end = (start + chunkSize) > total ? total : start + chunkSize;
      final len = end - start;
      _cancel = CancelToken();
      // Streamed straight from disk: a 500 MB file never sits in memory.
      final res = await _dio.patchUri<dynamic>(
        _location!,
        data: _file!.xFile.openRead(start, end),
        cancelToken: _cancel,
        onSendProgress: (s, _) => _progress(start + s),
        options: Options(
          headers: {
            ..._authHeaders,
            'Upload-Offset': '$start',
            'Content-Type': 'application/offset+octet-stream',
            Headers.contentLengthHeader: '$len',
          },
        ),
      );
      final code = res.statusCode ?? 0;
      if (code == 409) {
        // Offset mismatch: re-sync from the server and keep going.
        sent = await _head();
        continue;
      }
      if (code == 404 || code == 410) {
        _location = null;
        throw _Fatal('The upload expired. Start again.');
      }
      if (code < 200 || code >= 300) throw Exception('Upload failed ($code)');
      sent = int.tryParse(res.headers.value('upload-offset') ?? '') ?? end;
      _progress(sent);
    }
  }

  void _progress(int bytes) {
    sent = bytes;
    final now = DateTime.now();
    _samples.add((now, bytes));
    while (_samples.length > 2 &&
        now.difference(_samples.first.$1).inMilliseconds > 5000) {
      _samples.removeAt(0);
    }
    final (t0, b0) = _samples.first;
    final dt = now.difference(t0).inMilliseconds / 1000;
    speed = dt > 0.25
        ? ((bytes - b0) / dt).clamp(0, double.infinity).toDouble()
        : speed;
    _notify();
  }

  Future<Map<String, dynamic>?> _complete() async {
    _set(UploadPhase.completing);
    try {
      final id = asStr(_ticket?['video_id']);
      final ep = await portal.post(
        '$path/complete',
        body: id.isEmpty ? null : {'video_id': id},
      );
      episode = asMap(ep);
      sent = total;
      _set(UploadPhase.done);
      return episode;
    } catch (e) {
      // 409 no_video_upload / video_upload_mismatch: this upload no longer matches the episode.
      if (e is ApiException && e.statusCode == 409) _location = null;
      _set(UploadPhase.error, err: errorMessage(e));
      return null;
    }
  }

  String _describe(Object e) {
    if (e is DioException) return ApiClient.mapError(e).message;
    return e.toString().replaceFirst('Exception: ', '');
  }

  static String _mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      'm4v' => 'video/x-m4v',
      _ => 'video/mp4',
    };
  }
}

class _Fatal implements Exception {
  _Fatal(this.message);
  final String message;
}
