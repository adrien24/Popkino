// FORK: touche-menu-sous-titres — Menu key opens, focuses and closes the audio & subtitles sheet

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/fork/menu_tracks/key_interceptor.dart';
import 'package:plezy/fork/menu_tracks/menu_track_sheet.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/focusable_list_tile.dart';
import 'package:plezy/widgets/overlay_sheet.dart';
import 'package:plezy/widgets/video_controls/models/track_controls_state.dart';
import 'package:plezy/widgets/video_controls/sheets/subtitle_search_sheet.dart';
import 'package:plezy/widgets/video_controls/sheets/track_sheet.dart';

import '../../test_helpers/theme.dart';

const _audioTracks = [AudioTrack(id: 'a1', language: 'deu'), AudioTrack(id: 'a2', language: 'ita')];

const _subtitleTracks = [
  SubtitleTrack(id: 's1', language: 'eng'),
  SubtitleTrack(id: 's2', language: 'swe'),
  SubtitleTrack(id: 's3', language: 'fra'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Harness h;

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    TvDetectionService.debugSetAppleTVOverride(null);
    await TvDetectionService.getInstance(forceTv: true);
    TvDetectionService.setForceTVSync(true);
    h = _Harness();
  });

  tearDown(() {
    h.dispose();
    ForkKeyInterceptor.debugReset();
    TvDetectionService.setForceTVSync(false);
  });

  group('open', () {
    testWidgets('focuses the playing subtitle row', (tester) async {
      h.player = _FakePlayer(
        tracks: const Tracks(audio: _audioTracks, subtitle: _subtitleTracks),
        track: const TrackSelection(
          audio: AudioTrack(id: 'a1', language: 'deu'),
          subtitle: SubtitleTrack(id: 's2'),
        ),
      );
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsOneWidget);
      expect(_focusedRow(), (label: 'Swedish', selected: true));
      expect(h.surfaceKeys, isEmpty);
    });

    testWidgets('focuses Off when no subtitle is active', (tester) async {
      h.player = _FakePlayer(
        tracks: const Tracks(audio: _audioTracks, subtitle: _subtitleTracks),
        track: const TrackSelection(
          audio: AudioTrack(id: 'a1', language: 'deu'),
          subtitle: SubtitleTrack.off,
        ),
      );
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(_focusedRow(), (label: 'Off', selected: true));
    });

    testWidgets('audio only focuses the playing audio track', (tester) async {
      h.player = _FakePlayer(
        tracks: const Tracks(audio: _audioTracks),
        track: const TrackSelection(
          audio: AudioTrack(id: 'a2', language: 'ita'),
          subtitle: SubtitleTrack.off,
        ),
      );
      h.state = const TrackControlsState(subtitleSearchSupported: false);
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(_focusedRow(), (label: 'Italian', selected: true));
    });

    testWidgets('focuses a selected track far down a long list', (tester) async {
      final many = [for (var i = 0; i < 30; i++) SubtitleTrack(id: 's$i', title: 'Track number $i')];
      h.player = _FakePlayer(
        tracks: Tracks(audio: _audioTracks, subtitle: many),
        track: TrackSelection(
          audio: const AudioTrack(id: 'a1', language: 'deu'),
          subtitle: many[27],
        ),
      );
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      final row = _focusedRow();
      expect(row.selected, isTrue);
      expect(row.label, contains('27'));
    });
  });

  group('close', () {
    testWidgets('Menu on a subtitle row closes without setting a secondary subtitle', (tester) async {
      h.player = _FakePlayer(
        supportsSecondarySubtitles: true,
        tracks: const Tracks(audio: _audioTracks, subtitle: _subtitleTracks),
        track: const TrackSelection(
          audio: AudioTrack(id: 'a1', language: 'deu'),
          subtitle: SubtitleTrack(id: 's2'),
          secondarySubtitle: SubtitleTrack(id: 's3'),
        ),
      );
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(_focusedRow().label, 'Swedish');

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.player.secondarySelections, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byType(TrackSheet), findsOneWidget);
      expect(h.player.secondarySelections, isEmpty);
    });

    testWidgets('closes a sheet opened without the Menu key (icon path)', (tester) async {
      await h.pump(tester);
      unawaited(
        OverlaySheetController.of(h.hostContext).show<void>(
          builder: (_) => TrackSheet(player: h.player, trackControlsState: h.state),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TrackSheet), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);

      // A second icon-opened sheet must close with Menu as well.
      unawaited(
        OverlaySheetController.of(h.hostContext).show<void>(
          builder: (_) => TrackSheet(player: h.player, trackControlsState: h.state),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byType(TrackSheet), findsNothing);
    });

    testWidgets('visible chrome: focus returns to the button that had it', (tester) async {
      h.controlsVisible = true;
      await h.pump(tester);
      h.buttonNode.requestFocus();
      await tester.pump();
      expect(h.buttonNode.hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byType(TrackSheet), findsOneWidget);
      expect(h.buttonNode.hasPrimaryFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.buttonNode.hasPrimaryFocus, isTrue);
      expect(h.surfaceClaims, 0);
      expect(h.opened, 1);
      expect(h.closed, 1);
    });

    testWidgets('hidden chrome: the player surface focus is claimed', (tester) async {
      h.controlsVisible = false;
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.surfaceClaims, 1);
    });
  });

  group('swallow', () {
    testWidgets('another sheet is open: nothing changes and the focused widget never sees the key', (tester) async {
      await h.pump(tester);
      final received = <KeyEvent>[];
      final node = FocusNode(debugLabel: 'other-sheet-button');
      addTearDown(node.dispose);
      unawaited(
        OverlaySheetController.of(h.hostContext).show<void>(
          builder: (_) => Focus(
            focusNode: node,
            onKeyEvent: (_, event) {
              received.add(event);
              return KeyEventResult.handled;
            },
            child: const SizedBox(width: 200, height: 100, child: Text('Other sheet')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      node.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.text('Other sheet'), findsOneWidget);
      expect(find.byType(TrackSheet), findsNothing);
      expect(node.hasPrimaryFocus, isTrue);
      expect(received, isEmpty);
    });

    testWidgets('content strip visible', (tester) async {
      h.contentStripVisible = true;
      await h.pump(tester);
      final before = FocusManager.instance.primaryFocus;

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(before));
      expect(h.surfaceKeys, isEmpty);
    });

    testWidgets('prompt open', (tester) async {
      h.promptOpen = true;
      await h.pump(tester);
      final before = FocusManager.instance.primaryFocus;

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(before));
      expect(h.surfaceKeys, isEmpty);
    });
  });

  group('subtitle search page', () {
    Future<void> openSearch(WidgetTester tester) async {
      h.state = const TrackControlsState(ratingKey: '123', serverId: 'plex-server', subtitleSearchSupported: true);
      await h.pump(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search Subtitles'));
      await tester.pumpAndSettle();
      expect(find.byType(SubtitleSearchSheet), findsOneWidget);
    }

    testWidgets('Menu closes the whole sheet from the sub-page', (tester) async {
      await openSearch(tester);
      expect(
        FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<SubtitleSearchSheet>(),
        isNotNull,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(SubtitleSearchSheet), findsNothing);
      expect(find.byType(TrackSheet), findsNothing);
      expect(OverlaySheetController.of(h.hostContext).isOpen, isFalse);
    });

    testWidgets('Menu while the on-screen keyboard is up lets the key through and keeps the sheet', (tester) async {
      await openSearch(tester);
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(SubtitleSearchSheet), findsOneWidget);
      expect(OverlaySheetController.of(h.hostContext).isOpen, isTrue);
    });
  });

  group('text input', () {
    testWidgets('Menu with a text field focused passes and the sheet stays open', (tester) async {
      await h.pump(tester);
      final received = <KeyEvent>[];
      unawaited(
        OverlaySheetController.of(h.hostContext).show<void>(
          builder: (_) => Focus(
            onKeyEvent: (_, event) {
              received.add(event);
              return KeyEventResult.handled;
            },
            child: const SizedBox(width: 300, height: 100, child: TextField(autofocus: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.context?.findAncestorWidgetOfExactType<EditableText>(), isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, same(focused));
      expect(received, isNotEmpty);
    });
  });

  group('outside the TV player', () {
    testWidgets('not a TV: the key reaches the focused widget and no sheet opens', (tester) async {
      TvDetectionService.setForceTVSync(false);
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.surfaceKeys, isNotEmpty);
    });

    testWidgets('inactive host (route not current): the key passes', (tester) async {
      h.active = false;
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.surfaceKeys, isNotEmpty);
    });

    testWidgets('other keys are untouched', (tester) async {
      await h.pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.surfaceKeys, isNotEmpty);
    });

    testWidgets('detaching restores the upstream behaviour', (tester) async {
      await h.pump(tester);
      h.detach();

      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();

      expect(find.byType(TrackSheet), findsNothing);
      expect(h.surfaceKeys, isNotEmpty);
    });
  });
}

/// Label and selected flag of the list row that holds the primary focus.
({String? label, bool selected}) _focusedRow() {
  final tile = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<FocusableListTile>();
  final title = tile?.title;
  return (label: title is Text ? title.data : null, selected: tile?.selected ?? false);
}

class _Harness {
  _FakePlayer player = _FakePlayer(
    tracks: const Tracks(audio: _audioTracks, subtitle: _subtitleTracks),
    track: const TrackSelection(
      audio: AudioTrack(id: 'a1', language: 'deu'),
      subtitle: SubtitleTrack(id: 's1'),
    ),
  );
  TrackControlsState state = const TrackControlsState(subtitleSearchSupported: false);
  bool controlsVisible = false;
  bool contentStripVisible = false;
  bool promptOpen = false;
  bool active = true;

  int opened = 0;
  int closed = 0;
  int surfaceClaims = 0;
  final surfaceKeys = <KeyEvent>[];
  final surfaceNode = FocusNode(debugLabel: 'surface');
  final buttonNode = FocusNode(debugLabel: 'button');
  late BuildContext hostContext;
  VoidCallback? _remove;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: ThemeData(extensions: const [testMonoTokens]),
          home: OverlaySheetHost(
            child: Builder(
              builder: (context) {
                hostContext = context;
                return Scaffold(
                  body: Focus(
                    focusNode: surfaceNode,
                    autofocus: true,
                    onKeyEvent: (_, event) {
                      surfaceKeys.add(event);
                      return KeyEventResult.handled;
                    },
                    child: Focus(focusNode: buttonNode, child: const SizedBox.expand()),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    _remove = ForkMenuTrackSheet.attach(
      ForkMenuTrackSheetHost(
        context: () => hostContext,
        isActive: () => active && hostContext.mounted && ModalRoute.of(hostContext)?.isCurrent == true,
        player: () => player,
        trackControlsState: () => state,
        controlsVisible: () => controlsVisible,
        contentStripVisible: () => contentStripVisible,
        promptOpen: () => promptOpen,
        onSheetOpened: () => opened++,
        onSheetClosed: () => closed++,
        claimSurfaceFocus: () {
          surfaceClaims++;
          surfaceNode.requestFocus();
        },
      ),
    );
    await tester.pump();
    surfaceNode.requestFocus();
    await tester.pump();
  }

  void detach() => _remove?.call();

  void dispose() {
    _remove?.call();
    surfaceNode.dispose();
    buttonNode.dispose();
  }
}

class _FakePlayer implements Player {
  _FakePlayer({required Tracks tracks, required TrackSelection track, this.supportsSecondarySubtitles = false})
    : _state = PlayerState(tracks: tracks, track: track),
      _streams = PlayerStreams(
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

  final PlayerState _state;
  final PlayerStreams _streams;
  final secondarySelections = <SubtitleTrack>[];

  @override
  final bool supportsSecondarySubtitles;

  @override
  PlayerState get state => _state;

  @override
  PlayerStreams get streams => _streams;

  @override
  Future<void> selectSecondarySubtitleTrack(SubtitleTrack track) async {
    secondarySelections.add(track);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
