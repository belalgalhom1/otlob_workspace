import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

import '../../utils/external_action_launcher.dart';

typedef ChatVideoControllerFactory = VideoPlayerController Function(
  String resolvedUrl,
  String? localFilePath,
);

/// Coordinates inline chat video players so only one video plays at a time.
class _ActiveChatVideoRegistry {
  static VoidCallback? _pauseActive;

  static void claim(VoidCallback pauseSelf) {
    if (_pauseActive != null && _pauseActive != pauseSelf) {
      try {
        _pauseActive?.call();
      } catch (_) {}
    }
    _pauseActive = pauseSelf;
  }

  static void release(VoidCallback pauseSelf) {
    if (_pauseActive == pauseSelf) {
      _pauseActive = null;
    }
  }
}

String _formatVideoDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 359999);
  final hours = totalSeconds ~/ 3600;
  final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$minutes:$seconds';
  }
  return '$minutes:$seconds';
}

/// Reusable inline + fullscreen video player for chat bubbles and media preview
/// dialogs across Customer, Driver, and Vendor Admin apps.
///
/// Performance guarantees:
/// - Lazy controller initialization (zero hardware decoders allocated while
///   scrolling past video messages).
/// - Async local-file check (no synchronous disk I/O on the UI thread).
/// - Zero per-frame widget rebuilds during playback once controls auto-hide;
///   seek bar updates are isolated inside a scoped [ValueListenableBuilder].
/// - Debounced scrubbing: slider drag updates smoothly at 60fps and only invokes
///   native `seekTo` once on drag release (`onChangeEnd`).
/// - Hardware texture surface is isolated in its own [RepaintBoundary] and
///   automatically pauses when the app moves to background.
class ChatVideoPlayerWidget extends StatefulWidget {
  final String url;
  final String? localFilePath;
  final bool isMe;
  final Color primaryColor;
  final Map<String, dynamic>? metadata;
  final String Function(String url)? formatImageUrl;
  final void Function(String url)? onVideoTap;
  final bool allowFullscreen;
  final double? maxWidth;
  final double maxHeight;
  final double minHeight;
  final double borderRadius;
  final ChatVideoControllerFactory? controllerFactory;

  const ChatVideoPlayerWidget({
    super.key,
    required this.url,
    this.localFilePath,
    required this.isMe,
    required this.primaryColor,
    this.metadata,
    this.formatImageUrl,
    this.onVideoTap,
    this.allowFullscreen = true,
    this.maxWidth,
    this.maxHeight = 260,
    this.minHeight = 160,
    this.borderRadius = 14,
    this.controllerFactory,
  });

  @override
  State<ChatVideoPlayerWidget> createState() => _ChatVideoPlayerWidgetState();
}

class _ChatVideoPlayerWidgetState extends State<ChatVideoPlayerWidget>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _isInitializing = false;
  bool _hasError = false;
  bool _showControls = true;
  bool _isMuted = false;
  bool _isFullscreenOpen = false;
  Timer? _hideControlsTimer;

  // Last discrete playback state used to avoid rebuilding the whole bubble on
  // every position tick.
  bool _lastIsPlaying = false;
  bool _lastIsBuffering = false;
  bool _lastIsCompleted = false;
  bool _lastIsInitialized = false;

  String get _resolvedUrl {
    final raw = widget.url.trim();
    if (raw.isEmpty) return '';
    return widget.formatImageUrl != null ? widget.formatImageUrl!(raw) : raw;
  }

  String? get _resolvedThumbnailUrl {
    final raw = widget.metadata?['thumbnailUrl']?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    return widget.formatImageUrl != null ? widget.formatImageUrl!(raw) : raw;
  }

  int? get _metadataDurationSeconds =>
      (widget.metadata?['durationSeconds'] as num?)?.toInt();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      final ctrl = _controller;
      if (ctrl != null && ctrl.value.isInitialized && ctrl.value.isPlaying) {
        unawaited(ctrl.pause());
      }
    }
  }

  @override
  void didUpdateWidget(covariant ChatVideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.localFilePath != widget.localFilePath) {
      _disposeController();
      _hasError = false;
      _isInitializing = false;
      _showControls = true;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideControlsTimer?.cancel();
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    _ActiveChatVideoRegistry.release(_pauseFromRegistry);
    final ctrl = _controller;
    _controller = null;
    _lastIsPlaying = false;
    _lastIsBuffering = false;
    _lastIsCompleted = false;
    _lastIsInitialized = false;
    if (ctrl != null) {
      ctrl.removeListener(_onControllerTick);
      unawaited(ctrl.dispose());
    }
  }

  void _pauseFromRegistry() {
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized && ctrl.value.isPlaying) {
      unawaited(ctrl.pause());
    }
  }

  bool _computeIsCompleted(VideoPlayerValue val) {
    return val.isCompleted ||
        (val.duration > Duration.zero && val.position >= val.duration);
  }

  /// Only triggers `setState` on discrete state transitions (playing, buffering,
  /// completed, initialized, error) — never on high-frequency position ticks.
  void _onControllerTick() {
    if (!mounted) return;
    final ctrl = _controller;
    if (ctrl == null) return;
    final val = ctrl.value;

    if (val.hasError && !_hasError) {
      setState(() => _hasError = true);
      return;
    }

    final completed = _computeIsCompleted(val);
    final discreteChanged = val.isPlaying != _lastIsPlaying ||
        val.isBuffering != _lastIsBuffering ||
        completed != _lastIsCompleted ||
        val.isInitialized != _lastIsInitialized;

    if (!discreteChanged) return;

    _lastIsPlaying = val.isPlaying;
    _lastIsBuffering = val.isBuffering;
    _lastIsCompleted = completed;
    _lastIsInitialized = val.isInitialized;

    if (completed && !_showControls) {
      _hideControlsTimer?.cancel();
      setState(() => _showControls = true);
      return;
    }
    setState(() {});
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      final ctrl = _controller;
      if (ctrl != null &&
          ctrl.value.isInitialized &&
          ctrl.value.isPlaying &&
          !_isFullscreenOpen) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<bool> _hasValidLocalFileAsync() async {
    final path = widget.localFilePath?.trim();
    if (path == null || path.isEmpty || kIsWeb) return false;
    try {
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }

  Future<VideoPlayerController> _createControllerAsync() async {
    if (widget.controllerFactory != null) {
      return widget.controllerFactory!(_resolvedUrl, widget.localFilePath);
    }
    final options = VideoPlayerOptions(mixWithOthers: false);
    if (await _hasValidLocalFileAsync()) {
      return VideoPlayerController.file(
        File(widget.localFilePath!.trim()),
        videoPlayerOptions: options,
      );
    }
    return VideoPlayerController.networkUrl(
      Uri.parse(_resolvedUrl),
      videoPlayerOptions: options,
    );
  }

  Future<void> _initializeAndPlay() async {
    if (_isInitializing) return;

    setState(() {
      _isInitializing = true;
      _hasError = false;
      _showControls = true;
    });

    VideoPlayerController? created;
    try {
      final hasLocal = widget.controllerFactory == null
          ? await _hasValidLocalFileAsync()
          : false;
      if (!mounted) return;
      if (widget.controllerFactory == null && !hasLocal && _resolvedUrl.isEmpty) {
        setState(() {
          _isInitializing = false;
          _hasError = true;
        });
        return;
      }

      created = await _createControllerAsync();
      await created.initialize();
      if (!mounted) {
        await created.dispose();
        return;
      }
      await created.setVolume(_isMuted ? 0.0 : 1.0);
      _lastIsInitialized = created.value.isInitialized;
      _lastIsBuffering = created.value.isBuffering;
      _lastIsCompleted = _computeIsCompleted(created.value);
      _lastIsPlaying = true;
      created.addListener(_onControllerTick);
      _controller = created;
      _ActiveChatVideoRegistry.claim(_pauseFromRegistry);
      await created.play();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _hasError = false;
        _showControls = true;
      });
      _scheduleHideControls();
    } catch (_) {
      if (created != null && !identical(created, _controller)) {
        try {
          await created.dispose();
        } catch (_) {}
      }
      _disposeController();
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _hasError = true;
          _showControls = true;
        });
      }
    }
  }

  Future<void> _togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      await _initializeAndPlay();
      return;
    }
    if (ctrl.value.isPlaying) {
      _hideControlsTimer?.cancel();
      await ctrl.pause();
      if (mounted) setState(() => _showControls = true);
    } else {
      if (_computeIsCompleted(ctrl.value)) {
        await ctrl.seekTo(Duration.zero);
      }
      _ActiveChatVideoRegistry.claim(_pauseFromRegistry);
      await ctrl.play();
      if (mounted) setState(() => _showControls = true);
      _scheduleHideControls();
    }
  }

  Future<void> _toggleMute() async {
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.setVolume(nextMuted ? 0.0 : 1.0);
    }
    if (ctrl != null && ctrl.value.isPlaying) {
      _scheduleHideControls();
    }
  }

  Future<void> _openFullscreen() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    _hideControlsTimer?.cancel();
    _isFullscreenOpen = true;
    await ChatVideoFullscreenDialog.show(
      context,
      controller: ctrl,
      primaryColor: widget.primaryColor,
    );
    _isFullscreenOpen = false;
    if (!mounted) return;
    _lastIsPlaying = ctrl.value.isPlaying;
    _lastIsBuffering = ctrl.value.isBuffering;
    _lastIsCompleted = _computeIsCompleted(ctrl.value);
    setState(() {
      _isMuted = ctrl.value.volume == 0.0;
      _showControls = true;
    });
    if (ctrl.value.isPlaying) {
      _scheduleHideControls();
    }
  }

  void _onPreviewTap() {
    if (widget.onVideoTap != null) {
      widget.onVideoTap!(_resolvedUrl.isNotEmpty ? _resolvedUrl : widget.url);
      return;
    }
    unawaited(_initializeAndPlay());
  }

  @override
  Widget build(BuildContext context) {
    final maxBubbleWidth =
        widget.maxWidth ?? MediaQuery.sizeOf(context).width * 0.68;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final ctrl = _controller;
    final isReady = ctrl != null && ctrl.value.isInitialized;

    return RepaintBoundary(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxBubbleWidth,
          maxHeight: widget.maxHeight,
          minHeight: widget.minHeight,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: _hasError
              ? _buildErrorState(context, isAr)
              : isReady
                  ? _buildInlinePlayer(context, ctrl, isAr)
                  : _buildPreviewCard(context, isAr),
        ),
      ),
    );
  }

  Widget _buildPreviewCard(BuildContext context, bool isAr) {
    final resolvedThumb = _resolvedThumbnailUrl;
    final durSec = _metadataDurationSeconds;

    return GestureDetector(
      onTap: _onPreviewTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (resolvedThumb != null)
            CachedNetworkImage(
              imageUrl: resolvedThumb,
              width: double.infinity,
              height: 185,
              memCacheWidth: 720,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                height: 185,
                color: Colors.black26,
                child: const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
              errorWidget: (context, url, error) => _buildDarkBackdrop(),
            )
          else
            _buildDarkBackdrop(),

          // Play or loading center button
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.58),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: _isInitializing
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(
                    LucideIcons.play,
                    color: Colors.white,
                    size: 23,
                  ),
          ),

          // Video badge top-start
          PositionedDirectional(
            top: 8,
            start: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.video, size: 11, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    isAr ? 'فيديو' : 'Video',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Duration badge bottom-end
          if (durSec != null && durSec > 0)
            PositionedDirectional(
              bottom: 8,
              end: 8,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 10,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatVideoDuration(Duration(seconds: durSec)),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDarkBackdrop() {
    return Container(
      height: 185,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1F2029), Color(0xFF101116)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Icon(
          LucideIcons.video,
          color: Colors.white.withValues(alpha: 0.14),
          size: 56,
        ),
      ),
    );
  }

  Widget _buildInlinePlayer(
    BuildContext context,
    VideoPlayerController ctrl,
    bool isAr,
  ) {
    final val = ctrl.value;
    final rawRatio = val.aspectRatio;
    final safeRatio = (rawRatio.isFinite && rawRatio > 0)
        ? rawRatio.clamp(0.65, 1.85)
        : 16 / 9;
    final isPlaying = val.isPlaying;
    final isCompleted = _computeIsCompleted(val);
    final isBuffering = val.isBuffering;

    return ColoredBox(
      color: Colors.black,
      child: AspectRatio(
        aspectRatio: safeRatio,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _showControls = !_showControls);
            if (_showControls && isPlaying) {
              _scheduleHideControls();
            }
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Isolated hardware texture layer — never repaints when controls
              // animate or scrubber ticks.
              Positioned.fill(
                child: RepaintBoundary(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: val.size.width > 0 ? val.size.width : 320,
                      height: val.size.height > 0 ? val.size.height : 180,
                      child: VideoPlayer(ctrl),
                    ),
                  ),
                ),
              ),

              if (isBuffering)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.5),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  ),
                ),

              // Controls overlay: completely unmounted when hidden so zero
              // ValueListenableBuilder ticks fire during normal playback.
              if (_showControls) ...[
                // Top-end action pills (Mute + Fullscreen)
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ControlIconButton(
                        icon: _isMuted
                            ? LucideIcons.volumeX
                            : LucideIcons.volume2,
                        tooltip: _isMuted
                            ? (isAr ? 'تشغيل الصوت' : 'Unmute')
                            : (isAr ? 'كتم الصوت' : 'Mute'),
                        onTap: _toggleMute,
                      ),
                      if (widget.allowFullscreen) ...[
                        const SizedBox(width: 6),
                        _ControlIconButton(
                          icon: LucideIcons.maximize2,
                          tooltip: isAr ? 'ملء الشاشة' : 'Fullscreen',
                          onTap: _openFullscreen,
                        ),
                      ],
                    ],
                  ),
                ),

                // Center Play / Pause / Replay button
                if (!isBuffering)
                  Center(
                    child: GestureDetector(
                      onTap: _togglePlayPause,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.58),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.78),
                            width: 1.4,
                          ),
                        ),
                        child: Icon(
                          isCompleted
                              ? LucideIcons.rotateCcw
                              : (isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play),
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),

                // Scoped seek bar + timestamps
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _VideoProgressScrubber(
                    controller: ctrl,
                    primaryColor: widget.primaryColor,
                    compact: true,
                    onInteractionStart: () => _hideControlsTimer?.cancel(),
                    onInteractionEnd: () {
                      if (ctrl.value.isPlaying) _scheduleHideControls();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, bool isAr) {
    final canOpenExternal = _resolvedUrl.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1F2029), Color(0xFF121318)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.videoOff, color: Colors.white70, size: 28),
          const SizedBox(height: 8),
          Text(
            isAr
                ? 'تعذر تشغيل الفيديو داخل المحادثة'
                : 'Unable to play video inline',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _initializeAndPlay,
                icon: const Icon(LucideIcons.refreshCw, size: 13),
                label: Text(
                  isAr ? 'إعادة المحاولة' : 'Retry',
                  style: const TextStyle(fontSize: 11.5),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              if (canOpenExternal)
                ElevatedButton.icon(
                  onPressed: () => ExternalActionLauncher.openWebUrl(
                    _resolvedUrl,
                    context: context,
                  ),
                  icon: const Icon(LucideIcons.externalLink, size: 13),
                  label: Text(
                    isAr ? 'فتح خارجياً' : 'Open',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.primaryColor,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Scoped seek bar + elapsed/total timestamps.
///
/// Updates ONLY itself via [ValueListenableBuilder] and commits native `seekTo`
/// once on drag release (`onChangeEnd`) so dragging never stutters the decoder.
class _VideoProgressScrubber extends StatefulWidget {
  final VideoPlayerController controller;
  final Color primaryColor;
  final bool compact;
  final VoidCallback? onInteractionStart;
  final VoidCallback? onInteractionEnd;

  const _VideoProgressScrubber({
    required this.controller,
    required this.primaryColor,
    required this.compact,
    this.onInteractionStart,
    this.onInteractionEnd,
  });

  @override
  State<_VideoProgressScrubber> createState() => _VideoProgressScrubberState();
}

class _VideoProgressScrubberState extends State<_VideoProgressScrubber> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: widget.compact
          ? const EdgeInsets.fromLTRB(8, 14, 8, 6)
          : const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
          ],
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: widget.controller,
          builder: (context, val, _) {
            final durationMs = val.duration.inMilliseconds.clamp(1, 360000000);
            final displayMs = (_dragMs ?? val.position.inMilliseconds.toDouble())
                .clamp(0.0, durationMs.toDouble());
            final displayDuration = Duration(milliseconds: displayMs.round());

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: widget.compact ? 2.5 : 3.5,
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: widget.compact ? 5.5 : 7.0,
                    ),
                    overlayShape: RoundSliderOverlayShape(
                      overlayRadius: widget.compact ? 11.0 : 14.0,
                    ),
                    activeTrackColor: widget.primaryColor,
                    inactiveTrackColor: Colors.white30,
                    thumbColor: Colors.white,
                  ),
                  child: Slider(
                    value: displayMs,
                    min: 0.0,
                    max: durationMs.toDouble(),
                    onChangeStart: (ms) {
                      widget.onInteractionStart?.call();
                      setState(() => _dragMs = ms);
                    },
                    onChanged: (ms) {
                      setState(() => _dragMs = ms);
                    },
                    onChangeEnd: (ms) {
                      setState(() => _dragMs = null);
                      unawaited(
                        widget.controller.seekTo(
                          Duration(milliseconds: ms.round()),
                        ),
                      );
                      widget.onInteractionEnd?.call();
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.compact ? 4 : 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatVideoDuration(displayDuration),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: widget.compact ? 10 : 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        _formatVideoDuration(val.duration),
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: widget.compact ? 10 : 12,
                          fontWeight: FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ControlIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ControlIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.56),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Fullscreen modal video player that reuses an active [VideoPlayerController]
/// seamlessly with zero re-buffering.
class ChatVideoFullscreenDialog extends StatefulWidget {
  final VideoPlayerController controller;
  final Color primaryColor;

  const ChatVideoFullscreenDialog({
    super.key,
    required this.controller,
    required this.primaryColor,
  });

  static Future<void> show(
    BuildContext context, {
    required VideoPlayerController controller,
    required Color primaryColor,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ChatVideoFullscreenDialog(
          controller: controller,
          primaryColor: primaryColor,
        ),
      ),
    );
  }

  @override
  State<ChatVideoFullscreenDialog> createState() =>
      _ChatVideoFullscreenDialogState();
}

class _ChatVideoFullscreenDialogState extends State<ChatVideoFullscreenDialog> {
  bool _showControls = true;
  Timer? _hideTimer;

  bool _lastIsPlaying = false;
  bool _lastIsBuffering = false;
  bool _lastIsCompleted = false;
  bool _lastIsMuted = false;

  bool _computeIsCompleted(VideoPlayerValue val) {
    return val.isCompleted ||
        (val.duration > Duration.zero && val.position >= val.duration);
  }

  @override
  void initState() {
    super.initState();
    final val = widget.controller.value;
    _lastIsPlaying = val.isPlaying;
    _lastIsBuffering = val.isBuffering;
    _lastIsCompleted = _computeIsCompleted(val);
    _lastIsMuted = val.volume == 0.0;
    widget.controller.addListener(_onTick);
    if (val.isPlaying) {
      _scheduleHide();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.controller.removeListener(_onTick);
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    final val = widget.controller.value;
    final completed = _computeIsCompleted(val);
    final muted = val.volume == 0.0;
    final changed = val.isPlaying != _lastIsPlaying ||
        val.isBuffering != _lastIsBuffering ||
        completed != _lastIsCompleted ||
        muted != _lastIsMuted;
    if (!changed) return;

    _lastIsPlaying = val.isPlaying;
    _lastIsBuffering = val.isBuffering;
    _lastIsCompleted = completed;
    _lastIsMuted = muted;

    if (completed && !_showControls) {
      _hideTimer?.cancel();
      setState(() => _showControls = true);
      return;
    }
    setState(() {});
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted && widget.controller.value.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<void> _seekBy(Duration delta) async {
    final val = widget.controller.value;
    final targetMs = (val.position + delta)
        .inMilliseconds
        .clamp(0, val.duration.inMilliseconds);
    await widget.controller.seekTo(Duration(milliseconds: targetMs));
    if (val.isPlaying) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final val = widget.controller.value;
    if (val.isPlaying) {
      _hideTimer?.cancel();
      await widget.controller.pause();
      if (mounted) setState(() => _showControls = true);
    } else {
      if (_computeIsCompleted(val)) {
        await widget.controller.seekTo(Duration.zero);
      }
      await widget.controller.play();
      if (mounted) setState(() => _showControls = true);
      _scheduleHide();
    }
  }

  Future<void> _toggleMute() async {
    final isMuted = widget.controller.value.volume == 0.0;
    await widget.controller.setVolume(isMuted ? 1.0 : 0.0);
    if (widget.controller.value.isPlaying) _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final val = widget.controller.value;
    final aspect = (val.aspectRatio.isFinite && val.aspectRatio > 0)
        ? val.aspectRatio
        : 16 / 9;
    final isPlaying = val.isPlaying;
    final isCompleted = _computeIsCompleted(val);
    final isMuted = val.volume == 0.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _showControls = !_showControls);
            if (_showControls && isPlaying) _scheduleHide();
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: RepaintBoundary(
                  child: AspectRatio(
                    aspectRatio: aspect,
                    child: VideoPlayer(widget.controller),
                  ),
                ),
              ),

              if (val.isBuffering)
                const CircularProgressIndicator(color: Colors.white),

              if (_showControls) ...[
                // Top bar
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _ControlIconButton(
                        icon: LucideIcons.x,
                        tooltip: isAr ? 'إغلاق' : 'Close',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      _ControlIconButton(
                        icon: isMuted
                            ? LucideIcons.volumeX
                            : LucideIcons.volume2,
                        tooltip: isMuted
                            ? (isAr ? 'تشغيل الصوت' : 'Unmute')
                            : (isAr ? 'كتم الصوت' : 'Mute'),
                        onTap: _toggleMute,
                      ),
                    ],
                  ),
                ),

                // Center transport controls
                if (!val.isBuffering)
                  Center(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ControlIconButton(
                            icon: LucideIcons.rotateCcw,
                            tooltip: '-10s',
                            onTap: () => _seekBy(const Duration(seconds: -10)),
                          ),
                          const SizedBox(width: 24),
                          GestureDetector(
                            onTap: _togglePlay,
                            child: Container(
                              width: 62,
                              height: 62,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.6),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  width: 1.8,
                                ),
                              ),
                              child: Icon(
                                isCompleted
                                    ? LucideIcons.rotateCcw
                                    : (isPlaying
                                        ? LucideIcons.pause
                                        : LucideIcons.play),
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          _ControlIconButton(
                            icon: LucideIcons.rotateCw,
                            tooltip: '+10s',
                            onTap: () => _seekBy(const Duration(seconds: 10)),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Bottom seek bar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _VideoProgressScrubber(
                    controller: widget.controller,
                    primaryColor: widget.primaryColor,
                    compact: false,
                    onInteractionStart: () => _hideTimer?.cancel(),
                    onInteractionEnd: () {
                      if (widget.controller.value.isPlaying) _scheduleHide();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
