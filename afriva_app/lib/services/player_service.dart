import 'dart:async';

import '../core/api_client.dart';
import '../models/episode.dart';
import '../models/json.dart';

/// Thrown by [PlayerService.play] when the API answers 402 `episode_locked`.
class EpisodeLockedException implements Exception {
  EpisodeLockedException(this.info);
  final UnlockInfo info;
}

/// The rewarded ad was watched but the server could not confirm it in time.
class AdRewardPendingException implements Exception {}

bool isAdRewardPending(ApiException e) => e.code == 'ad_reward_pending';

class PlayerService {
  PlayerService(this._api);
  final ApiClient _api;

  /// Next episodes loaded ahead of time: episode id -> (fetched at, result).
  final _prefetched = <int, (DateTime, PlayResult)>{};
  final _prefetching = <int, Future<void>>{};

  /// Loads an episode's play info ahead of time (no view is recorded), so
  /// moving to it starts the video without waiting for the API.
  Future<void> prefetch(int episodeId) {
    if (_prefetched.containsKey(episodeId)) return Future.value();
    return _prefetching[episodeId] ??= _prefetch(episodeId).whenComplete(() => _prefetching.remove(episodeId));
  }

  Future<void> _prefetch(int episodeId) async {
    try {
      final res = PlayResult.fromJson(asMap(await _api.get('/episodes/$episodeId/play', query: {'prefetch': 1})));
      if (res.videoUrl != null && res.videoUrl!.isNotEmpty) {
        if (_prefetched.length > 6) _prefetched.clear();
        _prefetched[episodeId] = (DateTime.now(), res);
      }
    } catch (_) {
      // Locked, offline...: the normal play call handles it later.
    }
  }

  /// Play info for preloading the next episode's video (no view recorded);
  /// null when it is locked / not ready / offline.
  Future<PlayResult?> preloadInfo(int episodeId) async {
    await prefetch(episodeId);
    return _prefetched[episodeId]?.$2;
  }

  Completer<void>? _onScreen;

  /// The episode on screen started loading: preloads of the next one wait
  /// (see [waitForOnScreen]) so they never compete with it for bandwidth.
  void markOnScreenLoading() {
    if (_onScreen == null || _onScreen!.isCompleted) _onScreen = Completer<void>();
  }

  /// The episode on screen is playing (or failed / locked): preloads may go.
  void markOnScreenStarted() {
    final c = _onScreen;
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> waitForOnScreen({Duration max = const Duration(seconds: 6)}) {
    final c = _onScreen;
    if (c == null || c.isCompleted) return Future.value();
    return c.future.timeout(max, onTimeout: () {});
  }

  /// Forget prefetched play info (e.g. after the viewer's access changed).
  void clearPrefetched() => _prefetched.clear();

  Future<PlayResult> play(int episodeId) async {
    final hit = _prefetched.remove(episodeId);
    // Signed video links stay valid far longer than this.
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(minutes: 5)) {
      // Count the view now that it is really watched.
      _api.post('/episodes/$episodeId/view').catchError((_) => null);
      return hit.$2;
    }
    try {
      return PlayResult.fromJson(asMap(await _api.get('/episodes/$episodeId/play')));
    } on ApiException catch (e) {
      if (e.isEpisodeLocked) {
        throw EpisodeLockedException(
          UnlockInfo.fromJson(asMap(e.body['unlock']), message: e.message),
        );
      }
      rethrow;
    }
  }

  /// [method] is `coins`, `episode_pack` or `ad`. Returns the raw `data` payload.
  Future<Json> unlock(int episodeId, String method) async =>
      asMap(await _api.post('/episodes/$episodeId/unlock', body: {'method': method}));

  /// Confirms a rewarded-ad unlock after the ad's `onUserEarnedReward`.
  ///
  /// The server answers 409 `ad_reward_pending` until Google's server-side
  /// verification callback has reached it, so this retries every [interval]
  /// for up to [timeout], then throws [AdRewardPendingException]. Other
  /// errors (429 `ad_limit_reached`, 403 `ads_disabled`, ...) are rethrown.
  Future<Json> unlockWithAd(
    int episodeId, {
    Duration interval = const Duration(milliseconds: 1500),
    Duration timeout = const Duration(seconds: 20),
    Future<void> Function(Duration)? wait,
  }) async {
    final sleep = wait ?? (d) => Future<void>.delayed(d);
    var waited = Duration.zero;
    while (true) {
      try {
        final data = await unlock(episodeId, 'ad');
        clearPrefetched();
        return data;
      } on ApiException catch (e) {
        if (!isAdRewardPending(e)) rethrow;
        if (waited + interval > timeout) throw AdRewardPendingException();
        await sleep(interval);
        waited += interval;
      }
    }
  }

  Future<void> saveProgress(int episodeId, int seconds) async {
    if (!_api.hasToken) return;
    try {
      await _api.post('/episodes/$episodeId/progress', body: {'progress_seconds': seconds});
    } on ApiException {
      // Progress saving is best-effort.
    }
  }
}
