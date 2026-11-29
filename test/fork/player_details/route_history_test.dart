// FORK: fiche-depuis-lecture — route stack observer and detail tags

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/player_details/route_history.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/catalog/catalog_item.dart';

Route<void> _route(String name) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => Text(name),
);

void main() {
  late ForkRouteHistory history;
  late GlobalKey<NavigatorState> navKey;

  Future<void> pumpNavigator(WidgetTester tester) async {
    history = ForkRouteHistory();
    navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navKey, navigatorObservers: [history], home: const Text('home')));
  }

  testWidgets('push, routeBelow, contains and of(navigator)', (tester) async {
    await pumpNavigator(tester);
    final a = _route('a');
    final b = _route('b');
    unawaited(navKey.currentState!.push(a));
    await tester.pumpAndSettle();
    unawaited(navKey.currentState!.push(b));
    await tester.pumpAndSettle();

    expect(ForkRouteHistory.of(navKey.currentState!), same(history));
    expect(history.contains(a), isTrue);
    expect(history.routeBelow(b), same(a));
    final home = history.routeBelow(a)!;
    expect(history.routeBelow(home), isNull);
    expect(history.routeBelow(_route('unknown')), isNull);
    expect(history.routeBelow(null), isNull);
  });

  testWidgets('pop removes the route and notifies', (tester) async {
    await pumpNavigator(tester);
    final gone = <Route<dynamic>>[];
    history.addRouteGoneListener(gone.add);
    final a = _route('a');
    unawaited(navKey.currentState!.push(a));
    await tester.pumpAndSettle();

    navKey.currentState!.pop();
    await tester.pumpAndSettle();

    expect(history.contains(a), isFalse);
    expect(gone, [a]);
  });

  testWidgets('removeRoute removes from the middle of the stack', (tester) async {
    await pumpNavigator(tester);
    final gone = <Route<dynamic>>[];
    history.addRouteGoneListener(gone.add);
    final a = _route('a');
    final b = _route('b');
    unawaited(navKey.currentState!.push(a));
    await tester.pumpAndSettle();
    unawaited(navKey.currentState!.push(b));
    await tester.pumpAndSettle();

    navKey.currentState!.removeRoute(a);
    await tester.pumpAndSettle();

    expect(history.contains(a), isFalse);
    expect(history.contains(b), isTrue);
    expect(history.routeBelow(b), isNotNull);
    expect(history.routeBelow(b), isNot(same(a)));
    expect(gone, [a]);
  });

  testWidgets('pushReplacement keeps the position of the replaced route', (tester) async {
    await pumpNavigator(tester);
    final gone = <Route<dynamic>>[];
    history.addRouteGoneListener(gone.add);
    final a = _route('a');
    final b = _route('b');
    unawaited(navKey.currentState!.push(a));
    await tester.pumpAndSettle();
    final home = history.routeBelow(a)!;

    unawaited(navKey.currentState!.pushReplacement(b));
    await tester.pumpAndSettle();

    expect(history.contains(a), isFalse);
    expect(history.routeBelow(b), same(home));
    expect(gone, [a]);
  });

  testWidgets('removed listeners are no longer called', (tester) async {
    await pumpNavigator(tester);
    var calls = 0;
    void cb(Route<dynamic> _) => calls++;
    history.addRouteGoneListener(cb);
    history.removeRouteGoneListener(cb);
    unawaited(navKey.currentState!.push(_route('a')));
    await tester.pumpAndSettle();
    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  group('detail tags', () {
    test('tag and read back', () {
      final route = _route('a');
      expect(forkDetailTagOf(route), isNull);
      const tag = ForkDetailTag(key: 's1:x', kind: MediaKind.show, isOffline: false, isCatalog: false);
      forkTagDetailRoute(route, tag);
      expect(forkDetailTagOf(route), tag);
    });

    test('null route is ignored', () {
      const tag = ForkDetailTag(key: 'k', kind: MediaKind.movie, isOffline: false, isCatalog: false);
      expect(() => forkTagDetailRoute(null, tag), returnsNormally);
      expect(forkDetailTagOf(null), isNull);
    });

    test('catalog tag depends only on identity', () {
      const a = CatalogItem(
        source: CatalogSourceId.trakt,
        kind: MediaKind.movie,
        title: 'A',
        ids: CatalogItemIds(tmdb: 1, imdb: 'tt1'),
      );
      const b = CatalogItem(
        source: CatalogSourceId.mal,
        kind: MediaKind.movie,
        title: 'B',
        ids: CatalogItemIds(tmdb: 1, imdb: 'tt1'),
      );
      const c = CatalogItem(
        source: CatalogSourceId.trakt,
        kind: MediaKind.movie,
        title: 'A',
        ids: CatalogItemIds(tmdb: 2),
      );
      expect(ForkDetailTag.catalog(a), ForkDetailTag.catalog(b));
      expect(ForkDetailTag.catalog(a), isNot(ForkDetailTag.catalog(c)));
      expect(ForkDetailTag.catalog(a).isCatalog, isTrue);
      expect(ForkDetailTag.catalog(a).key, startsWith('catalog:'));
    });
  });
}
