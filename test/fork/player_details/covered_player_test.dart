// FORK: fiche-depuis-lecture — waiting for a covered player to retire

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/player_details/player_details_navigation.dart';
import 'package:plezy/fork/player_details/route_history.dart';

void main() {
  late ForkRouteHistory history;
  late GlobalKey<NavigatorState> navKey;
  late Route<void> playerRoute;

  setUp(() {
    history = ForkRouteHistory();
    navKey = GlobalKey<NavigatorState>();
    playerRoute = MaterialPageRoute<void>(builder: (_) => const Text('player'));
  });

  Future<void> pumpNavigator(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navKey, navigatorObservers: [history], home: const Text('home')));
    unawaited(navKey.currentState!.push(playerRoute));
    await tester.pumpAndSettle();
  }

  testWidgets('null when nothing is marked', (tester) async {
    await pumpNavigator(tester);
    expect(forkCoveredPlayerRetirement(navKey.currentState!, () => true), isNull);
  });

  testWidgets('null when the player is already gone', (tester) async {
    await pumpNavigator(tester);
    forkMarkCoveredPlayer(navKey.currentState!, playerRoute, history);
    expect(forkCoveredPlayerRetirement(navKey.currentState!, () => false), isNull);
    // Let the mark expire so no timer is left pending.
    await tester.pump(kForkCoveredPlayerMaxWait);
  });

  testWidgets('completes as soon as the player stops being active', (tester) async {
    await pumpNavigator(tester);
    forkMarkCoveredPlayer(navKey.currentState!, playerRoute, history);
    var active = true;
    var done = false;
    unawaited(forkCoveredPlayerRetirement(navKey.currentState!, () => active)!.then((_) => done = true));

    await tester.pump(const Duration(milliseconds: 500));
    expect(done, isFalse);
    active = false;
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, isTrue);
    await tester.pump(kForkCoveredPlayerMaxWait);
  });

  testWidgets('gives up after 1.5 s when the player stays active', (tester) async {
    await pumpNavigator(tester);
    forkMarkCoveredPlayer(navKey.currentState!, playerRoute, history);
    var done = false;
    unawaited(forkCoveredPlayerRetirement(navKey.currentState!, () => true)!.then((_) => done = true));

    await tester.pump(const Duration(milliseconds: 1450));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, isTrue);
  });

  testWidgets('the mark is cleared when the player route is removed', (tester) async {
    await pumpNavigator(tester);
    forkMarkCoveredPlayer(navKey.currentState!, playerRoute, history);
    navKey.currentState!.removeRoute(playerRoute);
    await tester.pumpAndSettle();

    expect(forkCoveredPlayerRetirement(navKey.currentState!, () => true), isNull);
    await tester.pump(kForkCoveredPlayerMaxWait);
  });

  testWidgets('the mark is cleared after 1.5 s', (tester) async {
    await pumpNavigator(tester);
    forkMarkCoveredPlayer(navKey.currentState!, playerRoute, history);
    await tester.pump(kForkCoveredPlayerMaxWait);

    expect(forkCoveredPlayerRetirement(navKey.currentState!, () => true), isNull);
  });
}
