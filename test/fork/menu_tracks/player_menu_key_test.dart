// FORK: touche-menu-sous-titres — Menu key end to end on the real player controls

import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:plezy/database/app_database.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/fork/menu_tracks/key_interceptor.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/providers/playback_state_provider.dart';
import 'package:plezy/services/keyboard_shortcuts_service.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/services/video_volume_controller.dart';
import 'package:plezy/utils/key_event_simulator.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/watch_together/providers/watch_together_provider.dart';
import 'package:plezy/widgets/overlay_sheet.dart';
import 'package:plezy/widgets/video_controls/player_chrome_controller.dart';
import 'package:plezy/widgets/video_controls/sheets/track_sheet.dart';
import 'package:plezy/widgets/video_controls/video_controls.dart';
import 'package:plezy/widgets/video_controls/widgets/player_toast_indicator.dart';

import '../../test_helpers/media_items.dart';
import '../../test_helpers/prefs.dart';
import '../../test_helpers/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Player player;
  late PlayerChromeController chrome;
  late PlayerToastController toast;
  late VideoVolumeController volume;
  late PlaybackStateProvider playbackState;
  late WatchTogetherProvider watchTogether;
  late AppDatabase database;
  late ValueNotifier<bool> hasFirstFrame;
  late SettingsService settings;
  late FocusNode screenFocusNode;
  var screenBackKeyDowns = 0;

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await initializeDateFormatting('en');
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    settings = await SettingsService.getInstance();
    final shortcuts = await KeyboardShortcutsService.getInstance();
    addTearDown(shortcuts.dispose);

    TvDetectionService.debugSetAppleTVOverride(null);
    await TvDetectionService.getInstance(forceTv: true);
    TvDetectionService.setForceTVSync(true);
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    await settings.write(SettingsService.videoPlayerNavigationEnabled, true);

    database = AppDatabase.forTesting(NativeDatabase.memory());
    player = _Player();
    chrome = PlayerChromeController(initiallyVisible: false);
    toast = PlayerToastController();
    volume = VideoVolumeController(player: player, settings: settings, initialVolume: 100);
    playbackState = PlaybackStateProvider();
    watchTogether = WatchTogetherProvider();
    hasFirstFrame = ValueNotifier<bool>(true);
    screenFocusNode = FocusNode(debugLabel: 'VideoPlayerScreen');
    screenBackKeyDowns = 0;
  });

  tearDown(() async {
    ForkKeyInterceptor.debugReset();
    TvDetectionService.debugSetAppleTVOverride(null);
    TvDetectionService.setForceTVSync(false);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    hasFirstFrame.dispose();
    screenFocusNode.dispose();
    volume.dispose();
    playbackState.dispose();
    watchTogether.dispose();
    chrome.dispose();
    toast.dispose();
    await database.close();
  });

  Widget shell(Widget child) => InputModeTracker(
    child: MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        ChangeNotifierProvider<PlaybackStateProvider>.value(value: playbackState),
        ChangeNotifierProvider<WatchTogetherProvider>.value(value: watchTogether),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [testMonoTokens]),
        home: OverlaySheetHost(
          child: Scaffold(
            body: SizedBox(
              width: 1280,
              height: 720,
              child: Focus(
                focusNode: screenFocusNode,
                autofocus: true,
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent && (event.logicalKey == LogicalKeyboardKey.gameButtonB)) {
                    screenBackKeyDowns++;
                  }
                  return KeyEventResult.ignored;
                },
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget controls() => PlexVideoControls(
    player: player,
    volumeController: volume,
    metadata: testMediaItem(id: 'menu-key'),
    toastController: toast,
    chromeController: chrome,
    hasFirstFrame: hasFirstFrame,
    canNavigateMediaItems: false,
    canControl: true,
    onPlayPauseRequested: (_) async {},
  );

  Future<void> pumpPlayer(WidgetTester tester) async {
    await tester.pumpWidget(shell(const SizedBox.expand()));
    await tester.pump();
    await tester.pumpWidget(shell(controls()));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(key);
    await tester.pump();
    await tester.sendKeyUpEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> simulate(WidgetTester tester, LogicalKeyboardKey key) async {
    simulateKeyPress(key);
    await tester.pumpAndSettle();
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  void playerTest(String description, Future<void> Function(WidgetTester tester) body) {
    testWidgets(description, (tester) async {
      await pumpPlayer(tester);
      await body(tester);
      chrome.cancelAutoHide();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  playerTest('Menu with the chrome hidden opens the sheet, Back closes it and leaves the chrome hidden', (
    tester,
  ) async {
    expect(chrome.controlsVisible, isFalse);

    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(find.byType(TrackSheet), findsOneWidget);

    await press(tester, LogicalKeyboardKey.gameButtonB);
    expect(find.byType(TrackSheet), findsNothing);
    expect(chrome.controlsVisible, isFalse);
    expect(screenBackKeyDowns, 0, reason: 'the sheet answered Back: the video is not left');
    expect(focusLabel(), 'PlayerSurface');
  });

  playerTest('Menu on Play/Pause opens the sheet and a second Menu gives Play/Pause its focus back', (tester) async {
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focusLabel(), 'PlayPause', reason: 'precondition');

    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(find.byType(TrackSheet), findsOneWidget);

    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(find.byType(TrackSheet), findsNothing);
    expect(focusLabel(), 'PlayPause');
  });

  playerTest('a simulated Menu key opens the sheet', (tester) async {
    await simulate(tester, LogicalKeyboardKey.contextMenu);
    expect(find.byType(TrackSheet), findsOneWidget);
  });

  playerTest('a simulated gamepad X opens the sheet', (tester) async {
    await simulate(tester, LogicalKeyboardKey.gameButtonX);
    expect(find.byType(TrackSheet), findsOneWidget);
  });

  playerTest('X closing the sheet from a row (release dropped by the simulator) does not block the next X', (
    tester,
  ) async {
    await simulate(tester, LogicalKeyboardKey.gameButtonX);
    expect(find.byType(TrackSheet), findsOneWidget);

    await simulate(tester, LogicalKeyboardKey.gameButtonX);
    expect(find.byType(TrackSheet), findsNothing);

    await simulate(tester, LogicalKeyboardKey.gameButtonX);
    expect(find.byType(TrackSheet), findsOneWidget, reason: 'a stale held key must not eat the next press');
  });
}

class _Player implements Player {
  final PlayerState _state = PlayerState(
    playing: true,
    position: const Duration(minutes: 5),
    duration: const Duration(minutes: 45),
    seekable: true,
    tracks: const Tracks(
      audio: [
        AudioTrack(id: 'a1', language: 'deu'),
        AudioTrack(id: 'a2', language: 'ita'),
      ],
      subtitle: [
        SubtitleTrack(id: 's1', language: 'eng'),
        SubtitleTrack(id: 's2', language: 'swe'),
      ],
    ),
    track: const TrackSelection(
      audio: AudioTrack(id: 'a1', language: 'deu'),
      subtitle: SubtitleTrack(id: 's2', language: 'swe'),
    ),
  );

  @override
  String get playerType => 'mpv';

  @override
  bool get supportsSecondarySubtitles => false;

  @override
  PlayerState get state => _state;

  @override
  Future<void> pause() async {}

  @override
  PlayerStreams get streams => PlayerStreams(
    playing: const Stream<bool>.empty(),
    completed: const Stream<bool>.empty(),
    buffering: const Stream<bool>.empty(),
    position: const Stream<Duration>.empty(),
    duration: const Stream<Duration>.empty(),
    seekable: const Stream<bool>.empty(),
    buffer: const Stream<Duration>.empty(),
    volume: const Stream<double>.empty(),
    rate: const Stream<double>.empty(),
    tracks: const Stream<Tracks>.empty(),
    track: const Stream<TrackSelection>.empty(),
    log: const Stream<PlayerLog>.empty(),
    error: const Stream<PlayerError>.empty(),
    audioDevice: const Stream<AudioDevice>.empty(),
    audioDevices: const Stream<List<AudioDevice>>.empty(),
    bufferRanges: const Stream<List<BufferRange>>.empty(),
    playbackRestart: const Stream<void>.empty(),
    backendSwitched: const Stream<void>.empty(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
