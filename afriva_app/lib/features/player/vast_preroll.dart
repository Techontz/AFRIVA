import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:interactive_media_ads/interactive_media_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../services/ads_service.dart';

/// Hosts an optional VAST pre-roll over a video page.
///
/// [runPreroll] shows [VastPrerollOverlay] (via [prerollOverlay] in build)
/// and completes when it is over; content playback awaits it. Any failure,
/// a timeout or no fill completes it at once, so an ad never blocks watching.
mixin PrerollHost<T extends StatefulWidget> on State<T> {
  VastConfig? _prerollConfig;
  Completer<void>? _prerollDone;
  int _prerollKey = 0;

  bool get prerollShowing => _prerollConfig != null;

  Future<void> runPreroll(VastConfig config) {
    endPreroll();
    final done = Completer<void>();
    _prerollDone = done;
    if (mounted) {
      setState(() {
        _prerollConfig = config;
        _prerollKey++;
      });
    }
    return done.future;
  }

  /// Ends the pre-roll (finished, skipped, failed, or the page went away).
  void endPreroll() {
    final done = _prerollDone;
    _prerollDone = null;
    if (done != null && !done.isCompleted) done.complete();
    if (_prerollConfig != null) {
      _prerollConfig = null;
      if (mounted) setState(() {});
    }
  }

  /// Add on top of the page's Stack (null when no pre-roll is on).
  Widget? prerollOverlay() {
    final c = _prerollConfig;
    if (c == null) return null;
    return Positioned.fill(
      child: VastPrerollOverlay(key: ValueKey('preroll-$_prerollKey'), config: c, onFinished: endPreroll),
    );
  }
}

/// Full-screen VAST ad (Google IMA) with a "Skip" button after
/// `skip_after` seconds. Calls [onFinished] exactly once: when the ad ends,
/// is skipped, errors, or nothing starts within [timeout].
class VastPrerollOverlay extends StatefulWidget {
  const VastPrerollOverlay({
    super.key,
    required this.config,
    required this.onFinished,
    this.timeout = const Duration(seconds: 6),
  });

  final VastConfig config;
  final VoidCallback onFinished;
  final Duration timeout;

  @override
  State<VastPrerollOverlay> createState() => _VastPrerollOverlayState();
}

class _VastPrerollOverlayState extends State<VastPrerollOverlay> {
  // Kept referenced for the whole ad break (the SDK delivers its events to it).
  // ignore: unused_field
  AdsLoader? _loader;
  AdsManager? _manager;
  Timer? _timeout;
  Timer? _ticker;
  bool _started = false;
  bool _finished = false;
  bool _paused = false;
  int _secondsLeft = 0;
  late final AppLifecycleListener _lifecycle;

  late final AdDisplayContainer _container = AdDisplayContainer(onContainerAdded: _onContainerAdded);

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.config.skipAfter;
    _timeout = Timer(widget.timeout, () {
      if (!_started) _finish('timeout');
    });
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _paused = true;
        _manager?.pause();
      },
      onShow: () {
        if (!_paused) return;
        _paused = false;
        _manager?.resume();
      },
    );
  }

  void _onContainerAdded(AdDisplayContainer container) {
    if (_finished) return;
    try {
      final loader = AdsLoader(
        container: container,
        onAdsLoaded: (data) {
          if (_finished) {
            data.manager.destroy();
            return;
          }
          final manager = _manager = data.manager;
          manager.setAdsManagerDelegate(AdsManagerDelegate(
            onAdEvent: _onAdEvent,
            onAdErrorEvent: (e) => _finish('ad error: ${e.error.message}'),
          ));
          manager.init(settings: AdsRenderingSettings(enablePreloading: true));
        },
        onAdsLoadError: (data) => _finish('load error: ${data.error.message}'),
      );
      _loader = loader;
      loader.requestAds(AdsRequest(
        adTagUrl: widget.config.tagFor(),
        vastLoadTimeout: widget.timeout,
        adWillAutoPlay: true,
      ));
    } catch (e) {
      _finish('request failed: $e');
    }
  }

  void _onAdEvent(AdEvent event) {
    switch (event.type) {
      case AdEventType.loaded:
        if (_paused) return;
        _manager?.start();
      case AdEventType.contentPauseRequested:
      case AdEventType.adBreakStarted:
        _onStarted();
      case AdEventType.contentResumeRequested:
      case AdEventType.allAdsCompleted:
      case AdEventType.skipped:
        _finish('done');
      case AdEventType.paused:
        _ticker?.cancel();
      case AdEventType.resumed:
        _startTicker();
      case _:
    }
  }

  void _onStarted() {
    if (_started || _finished) return;
    _timeout?.cancel();
    if (mounted) setState(() => _started = true);
    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    if (_secondsLeft <= 0) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  void _finish(String why) {
    if (_finished) return;
    _finished = true;
    if (kDebugMode) debugPrint('[vast] pre-roll over: $why');
    _timeout?.cancel();
    _ticker?.cancel();
    final m = _manager;
    _manager = null;
    m?.destroy();
    widget.onFinished();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timeout?.cancel();
    _ticker?.cancel();
    _manager?.destroy();
    _loader = null;
    if (!_finished) {
      _finished = true;
      // The host is going away too; still release whoever awaits the ad.
      scheduleMicrotask(widget.onFinished);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final l = context.l10n;
    final canSkip = _started && _secondsLeft <= 0;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Must stay on screen (and unchanged) for the whole ad break.
          _container,
          if (!_started)
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70),
              ),
            ),
          Positioned(
            top: top + 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                l.adBadge,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_started)
            Positioned(
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 96,
              child: Material(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(4)),
                child: InkWell(
                  onTap: canSkip ? () => _finish('skipped by viewer') : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          canSkip ? l.adSkip : l.adSkipIn(_secondsLeft),
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        if (canSkip) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.skip_next_rounded, color: Colors.white, size: 20),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (!_started)
            Positioned(
              top: top + 6,
              right: 6,
              child: IconButton(
                tooltip: l.actionNotNow,
                onPressed: () => _finish('closed while loading'),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }
}
