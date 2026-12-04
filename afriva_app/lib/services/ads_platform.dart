/// Thin seam over the AppLovin MAX plugin so the rest of the app (and widget
/// tests) never touch its platform channels directly.
///
/// The real implementation lives in `ads_platform_max.dart`; tests use a fake
/// and unsupported platforms (web, desktop) use [NoAdsPlatform].
library;

enum RewardedResult {
  /// The viewer watched long enough: MAX reported the reward.
  earned,

  /// The ad was closed before the reward was earned.
  dismissed,

  /// No ad could be loaded or shown (no fill, network, show error).
  failed,
}

abstract class AdsPlatform {
  /// Starts the ads SDK with [sdkKey] (once). Returns whether ads may be requested.
  Future<bool> initialize(String sdkKey);

  /// The id MAX passes to the server-to-server reward callback ({USER_ID}).
  void setUserId(String userId);

  /// Loads (and keeps) a rewarded ad for [unitId]. True when one is ready.
  Future<bool> loadRewarded(String unitId);

  /// Shows the ad kept by [loadRewarded] for [unitId]; [customData] reaches the
  /// S2S callback as {CUSTOM_DATA}. Completes when the ad is closed.
  Future<RewardedResult> showRewarded({
    required String unitId,
    required String userId,
    required String customData,
  });

  /// Loads (and keeps) an interstitial for [unitId]. True when one is ready.
  Future<bool> loadInterstitial(String unitId);

  bool get hasInterstitial;

  /// Shows the interstitial kept by [loadInterstitial]. Completes when it is
  /// closed; returns false when nothing could be shown.
  Future<bool> showInterstitial();
}

/// Platforms without the ads SDK (web, desktop): never any ads.
class NoAdsPlatform implements AdsPlatform {
  const NoAdsPlatform();

  @override
  Future<bool> initialize(String sdkKey) async => false;

  @override
  void setUserId(String userId) {}

  @override
  Future<bool> loadRewarded(String unitId) async => false;

  @override
  Future<RewardedResult> showRewarded({
    required String unitId,
    required String userId,
    required String customData,
  }) async =>
      RewardedResult.failed;

  @override
  Future<bool> loadInterstitial(String unitId) async => false;

  @override
  bool get hasInterstitial => false;

  @override
  Future<bool> showInterstitial() async => false;
}
