import '../l10n/l10n.dart';
import 'json.dart';

class Episode {
  const Episode({
    required this.id,
    required this.number,
    this.title = '',
    this.durationSeconds = 0,
    this.thumbnailUrl = '',
    this.isFree = false,
    this.isUnlocked = false,
    this.videoUrl,
    this.orientation = 'portrait',
    this.description = '',
    this.hasVideo = true,
  });

  final int id;
  final int number;
  final String title;
  final int durationSeconds;
  final String thumbnailUrl;
  final bool isFree;
  final bool isUnlocked;

  /// Only present from the play endpoint / feed.
  final String? videoUrl;

  /// `portrait` (vertical 9:16, default) or `landscape` (16:9).
  final String orientation;

  /// Optional long write-up (tiny Markdown subset, see RichDescription). '' when absent.
  final String description;

  /// False while the episode is still in production (no video uploaded yet).
  final bool hasVideo;

  bool get isLandscape => orientation == 'landscape';

  bool get isLocked => !isFree && !isUnlocked;

  Episode copyWith({bool? isUnlocked, String? videoUrl}) => Episode(
        id: id,
        number: number,
        title: title,
        durationSeconds: durationSeconds,
        thumbnailUrl: thumbnailUrl,
        isFree: isFree,
        isUnlocked: isUnlocked ?? this.isUnlocked,
        videoUrl: videoUrl ?? this.videoUrl,
        orientation: orientation,
        description: description,
        hasVideo: hasVideo,
      );

  factory Episode.fromJson(Json j) => Episode(
        id: asInt(j['id']),
        number: asInt(j['number']),
        title: asString(j['title']),
        durationSeconds: asInt(j['duration_seconds']),
        thumbnailUrl: asString(j['thumbnail_url']),
        isFree: asBool(j['is_free']),
        isUnlocked: asBool(j['is_unlocked']),
        videoUrl: asStringOrNull(j['video_url']),
        orientation: asString(j['orientation']).toLowerCase() == 'landscape' ? 'landscape' : 'portrait',
        description: asString(j['description']).trim(),
        hasVideo: j['has_video'] == null || asBool(j['has_video']),
      );
}

/// `GET /episodes/{id}/play` success payload.
class PlayResult {
  const PlayResult({
    required this.videoUrl,
    required this.episode,
    this.nextEpisodeId,
    this.prevEpisodeId,
  });

  /// mp4 or HLS (`.m3u8`, possibly signed). Null while the video is still
  /// uploading / encoding: the UI shows "Coming soon".
  final String? videoUrl;
  final Episode episode;
  final int? nextEpisodeId;
  final int? prevEpisodeId;

  factory PlayResult.fromJson(Json j) => PlayResult(
        videoUrl: asStringOrNull(j['video_url']),
        episode: Episode.fromJson(asMap(j['episode'])),
        nextEpisodeId: asIntOrNull(j['next_episode_id']),
        prevEpisodeId: asIntOrNull(j['prev_episode_id']),
      );
}

/// The `unlock` object of a 402 `episode_locked` response.
class UnlockInfo {
  const UnlockInfo({
    this.coinsRequired = 0,
    this.userCoins = 0,
    this.canUsePack = false,
    this.episodesRemaining = 0,
    this.requiresLogin = false,
    this.message = '',
    this.adUnlock = AdUnlockInfo.unavailable,
  });

  final int coinsRequired;
  final int userCoins;
  final bool canUsePack;
  final int episodesRemaining;
  final bool requiresLogin;
  final String message;

  /// Rewarded-ad unlock availability (`unlock.ad_unlock`).
  final AdUnlockInfo adUnlock;

  bool get hasEnoughCoins => userCoins >= coinsRequired && coinsRequired > 0;

  factory UnlockInfo.fromJson(Json j, {String? message}) => UnlockInfo(
        coinsRequired: asInt(j['coins_required']),
        userCoins: asInt(j['user_coins']),
        canUsePack: asBool(j['can_use_pack']),
        episodesRemaining: asInt(j['episodes_remaining']),
        requiresLogin: asBool(j['requires_login']),
        message: message ?? L10n.current.errorEpisodeLocked,
        adUnlock: AdUnlockInfo.fromJson(asMapOrNull(j['ad_unlock'])),
      );
}

/// `unlock.ad_unlock`: whether "watch an ad to unlock" is offered. Not
/// available for guests, when ads are off or once today's cap is used up.
class AdUnlockInfo {
  const AdUnlockInfo({this.available = false, this.remainingToday = 0, this.perDay = 0});

  static const unavailable = AdUnlockInfo();

  final bool available;
  final int remainingToday;
  final int perDay;

  factory AdUnlockInfo.fromJson(Json? j) => j == null
      ? unavailable
      : AdUnlockInfo(
          available: asBool(j['available']),
          remainingToday: asInt(j['remaining_today']),
          perDay: asInt(j['per_day']),
        );
}
