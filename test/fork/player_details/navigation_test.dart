// FORK: fiche-depuis-lecture — leaving the player and opening the detail page

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:plezy/fork/player_details/player_details_binding.dart';
import 'package:plezy/fork/player_details/player_details_navigation.dart';
import 'package:plezy/fork/player_details/player_details_target.dart';
import 'package:plezy/fork/player_details/route_history.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/utils/app_logger.dart' as logging;
import 'package:plezy/utils/media_navigation_helper.dart';

const _show = MediaItem.plex(id: 'show1', kind: MediaKind.show, title: 'Show', serverId: 's1');
const _otherShow = MediaItem.plex(id: 'show2', kind: MediaKind.show, title: 'Other', serverId: 's1');

ForkDetailTag _tagOf(MediaItem item) =>
    ForkDetailTag(key: item.globalKey, kind: item.kind, isOffline: false, isCatalog: false);

/// Records route names in stack order (the history itself exposes no list).
class _Stack extends NavigatorObserver {
  final names = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => names.add(route.settings.name);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => names.remove(route.settings.name);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => names.remove(route.settings.name);
}

Route<void> _named(String name, {Widget? child}) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => child ?? Text(name),
);

class _Harness {
  final history = ForkRouteHistory();
  final stack = _Stack();
  final navKey = GlobalKey<NavigatorState>();
  late BuildContext playerContext;
  late Route<dynamic> playerRoute;
  int beginExitCalls = 0;
  bool refuseExit = false;
  final builtOffline = <bool>[];

  NavigatorState get nav => navKey.currentState!;

  Future<void> pump(WidgetTester tester, {MediaItem? detailBelow}) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        navigatorObservers: [history, stack],
        initialRoute: 'home',
        onGenerateRoute: (_) => _named('home'),
      ),
    );
    if (detailBelow != null) {
      final s = _named('S');
      forkTagDetailRoute(s, _tagOf(detailBelow));
      unawaited(nav.push(s));
      await tester.pumpAndSettle();
    }
    playerRoute = _named(
      'player',
      child: Builder(
        builder: (context) {
          playerContext = context;
          return const Text('player');
        },
      ),
    );
    unawaited(nav.push(playerRoute));
    await tester.pumpAndSettle();
  }

  /// Imitates the player's `_exitPlayerRoute` + `_removePlayerRoute`.
  ForkPlayerDetails details({bool isOffline = false}) => ForkPlayerDetails(
    metadata: _show,
    isLive: false,
    isOffline: isOffline,
    beginExit: () {
      beginExitCalls++;
      if (refuseExit) return null;
      return Future<void>.delayed(const Duration(seconds: 1), () {
        if (!playerRoute.isActive) return;
        if (playerRoute.isCurrent) {
          nav.pop(true);
        } else {
          nav.removeRoute(playerRoute);
        }
      });
    },
  );

  Route<dynamic> buildDetail(MediaDetailNavigationTarget target, bool isOffline) {
    builtOffline.add(isOffline);
    return _named('Fiche', child: const Focus(autofocus: true, child: Text('Fiche')));
  }

  Future<void> open(
    WidgetTester tester,
    ForkDetailsTarget target, {
    bool isOffline = false,
    bool openAfterExit = false,
  }) async {
    unawaited(
      openForkPlayerDetails(
        playerContext,
        details(isOffline: isOffline),
        target,
        openAfterExit: openAfterExit,
        detailRouteBuilder: buildDetail,
      ),
    );
    await tester.pump();
  }
}

ForkDetailsTarget _openShow([MediaItem item = _show]) =>
    ForkOpenDetail(MediaDetailNavigationTarget(metadata: item), ForkDetailsLabel.show);

void main() {
  late _Harness h;
  setUp(() => h = _Harness());

  Future<void> settleExit(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('(a) from the start screen: stack ends Home, Detail; Back goes Home', (tester) async {
    await h.pump(tester);
    await h.open(tester, _openShow());
    await tester.pumpAndSettle();
    expect(h.stack.names, ['home', 'player', 'Fiche']);

    await settleExit(tester);
    expect(h.stack.names, ['home', 'Fiche']);

    h.nav.pop();
    await tester.pumpAndSettle();
    expect(h.stack.names, ['home']);
  });

  testWidgets('(b) same title below: it is removed, one Back leaves to Home', (tester) async {
    await h.pump(tester, detailBelow: _show);
    await h.open(tester, _openShow());
    await tester.pumpAndSettle();
    expect(h.stack.names, ['home', 'player', 'Fiche']);

    await settleExit(tester);
    expect(h.stack.names, ['home', 'Fiche']);

    h.nav.pop();
    await tester.pumpAndSettle();
    expect(h.stack.names, ['home']);
  });

  testWidgets('(c) another title below: both pages stay', (tester) async {
    await h.pump(tester, detailBelow: _otherShow);
    await h.open(tester, _openShow());
    await settleExit(tester);
    expect(h.stack.names, ['home', 'S', 'Fiche']);
  });

  testWidgets('(d) exit refused: nothing is pushed, stack unchanged', (tester) async {
    await h.pump(tester);
    h.refuseExit = true;
    await h.open(tester, _openShow());
    await tester.pumpAndSettle();

    expect(h.beginExitCalls, 1);
    expect(h.builtOffline, isEmpty);
    expect(h.stack.names, ['home', 'player']);
  });

  testWidgets('(e) return to the detail below: no push, player leaves, S on top', (tester) async {
    await h.pump(tester, detailBelow: _show);
    await h.open(tester, const ForkReturnToDetail(ForkDetailsLabel.show));
    await settleExit(tester);

    expect(h.beginExitCalls, 1);
    expect(h.builtOffline, isEmpty);
    expect(h.stack.names, ['home', 'S']);
  });

  testWidgets('(f) Back on the detail page during the window ends on Home', (tester) async {
    await h.pump(tester);
    await h.open(tester, _openShow());
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.stack.names, ['home', 'player', 'Fiche']);

    h.nav.pop();
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.stack.names, ['home', 'player']);

    await settleExit(tester);
    expect(h.stack.names, ['home']);
  });

  testWidgets('(g) open-after-exit fallback pushes only once the exit completed', (tester) async {
    await h.pump(tester);
    await h.open(tester, _openShow(), openAfterExit: true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.stack.names, ['home', 'player']);
    expect(h.builtOffline, isEmpty);

    await settleExit(tester);
    expect(h.builtOffline, hasLength(1));
    expect(h.stack.names, ['home', 'Fiche']);
  });

  testWidgets('(h) the offline flag of the player reaches the detail route', (tester) async {
    await h.pump(tester);
    await h.open(tester, _openShow(), isOffline: true);
    await settleExit(tester);
    expect(h.builtOffline, [true]);
  });

  testWidgets('(i) the ready log is written once', (tester) async {
    final original = logging.appLogger;
    final output = MemoryOutput();
    logging.appLogger = Logger(printer: SimplePrinter(), output: output, filter: _AllFilter());
    addTearDown(() => logging.appLogger = original);

    await h.pump(tester);
    await h.open(tester, _openShow());
    await settleExit(tester);
    // Later focus changes must not log again.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    final lines = output.buffer.expand((e) => e.lines).toList();
    expect(lines.where((l) => l.contains('[fiche-depuis-lecture] ok')), hasLength(1));
    expect(lines.where((l) => l.contains('[fiche-depuis-lecture] ready')), hasLength(1));
  });
}

class _AllFilter extends LogFilter {
  @override
  bool shouldLog(LogEvent event) => true;
}
