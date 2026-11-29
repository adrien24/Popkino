// FORK: recherche-seerr — tests of the status badge drawn on the rows of the search results list (T3)

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/recent_requests/recent_request_badge.dart';
import 'package:plezy/fork/search_seerr/seerr_search_badges.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/widgets/media_card.dart';

import '../../test_helpers/media_items.dart';
import '../../test_helpers/prefs.dart';

MediaItem _server(String id, MediaKind kind) => testMediaItem(id: id, serverId: 'srv', kind: kind, title: id);

MediaItem _catalog(int tmdb, {MediaKind kind = MediaKind.movie}) => CatalogItem(
  source: CatalogSourceId.seerr,
  kind: kind,
  title: 'Catalog $tmdb',
  ids: CatalogItemIds(tmdb: tmdb),
).toMediaItem();

Widget _row(MediaItem item, {ForkSearchBadgeState? state, Key? cardKey}) {
  Widget card = MediaCard(key: cardKey, item: item, width: 100, height: 150, viewModeOverride: ViewMode.list);
  if (state != null) card = ForkSearchBadgeScope(state: state, child: card);
  return MaterialApp(
    theme: monoTheme(MonoPalette.dark),
    home: Scaffold(body: SizedBox(width: 600, child: card)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  group('badgeFor', () {
    final catalog = _catalog(10);
    final state = ForkSearchBadgeState(
      query: 'q',
      enabled: true,
      partialServerKeys: {_server('show-p', MediaKind.show).globalKey},
      seerrRowBadges: {catalog.globalKey: ForkRequestBadge.requested},
    );

    test('disabled gives nothing', () {
      expect(ForkSearchBadgeState.off.badgeFor(_server('m', MediaKind.movie)), isNull);
      expect(ForkSearchBadgeState(query: 'q', enabled: false).badgeFor(_server('m', MediaKind.movie)), isNull);
    });

    test('server movie is available', () {
      expect(state.badgeFor(_server('m', MediaKind.movie)), ForkRequestBadge.available);
    });

    test('server show is partial only when reported partial', () {
      expect(state.badgeFor(_server('show-p', MediaKind.show)), ForkRequestBadge.partial);
      expect(state.badgeFor(_server('show-a', MediaKind.show)), ForkRequestBadge.available);
    });

    test('episode, season, collection and artist get no badge', () {
      for (final kind in [MediaKind.episode, MediaKind.season, MediaKind.collection, MediaKind.artist]) {
        expect(state.badgeFor(_server('x', kind)), isNull, reason: kind.name);
      }
    });

    test('item without server id gets no badge', () {
      expect(state.badgeFor(testMediaItem(id: 'x', kind: MediaKind.movie)), isNull);
    });

    test('Overseerr title uses its own badge, none when absent', () {
      expect(state.badgeFor(catalog), ForkRequestBadge.requested);
      expect(state.badgeFor(_catalog(11)), isNull);
    });

    test('withLate merges the late data', () {
      final late = state.withLate(
        partialServerKeys: {_server('show-a', MediaKind.show).globalKey},
        seerrRowBadges: {_catalog(11).globalKey: ForkRequestBadge.pending},
      );
      expect(late.query, 'q');
      expect(late.badgeFor(_server('show-a', MediaKind.show)), ForkRequestBadge.partial);
      expect(late.badgeFor(_catalog(11)), ForkRequestBadge.pending);
      expect(late.badgeFor(catalog), ForkRequestBadge.requested);
    });

    test('scope notifies only for another state instance', () {
      final scope = ForkSearchBadgeScope(state: state, child: const SizedBox());
      expect(scope.updateShouldNotify(ForkSearchBadgeScope(state: state, child: const SizedBox())), isFalse);
      expect(scope.updateShouldNotify(ForkSearchBadgeScope(state: state.withLate(), child: const SizedBox())), isTrue);
    });
  });

  group('MediaCard list row', () {
    setUp(() async {
      resetSharedPreferencesForTest();
      SettingsService.resetForTesting();
      await SettingsService.getInstance();
    });

    final movie = _server('m', MediaKind.movie);
    const on = ForkSearchBadgeState(query: 'q', enabled: true);

    testWidgets('no scope: no search badge', (tester) async {
      await tester.pumpWidget(_row(movie));
      expect(find.byKey(const Key('fork-search-badge')), findsNothing);
    });

    testWidgets('scope: badge at the bottom left of the poster, row height unchanged', (tester) async {
      await tester.pumpWidget(_row(movie));
      final without = tester.getSize(find.byType(MediaCard));

      await tester.pumpWidget(_row(movie, state: on));
      expect(find.byKey(const Key('fork-search-badge')), findsOneWidget);
      expect(find.byKey(const Key('fork-request-badge')), findsNothing);
      expect(tester.getSize(find.byType(MediaCard)), without);

      final badge = tester.getRect(
        find.descendant(of: find.byKey(const Key('fork-search-badge')), matching: find.byType(DecoratedBox)),
      );
      final poster = tester.getRect(find.byKey(const Key('fork-search-badge')));
      expect(badge.left, closeTo(poster.left, 0.5));
      expect(badge.bottom, closeTo(poster.bottom, 0.5));
      expect(find.text('Available'), findsOneWidget);
    });

    testWidgets('changing the scope state updates the badge without recreating the State', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(_row(movie, state: on, cardKey: key));
      final state = key.currentState;
      expect(find.text('Available'), findsOneWidget);

      await tester.pumpWidget(_row(movie, state: ForkSearchBadgeState.off, cardKey: key));
      expect(find.byKey(const Key('fork-search-badge')), findsNothing);
      expect(identical(key.currentState, state), isTrue);
    });
  });

  test('media_card.dart carries the search badge hook, each fork line marked', () {
    final lines = File('lib/widgets/media_card.dart').readAsLinesSync();
    expect(lines.where((l) => l.contains('seerr_search_badges.dart')), hasLength(1));
    for (final line in lines.where((l) => l.contains('seerr_search_badges.dart'))) {
      expect(line, contains('FORK: recherche-seerr'));
    }
    final start = lines.indexWhere((l) => l.contains('forkSearchRowBadge('));
    expect(start, greaterThan(0));
    // The hook spans two lines (formatter); the marker ends the second one.
    expect(lines[start + 1], contains('FORK: recherche-seerr'));
  });
}
