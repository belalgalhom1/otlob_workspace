import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    return ColoredBox(
      key: ValueKey('fake-video-texture-${options.playerId}'),
      color: Colors.blueGrey.shade900,
    );
  }
}

class _FakeVideoPlayerController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  final bool shouldFailInit;
  final String resolvedUrl;
  int playCalls = 0;
  int pauseCalls = 0;
  int seekCalls = 0;
  int disposeCalls = 0;
  Duration? lastSeek;
  double lastVolume = 1.0;

  _FakeVideoPlayerController({
    required this.resolvedUrl,
    this.shouldFailInit = false,
  }) : super(const VideoPlayerValue(duration: Duration.zero));

  @override
  int get playerId => hashCode;

  @override
  Future<void> initialize() async {
    if (shouldFailInit) {
      throw Exception('Simulated video codec error');
    }
    value = const VideoPlayerValue(
      duration: Duration(seconds: 24),
      size: Size(640, 360),
      isInitialized: true,
    );
  }

  @override
  Future<void> play() async {
    playCalls++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekCalls++;
    lastSeek = position;
    value = value.copyWith(position: position);
  }

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    VideoPlayerPlatform.instance = _FakeVideoPlayerPlatform();
  });

  group('ChatVideoPlayerWidget & VideoPreviewWidget', () {
    testWidgets(
      'resolves relative URL, plays inline on tap, toggles pause/mute, and opens fullscreen cleanly',
      (tester) async {
        _FakeVideoPlayerController? created;
        String? capturedUrl;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: VideoPreviewWidget(
                  url: '/media/chat/videos/clip.mp4',
                  isMe: true,
                  primaryColor: AppColors.primary,
                  metadata: const {'durationSeconds': 24},
                  formatImageUrl: (raw) => 'https://api.otlob-egy.online$raw',
                  controllerFactory: (resolvedUrl, _) {
                    capturedUrl = resolvedUrl;
                    created = _FakeVideoPlayerController(
                      resolvedUrl: resolvedUrl,
                    );
                    return created!;
                  },
                ),
              ),
            ),
          ),
        );

        // Idle preview shows play button & formatted duration badge.
        expect(find.byIcon(LucideIcons.play), findsOneWidget);
        expect(find.text('00:24'), findsOneWidget);

        // Tap to play inline right inside the chat bubble.
        await tester.tap(find.byIcon(LucideIcons.play));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(capturedUrl, 'https://api.otlob-egy.online/media/chat/videos/clip.mp4');
        expect(created, isNotNull);
        expect(created!.playCalls, 1);
        expect(created!.value.isPlaying, isTrue);
        expect(find.byType(VideoPlayer), findsOneWidget);
        expect(find.byIcon(LucideIcons.pause), findsOneWidget);

        // Toggle mute.
        await tester.tap(find.byIcon(LucideIcons.volume2));
        await tester.pump();
        expect(created!.lastVolume, 0.0);
        expect(find.byIcon(LucideIcons.volumeX), findsOneWidget);

        // Toggle pause.
        await tester.tap(find.byIcon(LucideIcons.pause));
        await tester.pump();
        expect(created!.pauseCalls, 1);
        expect(find.byIcon(LucideIcons.play), findsOneWidget);

        // Open fullscreen viewer using the same initialized controller.
        await tester.tap(find.byIcon(LucideIcons.maximize2));
        await tester.pumpAndSettle();
        expect(find.byType(ChatVideoFullscreenDialog), findsOneWidget);
        expect(find.byIcon(LucideIcons.x), findsOneWidget);

        // Close fullscreen viewer.
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();
        expect(find.byType(ChatVideoFullscreenDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pauses previously playing video bubble when a second chat video starts',
      (tester) async {
        final controllers = <_FakeVideoPlayerController>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VideoPreviewWidget(
                    url: 'https://example.com/v1.mp4',
                    isMe: true,
                    primaryColor: AppColors.primary,
                    controllerFactory: (u, _) {
                      final c = _FakeVideoPlayerController(resolvedUrl: u);
                      controllers.add(c);
                      return c;
                    },
                  ),
                  const SizedBox(height: 12),
                  VideoPreviewWidget(
                    url: 'https://example.com/v2.mp4',
                    isMe: false,
                    primaryColor: AppColors.primary,
                    controllerFactory: (u, _) {
                      final c = _FakeVideoPlayerController(resolvedUrl: u);
                      controllers.add(c);
                      return c;
                    },
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(LucideIcons.play).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(controllers, hasLength(1));
        expect(controllers[0].value.isPlaying, isTrue);

        await tester.tap(find.byIcon(LucideIcons.play).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(controllers, hasLength(2));
        expect(controllers[0].value.isPlaying, isFalse);
        expect(controllers[1].value.isPlaying, isTrue);

        // Advance past auto-hide timer before teardown to leave no pending timers.
        await tester.pump(const Duration(seconds: 3));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows localized Arabic fallback with retry and external open when initialization fails',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Localizations.override(
                context: context,
                locale: const Locale('ar'),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: Center(
                      child: VideoPreviewWidget(
                        url: '/media/chat/videos/broken.mp4',
                        isMe: false,
                        primaryColor: AppColors.primary,
                        formatImageUrl: (raw) =>
                            'https://api.otlob-egy.online$raw',
                        controllerFactory: (u, _) => _FakeVideoPlayerController(
                          resolvedUrl: u,
                          shouldFailInit: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(LucideIcons.play));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('تعذر تشغيل الفيديو داخل المحادثة'), findsOneWidget);
        expect(find.text('إعادة المحاولة'), findsOneWidget);
        expect(find.text('فتح خارجياً'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'commits native seekTo once on scrub end and pauses automatically when app is backgrounded',
      (tester) async {
        _FakeVideoPlayerController? created;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: VideoPreviewWidget(
                  url: 'https://example.com/smooth.mp4',
                  isMe: true,
                  primaryColor: AppColors.primary,
                  controllerFactory: (u, _) {
                    created = _FakeVideoPlayerController(resolvedUrl: u);
                    return created!;
                  },
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(LucideIcons.play));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(created!.value.isPlaying, isTrue);

        // Drag the slider smoothly across the track: seekTo must fire ONLY on release.
        final sliderFinder = find.byType(Slider);
        expect(sliderFinder, findsOneWidget);
        final sliderRect = tester.getRect(sliderFinder);
        final gesture = await tester.startGesture(
          Offset(sliderRect.left + 12, sliderRect.center.dy),
        );
        await tester.pump();
        await gesture.moveTo(Offset(sliderRect.center.dx, sliderRect.center.dy));
        await tester.pump();
        await gesture.moveTo(Offset(sliderRect.right - 16, sliderRect.center.dy));
        await tester.pump();
        expect(created!.seekCalls, 0);

        await gesture.up();
        await tester.pump();
        expect(created!.seekCalls, 1);
        expect(created!.lastSeek, isNotNull);
        expect(created!.lastSeek!.inSeconds, greaterThan(10));

        // High-frequency position ticks after controls hide leave player smooth.
        await tester.pump(const Duration(seconds: 3));
        expect(find.byType(Slider), findsNothing);
        for (int s = 1; s <= 5; s++) {
          created!.value = created!.value.copyWith(
            position: Duration(seconds: s),
          );
        }
        await tester.pump();

        // App moves to background -> video pauses automatically.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(created!.value.isPlaying, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
