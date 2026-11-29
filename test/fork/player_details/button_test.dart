// FORK: fiche-depuis-lecture — detail button in the player's icon group

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:plezy/fork/player_details/player_details_binding.dart';
import 'package:plezy/fork/player_details/player_details_button.dart';
import 'package:plezy/fork/player_details/route_history.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/watch_together/providers/watch_together_provider.dart';
import 'package:plezy/widgets/video_controls/models/track_controls_state.dart';
import 'package:plezy/widgets/video_controls/video_control_button.dart';
import 'package:plezy/widgets/video_controls/widgets/track_chapter_controls.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/theme.dart';

const _episode = MediaItem.plex(
  id: 'e1',
  kind: MediaKind.episode,
  title: 'Ep',
  serverId: 's1',
  grandparentId: 'show1',
  parentId: 'season1',
);
const _movie = MediaItem.plex(id: 'm1', kind: MediaKind.movie, title: 'Movie', serverId: 's1');
const _clip = MediaItem.plex(id: 'c1', kind: MediaKind.clip, title: 'Clip', serverId: 's1');

class _InSessionWatchTogether extends WatchTogetherProvider {
  @override
  bool get isInSession => true;
}

class _FakePlayer implements Player {
  @override
  String get playerType => 'mpv';

  @override
  PlayerState get state => PlayerState();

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  LocaleSettings.setLocaleSync(AppLocale.en);

  late _FakePlayer player;
  late ForkRouteHistory history;
  late List<FocusNode> nodes;
  late int exitCalls;
  late Map<String, int> nav;

  setUp(() {
    TvDetectionService.debugSetAppleTVOverride(false);
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    player = _FakePlayer();
    history = ForkRouteHistory();
    nodes = List.generate(9, (i) => FocusNode(debugLabel: 'TrackControl$i'));
    exitCalls = 0;
    nav = {'left': 0, 'up': 0, 'down': 0};
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
    for (final n in nodes) {
      n.dispose();
    }
  });

  void bind(MediaItem item, {bool isLive = false}) {
    ForkPlayerDetails.bind(
      player,
      ForkPlayerDetails(
        metadata: item,
        isLive: isLive,
        isOffline: false,
        beginExit: () {
          exitCalls++;
          return null;
        },
      ),
    );
  }

  Widget controls({bool withNodes = false}) => TrackChapterControls(
    player: player,
    chapters: const [],
    chaptersLoaded: true,
    trackControlsState: const TrackControlsState(),
    focusNodes: withNodes ? nodes : null,
    onNavigateLeft: () => nav['left'] = nav['left']! + 1,
    onNavigateUp: () => nav['up'] = nav['up']! + 1,
    onNavigateDown: () => nav['down'] = nav['down']! + 1,
  );

  /// Pumps a navigator holding a home route, optionally a tagged detail page,
  /// then the player route with the real controls. [playerFirst] makes the
  /// player the first route.
  Future<void> pumpPlayer(
    WidgetTester tester, {
    bool detailBelow = false,
    bool playerFirst = false,
    bool inSession = false,
    bool withNodes = false,
  }) async {
    final navKey = GlobalKey<NavigatorState>();
    final playerRoute = MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: Center(child: controls(withNodes: withNodes)),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        navigatorObservers: [history],
        theme: ThemeData(extensions: const [testMonoTokens]),
        builder: (context, child) => inSession
            ? ChangeNotifierProvider<WatchTogetherProvider>.value(value: _InSessionWatchTogether(), child: child)
            : child!,
        onGenerateRoute: (settings) =>
            playerFirst ? playerRoute : MaterialPageRoute<void>(builder: (_) => const Text('home')),
      ),
    );
    if (playerFirst) return;
    if (detailBelow) {
      final detail = MaterialPageRoute<void>(builder: (_) => const Text('detail'));
      forkTagDetailRoute(
        detail,
        const ForkDetailTag(key: 's1:show1', kind: MediaKind.show, isOffline: false, isCatalog: false),
      );
      unawaited(navKey.currentState!.push(detail));
      await tester.pumpAndSettle();
    }
    unawaited(navKey.currentState!.push(playerRoute));
    await tester.pumpAndSettle();
  }

  Finder detailButton() => find.byWidgetPredicate((w) => w is VideoControlButton && w.icon == Symbols.info_rounded);

  List<Widget> rowChildren(WidgetTester tester) => tester
      .widget<Row>(find.descendant(of: find.byType(TrackChapterControls), matching: find.byType(Row)).first)
      .children;

  testWidgets('button is first in the row and Settings second', (tester) async {
    bind(_episode);
    await pumpPlayer(tester);
    final children = rowChildren(tester);
    expect(children.first, isA<ForkPlayerDetailsButton>());
    expect(detailButton(), findsOneWidget);
    expect(find.byIcon(Symbols.tune_rounded), findsOneWidget);
    expect(tester.getTopLeft(detailButton()).dx, lessThan(tester.getTopLeft(find.byIcon(Symbols.tune_rounded)).dx));
  });

  testWidgets('without binding the row is the upstream one', (tester) async {
    await pumpPlayer(tester);
    final withoutBinding = rowChildren(tester).length;
    expect(detailButton(), findsNothing);

    bind(_episode);
    await pumpPlayer(tester);
    expect(rowChildren(tester).length, withoutBinding + 1);
  });

  testWidgets('D-pad navigation with TrackControl0..8', (tester) async {
    bind(_episode);
    await pumpPlayer(tester, withNodes: true);

    nodes[1].requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(nodes[0].hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(nav['left'], 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(nodes[1].hasFocus, isTrue);

    nodes[0].requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(nav['up'], 1);
    expect(nav['down'], 1);
  });

  testWidgets('label hidden at rest, shown on focus (episode)', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bind(_episode);
    await pumpPlayer(tester, withNodes: true);
    expect(find.text('Series details'), findsNothing);

    nodes[0].requestFocus();
    await tester.pumpAndSettle();
    expect(find.text('Series details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('label for a movie', (tester) async {
    bind(_movie);
    await pumpPlayer(tester, withNodes: true);
    nodes[0].requestFocus();
    await tester.pumpAndSettle();
    expect(find.text('Movie details'), findsOneWidget);
  });

  testWidgets('absent when live', (tester) async {
    bind(_movie, isLive: true);
    await pumpPlayer(tester);
    expect(detailButton(), findsNothing);
  });

  testWidgets('absent in a watch together session', (tester) async {
    bind(_movie);
    await pumpPlayer(tester, inSession: true);
    expect(detailButton(), findsNothing);
  });

  testWidgets('absent when the player is the first screen', (tester) async {
    bind(_movie);
    await pumpPlayer(tester, playerFirst: true);
    expect(detailButton(), findsNothing);
  });

  testWidgets('absent for a clip without a detail page below', (tester) async {
    bind(_clip);
    await pumpPlayer(tester);
    expect(detailButton(), findsNothing);
  });

  testWidgets('present for a clip above a tagged detail page', (tester) async {
    bind(_clip);
    await pumpPlayer(tester, detailBelow: true);
    expect(detailButton(), findsOneWidget);
  });

  testWidgets('OK triggers the exit', (tester) async {
    bind(_movie);
    await pumpPlayer(tester);
    await tester.tap(detailButton());
    await tester.pump();
    expect(exitCalls, 1);
  });
}
