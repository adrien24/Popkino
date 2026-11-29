// FORK: recherche-seerr — end-to-end tests of the search screen with an Overseerr / Jellyseerr behind a MockClient
//
// The screen is the real `SearchScreen`; the media server is a fake client and Overseerr is a real `SeerrClient` over a
// `MockClient` serving the fixtures of T2 (with an adjustable delay). Time is the simulated clock of `testWidgets`.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:plezy/focus/dpad_navigator.dart';
import 'package:plezy/focus/focusable_text_field.dart';
import 'package:plezy/focus/key_event_utils.dart';
import 'package:plezy/fork/recent_requests/recent_request_badge.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/catalog_item_ref.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/media/media_person.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/media/server_capabilities.dart';
import 'package:plezy/mixins/refreshable.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/navigation/main_screen_scope.dart';
import 'package:plezy/providers/catalog_sources_provider.dart';
import 'package:plezy/providers/hidden_libraries_provider.dart';
import 'package:plezy/providers/libraries_provider.dart';
import 'package:plezy/providers/multi_server_provider.dart';
import 'package:plezy/screens/catalog_item_detail_screen.dart';
import 'package:plezy/screens/catalog_search_screen.dart';
import 'package:plezy/screens/search_screen.dart';
import 'package:plezy/services/catalog/catalog_library_matcher.dart';
import 'package:plezy/services/catalog/catalog_source.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/data_aggregation_service.dart';
import 'package:plezy/services/multi_server_manager.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/widgets/app_icon.dart';
import 'package:plezy/services/storage_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/media_server_http_client.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/backend_badge.dart';
import 'package:plezy/widgets/focusable_media_card.dart';
import 'package:plezy/widgets/focusable_tab_chip.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/library_lookup.dart';
import '../../test_helpers/media_items.dart';
import '../../test_helpers/multi_server_fixtures.dart';
import '../../test_helpers/prefs.dart';

const _machine = 'machine-anon-0001';
const _badgeKey = Key('fork-search-badge');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    // Catalog result cards format dates; `main.dart` does this at startup.
    await initializeDateFormatting('en');
  });

  setUp(() async {
    _resetGlobalTestState();
    resetSharedPreferencesForTest();
    await SettingsService.getInstance();
    await StorageService.getInstance();
  });

  tearDown(_resetGlobalTestState);

  testWidgets('CA1: one mixed list without section title, by similarity, server first on a tie', (tester) async {
    final env = await _pump(
      tester,
      items: [_srv('a1', 'Alpha'), _srv('a2', 'Alpha Zulu Long Title')],
      seerrBody: _page([_movie(301, 'Alpha', year: 2015, status: 2), _movie(302, 'Alpha Centauri', year: 2016)]),
    );
    await _search(tester, env, 'alpha');

    expect(_rowTitles(tester), ['Alpha', 'Alpha', 'Alpha Centauri', 'Alpha Zulu Long Title']);
    final cards = tester.widgetList<FocusableMediaCard>(find.byType(FocusableMediaCard)).toList();
    expect((cards[0].item as MediaItem).isCatalogItem, isFalse, reason: 'the server first on a tie');
    expect((cards[1].item as MediaItem).isCatalogItem, isTrue);
    expect(find.byType(FocusableTabChip), findsNothing);
    expect(find.text('Overseerr'), findsNothing);
  });

  testWidgets('CA2: a linked title shows once, as the server row', (tester) async {
    final env = await _pump(
      tester,
      items: [
        _srv('500', 'Film Disponible'),
        _srv('501', 'Serie Partielle', kind: MediaKind.show),
      ],
      seerrBody: _fixture('overseerr'),
    );
    await _search(tester, env, 'film');

    expect(_card('Film Disponible'), findsOneWidget);
    final item = tester.widget<FocusableMediaCard>(_card('Film Disponible')).item as MediaItem;
    expect(item.isCatalogItem, isFalse);
    expect(item.serverId, _machine);
    expect(_card('Serie Partielle'), findsOneWidget);
  });

  testWidgets('CA3: a title Overseerr calls available but the server did not return stays hidden', (tester) async {
    final env = await _pump(tester, items: [_srv('900', 'Film Zeta')], seerrBody: _fixture('overseerr'));
    await _search(tester, env, 'film');

    // 101 (available) and 102 (partial) are not in the server list: hidden.
    expect(find.text('Film Disponible'), findsNothing);
    expect(find.text('Serie Partielle'), findsNothing);
    // The others are shown.
    expect(find.text('Serie Demandee'), findsOneWidget);
    expect(find.text('Film Supprime'), findsOneWidget);
    expect(find.text('Film Inconnu'), findsOneWidget);
  });

  testWidgets('CA5: a requested title missing from the server comes first, badged Requested', (tester) async {
    final env = await _pump(
      tester,
      items: [
        _srv('b1', 'The Boy'),
        _srv('b2', 'Boy Meets World', kind: MediaKind.show),
      ],
      seerrBody: _page([_tv(700, 'Top Boy', status: 2)]),
    );
    await _search(tester, env, 'Top Boy');

    expect(_rowTitles(tester).first, 'Top Boy');
    final item = tester.widget<FocusableMediaCard>(_card('Top Boy')).item as MediaItem;
    expect(item.isCatalogItem, isTrue);
    expect(_badge(tester, 'Top Boy'), ForkRequestBadge.requested.label);
  });

  testWidgets('CA8: every server movie and show is Available, a partial show Partial, an episode has nothing', (
    tester,
  ) async {
    final env = await _pump(
      tester,
      items: [
        _srv('500', 'Film Disponible'),
        _srv('m2', 'Film Libre'),
        _srv('501', 'Serie Partielle', kind: MediaKind.show),
        _srv('s2', 'Serie Libre', kind: MediaKind.show),
        _srv('e1', 'Film Episode', kind: MediaKind.episode),
      ],
      seerrBody: _fixture('overseerr'),
    );
    await _search(tester, env, 'film');

    expect(_badge(tester, 'Film Disponible'), ForkRequestBadge.available.label);
    expect(_badge(tester, 'Film Libre'), ForkRequestBadge.available.label, reason: 'unknown to Overseerr');
    expect(_badge(tester, 'Serie Partielle'), ForkRequestBadge.partial.label);
    expect(_badge(tester, 'Serie Libre'), ForkRequestBadge.available.label);
    expect(_badge(tester, 'Film Episode'), isNull);
  });

  testWidgets('CA9: an Overseerr row shows no library name, a server row does', (tester) async {
    final env = await _pump(
      tester,
      items: [
        _srv('m1', 'Film Zeta', libraryId: '1', libraryTitle: 'Movies'),
        _srv('m2', 'Film Anime', libraryId: '2', libraryTitle: 'Anime'),
      ],
      libraries: [_library('1', 'Movies'), _library('2', 'Anime')],
      seerrBody: _page([_movie(402, 'Film Inconnu')]),
    );
    await _search(tester, env, 'film');

    expect(find.text('Server • Movies'), findsOneWidget);
    expect(find.text('Server • Anime'), findsOneWidget);
    final row = _card('Film Inconnu');
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('Server')), findsNothing);
    expect(find.descendant(of: row, matching: find.byType(BackendBadge)), findsNothing);
  });

  testWidgets('CA11: a late answer is appended at the end, nothing moves, focus stays, Partial replaces Available', (
    tester,
  ) async {
    final env = await _pump(
      tester,
      items: [
        _srv('500', 'Film Disponible'),
        _srv('501', 'Serie Partielle', kind: MediaKind.show),
        _srv('900', 'Film Zeta'),
      ],
      seerrBody: _fixture('overseerr'),
      delay: const Duration(seconds: 3),
    );
    await _submit(tester, env, 'film');
    await tester.pump(const Duration(milliseconds: 2050));
    await tester.pump();

    final before = _rowTitles(tester);
    expect(before, hasLength(3), reason: 'server titles only after the 2 s window');
    expect(before, containsAll(['Film Zeta', 'Film Disponible', 'Serie Partielle']));
    expect(_badge(tester, 'Serie Partielle'), ForkRequestBadge.available.label);
    final positions = {for (final title in before) title: tester.getTopLeft(_card(title))};
    final chipsBefore = find.byType(FocusableTabChip).evaluate().length;

    // The focus is on the second row before the answer arrives.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusedTitle(), before[1]);

    await tester.pump(const Duration(seconds: 2));

    final after = _rowTitles(tester);
    expect(after.sublist(0, 3), before, reason: 'rows already there keep their order');
    expect(after.sublist(3), ['Film Inconnu', 'Film Supprime', 'Serie Demandee'], reason: 'appended, ranked together');
    for (final title in before) {
      expect(tester.getTopLeft(_card(title)), positions[title], reason: '$title did not move');
    }
    expect(_focusedTitle(), before[1], reason: 'focus stays on the same row');
    expect(_badge(tester, 'Serie Partielle'), ForkRequestBadge.partial.label);
    expect(find.byType(FocusableTabChip).evaluate().length, chipsBefore);
  });

  testWidgets('CA11: filter chips that were not shown do not appear when the late titles arrive', (tester) async {
    final env = await _pump(
      tester,
      items: [_srv('500', 'Film Disponible'), _srv('900', 'Film Zeta')],
      seerrBody: _fixture('overseerr'),
      delay: const Duration(seconds: 3),
    );
    await _submit(tester, env, 'film');
    await tester.pump(const Duration(milliseconds: 2050));
    await tester.pump();
    expect(_rowTitles(tester), hasLength(2));
    expect(find.byType(FocusableTabChip), findsNothing);

    await tester.pump(const Duration(seconds: 2));

    expect(_rowTitles(tester), containsAll(['Serie Demandee', 'Film Inconnu']), reason: 'in the All list');
    expect(find.byType(FocusableTabChip), findsNothing, reason: 'they would shift the whole list');
  });

  testWidgets('CA12: an answer that arrives after the text changed adds nothing', (tester) async {
    final env = await _pump(
      tester,
      items: [_srv('900', 'Film Zeta'), _srv('901', 'Film Alpha')],
      seerrBody: _fixture('overseerr'),
      delay: const Duration(seconds: 3),
    );
    await _submit(tester, env, 'film');
    await tester.pump(const Duration(milliseconds: 2050));
    await tester.pump();
    expect(_rowTitles(tester), hasLength(2));

    // The next search must not bring anything of its own: only the first answer is still in flight.
    env.seerr
      ..delay = Duration.zero
      ..body = _page(const []);
    await tester.pump(const Duration(milliseconds: 600));
    _searchController(tester).text = 'filmx';
    // The old answer lands (3.0 s) before the new debounce (3.15 s) runs.
    await tester.pump(const Duration(milliseconds: 450));
    expect(env.seerr.searchQueries, ['film'], reason: 'the new search has not started yet');
    expect(_rowTitles(tester), hasLength(2));
    expect(find.text('Film Inconnu'), findsNothing);
    expect(find.text('Serie Demandee'), findsNothing);

    await tester.pumpAndSettle();
    expect(_rowTitles(tester), hasLength(2));
  });

  testWidgets('CA13: nothing on the server, titles on Overseerr: no empty message, Down reaches the first row', (
    tester,
  ) async {
    final env = await _pump(
      tester,
      seerrBody: _page([_movie(401, 'Film Supprime', status: 7), _movie(402, 'Film Inconnu')]),
    );
    _searchController(tester).text = 'film';
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(_rowTitles(tester), unorderedEquals(['Film Supprime', 'Film Inconnu']));
    expect(find.text(t.messages.noResultsFound), findsNothing);

    (env.key.currentState! as SearchInputFocusable).focusSearchInput();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchInput');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchFirstResult');
  });

  testWidgets('CA14: nothing anywhere: "No results" at most 2 s after the server', (tester) async {
    final env = await _pump(tester, seerrBody: _page(const []), delay: const Duration(seconds: 10));
    await _submit(tester, env, 'zzz');
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text(t.messages.noResultsFound), findsNothing, reason: 'still waiting for Overseerr');

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text(t.messages.noResultsFound), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text(t.messages.noResultsFound), findsOneWidget);
  });

  testWidgets('CA15 and CA16: OK on an Overseerr row opens its detail without any POST; Back restores the screen', (
    tester,
  ) async {
    final env = await _pump(tester, items: [_srv('900', 'Film Zeta')], seerrBody: _page([_movie(405, 'Film Inconnu')]));
    await _search(tester, env, 'film');
    final rows = _rowTitles(tester);
    expect(rows, ['Film Zeta', 'Film Inconnu']);

    await _focusTitle(tester, 'Film Inconnu');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(find.byType(CatalogItemDetailScreen), findsOneWidget);
    expect(env.seerr.posts, 0, reason: 'OK alone never sends a request');

    Navigator.of(tester.element(find.byType(CatalogItemDetailScreen))).pop();
    await tester.pumpAndSettle();

    expect(find.byType(CatalogItemDetailScreen), findsNothing);
    expect(_searchController(tester).text, 'film');
    expect(_rowTitles(tester), rows);
    expect(_focusedTitle(), 'Film Inconnu');
    expect(env.seerr.posts, 0);
  });

  testWidgets(
    'cloche-demander-explorer CA1: the Explore detail Request button shows the bell, not the download arrow',
    (tester) async {
      final env = await _pump(
        tester,
        items: [_srv('900', 'Film Zeta')],
        seerrBody: _page([_movie(405, 'Film Inconnu')]),
      );
      await _search(tester, env, 'film');
      await _focusTitle(tester, 'Film Inconnu');
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();

      expect(find.byType(CatalogItemDetailScreen), findsOneWidget);
      final request = find.byTooltip(t.seerr.request);
      expect(request, findsOneWidget);
      final icon = tester.widget<AppIcon>(find.descendant(of: request, matching: find.byType(AppIcon)));
      expect(icon.icon, Symbols.notifications_rounded);
      expect(icon.fill, 1);
      expect(
        find.descendant(of: find.byType(CatalogItemDetailScreen), matching: find.byIcon(Symbols.download_rounded)),
        findsNothing,
      );
      expect(env.seerr.posts, 0);
    },
  );

  testWidgets('CA17: after a request, the next search shows the new badge (Requested, then Pending)', (tester) async {
    final env = await _pump(
      tester,
      items: [_srv('a1', 'Alpha Server')],
      seerrBody: _page([_movie(801, 'Zorro Film'), _movie(802, 'Zorro Serie')]),
    );
    await _search(tester, env, 'zorro');
    expect(_badge(tester, 'Zorro Film'), isNull);
    expect(_badge(tester, 'Zorro Serie'), isNull);

    // A request is made on the Explorer detail: the next /search carries the new status (media status "pending").
    env.seerr.body = _page([_movie(801, 'Zorro Film', status: 2), _movie(802, 'Zorro Serie')]);
    await _search(tester, env, 'zorro film');
    expect(_badge(tester, 'Zorro Film'), ForkRequestBadge.requested.label);

    // A request still to be approved: the user's own pending request and no media status yet.
    env.seerr.body = _page([_movie(801, 'Zorro Film', status: 2), _movie(802, 'Zorro Serie', status: 1)]);
    env.seerr.requests = {
      'pageInfo': {},
      'results': [
        {
          'id': 55,
          'status': 1,
          'type': 'movie',
          'requestedBy': {'id': 7},
          'media': {'tmdbId': 802, 'mediaType': 'movie', 'status': 1},
        },
      ],
    };
    // Let the cached request list expire (30 s), then search again.
    await tester.pump(const Duration(seconds: 31));
    await _search(tester, env, 'zorro serie');
    await _search(tester, env, 'zorro serie 2');
    expect(_badge(tester, 'Zorro Serie'), ForkRequestBadge.pending.label);
  });

  testWidgets('CA6b: a title requested by someone else shows Requested or Processing, never Pending/Declined/Failed', (
    tester,
  ) async {
    final env = await _pump(
      tester,
      items: [_srv('a1', 'Alpha Server')],
      seerrBody: _page([
        _movie(811, 'Other Requested', status: 2),
        _movie(812, 'Other Processing', status: 3),
        _tv(813, 'Other Show Processing', status: 3),
      ]),
    );
    await _search(tester, env, 'other');

    expect(_badge(tester, 'Other Requested'), ForkRequestBadge.requested.label);
    // No download is running (nothing in downloadStatus): Overseerr shows it as requested, never as pending.
    for (final title in ['Other Processing', 'Other Show Processing']) {
      expect(_badge(tester, title), anyOf(ForkRequestBadge.requested.label, ForkRequestBadge.processing.label));
    }
    for (final title in ['Other Requested', 'Other Processing', 'Other Show Processing']) {
      expect(
        _badge(tester, title),
        isNot(anyOf(ForkRequestBadge.pending.label, ForkRequestBadge.declined.label, ForkRequestBadge.failed.label)),
      );
    }
  });

  testWidgets('CA18: the Movies chip mixes both sources, a Shows chip exists with Overseerr shows only', (
    tester,
  ) async {
    final env = await _pump(
      tester,
      items: [_srv('900', 'Film Zeta')],
      seerrBody: _page([_movie(405, 'Film Inconnu'), _tv(406, 'Film Serie', status: 2)]),
    );
    await _search(tester, env, 'film');

    final movies = find.widgetWithText(FocusableTabChip, t.libraries.groupings.movies);
    final shows = find.widgetWithText(FocusableTabChip, t.libraries.groupings.shows);
    expect(movies, findsOneWidget);
    expect(shows, findsOneWidget, reason: 'only Overseerr has a show');

    await tester.tap(movies);
    await tester.pumpAndSettle();
    expect(_rowTitles(tester), unorderedEquals(['Film Zeta', 'Film Inconnu']));

    await tester.tap(shows);
    await tester.pumpAndSettle();
    expect(_rowTitles(tester), ['Film Serie']);
  });

  testWidgets('CA19: Up and Down walk the whole list, Left leads to the menu', (tester) async {
    final env = await _pump(
      tester,
      items: [_srv('900', 'Film Zeta'), _srv('901', 'Film Alpha')],
      seerrBody: _page([_movie(405, 'Film Inconnu'), _movie(406, 'Film Supprime', status: 7)]),
    );
    await _search(tester, env, 'film');
    final rows = _rowTitles(tester);
    expect(rows, hasLength(4));

    expect(_focusedTitle(), rows.first);
    for (var i = 1; i < rows.length; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_focusedTitle(), rows[i], reason: 'Down to row $i');
    }
    for (var i = rows.length - 2; i >= 0; i--) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(_focusedTitle(), rows[i], reason: 'Up to row $i');
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchInput');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_focusedTitle(), rows.first);
    expect(env.sidebarFocusCalls, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(env.sidebarFocusCalls, 1);
  });

  testWidgets('CA20: without Overseerr: no badge, no Overseerr title, no request, no extra wait', (tester) async {
    final env = await _pump(
      tester,
      items: [
        _srv('500', 'Film Disponible'),
        _srv('501', 'Serie Partielle', kind: MediaKind.show),
      ],
      seerrBody: _fixture('overseerr'),
      linked: false,
    );
    await _submit(tester, env, 'film');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(_rowTitles(tester), hasLength(2), reason: 'the list is there with no 2 s wait');
    expect(find.byKey(_badgeKey), findsNothing);
    expect(find.text('Serie Demandee'), findsNothing);
    expect(find.text('Film Inconnu'), findsNothing);
    expect(env.seerr.calls, isEmpty, reason: 'no request at all');
  });

  testWidgets('CA21: Overseerr failing: server rows are Available, no error message', (tester) async {
    final env = await _pump(
      tester,
      items: [
        _srv('500', 'Film Disponible'),
        _srv('501', 'Serie Partielle', kind: MediaKind.show),
      ],
      seerrBody: _fixture('overseerr'),
      searchStatus: 500,
    );
    await _search(tester, env, 'film');

    expect(_rowTitles(tester), hasLength(2));
    expect(_badge(tester, 'Film Disponible'), ForkRequestBadge.available.label);
    expect(_badge(tester, 'Serie Partielle'), ForkRequestBadge.available.label);
    expect(find.text(t.explore.searchFailed), findsNothing);
    expect(find.byIcon(Symbols.error_rounded), findsNothing);
  });

  testWidgets('CA22: no media server: the "search unavailable" message, even if Overseerr answers', (tester) async {
    final env = await _pump(tester, seerrBody: _fixture('overseerr'), registerServer: false);
    await _search(tester, env, 'film');

    expect(find.text(t.errors.searchUnavailable), findsOneWidget);
    expect(find.byType(FocusableMediaCard), findsNothing);
    expect(env.seerr.searchQueries, isEmpty, reason: 'Overseerr is not asked when the search is unavailable');
  });

  testWidgets('CA23: Jellyfin with a Jellyseerr: link by mediaUrl, partial by title', (tester) async {
    final env = await _pump(
      tester,
      backend: MediaBackend.jellyfin,
      serverId: 'srv-anon',
      product: SeerrProduct.jellyseerr,
      items: [
        _srv(
          '1a2b3c4d-0000-0000-0000-000000000201',
          'Film Jelly',
          serverId: 'srv-anon',
          backend: MediaBackend.jellyfin,
        ),
        _srv(
          'jf-202',
          'Serie Jelly Partielle',
          kind: MediaKind.show,
          serverId: 'srv-anon',
          backend: MediaBackend.jellyfin,
        ),
      ],
      seerrBody: _fixture('jellyseerr'),
    );
    await _search(tester, env, 'jelly');

    expect(_card('Film Jelly'), findsOneWidget, reason: 'linked by mediaUrl: once');
    final item = tester.widget<FocusableMediaCard>(_card('Film Jelly')).item as MediaItem;
    expect(item.isCatalogItem, isFalse);
    expect(item.serverId, 'srv-anon');
    expect(_badge(tester, 'Film Jelly'), ForkRequestBadge.available.label);
    expect(_badge(tester, 'Serie Jelly Partielle'), ForkRequestBadge.partial.label);
    expect(_card('Serie Jelly Partielle'), findsOneWidget);

    expect((tester.widget<FocusableMediaCard>(_card('Serie Jelly Demandee')).item as MediaItem).isCatalogItem, isTrue);
    expect(_badge(tester, 'Serie Jelly Demandee'), ForkRequestBadge.requested.label);
    expect(_badge(tester, 'Film Jelly Supprime'), ForkRequestBadge.deleted.label);
    expect(_badge(tester, 'Film Jelly Sans Info'), isNull);
  });

  testWidgets('CA24: the Explore search screen carries no list badge', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 1800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final source = _ExploreSource();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: CatalogSearchScreen(source: source),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'film');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('Film Explorer'), findsOneWidget);
    expect(find.byKey(_badgeKey), findsNothing);
    for (final badge in ForkRequestBadge.values) {
      expect(find.text(badge.label), findsNothing);
    }
  });
}

// ---------- helpers ----------

MediaItem _srv(
  String id,
  String title, {
  MediaKind kind = MediaKind.movie,
  int year = 2020,
  String serverId = _machine,
  MediaBackend backend = MediaBackend.plex,
  String? libraryId,
  String? libraryTitle,
}) => testMediaItem(
  id: id,
  backend: backend,
  kind: kind,
  title: title,
  year: year,
  serverId: serverId,
  serverName: 'Server',
  libraryId: libraryId,
  libraryTitle: libraryTitle,
);

MediaLibrary _library(String id, String title) =>
    MediaLibrary(id: id, backend: MediaBackend.plex, title: title, kind: MediaKind.movie, serverId: _machine);

Map<String, dynamic> _mediaInfo(int id, int status) => {
  'id': id,
  'tmdbId': id,
  'status': status,
  'status4k': 1,
  'downloadStatus': <Object>[],
  'downloadStatus4k': <Object>[],
  'seasons': <Object>[],
};

Map<String, dynamic> _movie(int id, String title, {int? status, int year = 2020}) => {
  'id': id,
  'mediaType': 'movie',
  'title': title,
  'releaseDate': '$year-01-01',
  if (status != null) 'mediaInfo': _mediaInfo(id, status),
};

Map<String, dynamic> _tv(int id, String name, {int? status, int year = 2020}) => {
  'id': id,
  'mediaType': 'tv',
  'name': name,
  'firstAirDate': '$year-01-01',
  if (status != null) 'mediaInfo': _mediaInfo(id, status),
};

Map<String, dynamic> _page(List<Map<String, dynamic>> results) => {
  'page': 1,
  'totalPages': 1,
  'totalResults': results.length,
  'results': results,
};

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fork/search_seerr/fixtures/${name}_search.json').readAsStringSync()) as Map<String, dynamic>;

Finder _card(String title) => find.widgetWithText(FocusableMediaCard, title);

List<String> _rowTitles(WidgetTester tester) => [
  for (final card in tester.widgetList<FocusableMediaCard>(find.byType(FocusableMediaCard)))
    (card.item as MediaItem).title ?? '',
];

String? _focusedTitle() {
  final context = FocusManager.instance.primaryFocus?.context;
  final item = context?.findAncestorWidgetOfExactType<FocusableMediaCard>()?.item;
  return item is MediaItem ? item.title : null;
}

/// The text of the list badge on the row [title], or null when it has none.
String? _badge(WidgetTester tester, String title) {
  final badge = find.descendant(of: _card(title), matching: find.byKey(_badgeKey));
  if (badge.evaluate().isEmpty) return null;
  return tester.widget<Text>(find.descendant(of: badge, matching: find.byType(Text))).data;
}

Future<void> _focusTitle(WidgetTester tester, String title) async {
  for (var i = 0; i < 10 && _focusedTitle() != title; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
  }
  expect(_focusedTitle(), title);
}

TextEditingController _searchController(WidgetTester tester) =>
    tester.widget<FocusableTextField>(find.byType(FocusableTextField)).controller;

/// Starts the search now (like the TV Search key) without waiting for anything.
Future<void> _submit(WidgetTester tester, _Env env, String query) async {
  (env.key.currentState! as SearchInputFocusable).submitSearchQuery(query);
  await tester.pump();
}

/// Searches and waits until the list is displayed.
Future<void> _search(WidgetTester tester, _Env env, String query) async {
  await _submit(tester, env, query);
  await tester.pumpAndSettle();
}

void _resetGlobalTestState() {
  FocusManager.instance.primaryFocus?.unfocus();
  HardwareKeyboard.instance.clearState();
  SelectKeyUpSuppressor.clearSuppression();
  BackKeyUpSuppressor.clearSuppression();
  BackKeyCoordinator.clear();
  TvDetectionService.debugSetAppleTVOverride(null);
  TvDetectionService.setForceTVSync(false);
  SettingsService.resetForTesting();
}

class _Env {
  _Env(this.key, this.server, this.seerr);

  final GlobalKey<State<SearchScreen>> key;
  final _FakeServer server;
  final _Seerr seerr;
  int sidebarFocusCalls = 0;
}

/// Overseerr behind a `MockClient`: answers `/search` with [body] after [delay], records every call.
class _Seerr {
  Map<String, dynamic> body;
  Duration delay;
  int searchStatus;
  Map<String, dynamic> requests = {'pageInfo': {}, 'results': <Object>[]};
  final calls = <String>[];
  final searchQueries = <String>[];

  _Seerr(this.body, this.delay, this.searchStatus);

  int get posts => calls.where((c) => c.startsWith('POST')).length;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (path == '/api/v1/settings/public') return _json({'initialized': true});
    if (path == '/api/v1/request' && request.method == 'GET') return _json(requests);
    if (path == '/api/v1/search') {
      // Read before waiting: a later test step may change them for the next search.
      final answer = body;
      final wait = delay;
      final status = searchStatus;
      searchQueries.add(request.url.queryParameters['query'] ?? '');
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      return status == 200 ? _json(answer) : _json({'message': 'boom'}, status: status);
    }
    return _json({'message': 'Not Found'}, status: 404);
  }

  static http.Response _json(Object body, {int status = 200}) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}

/// Only `seerrSource` and `connectedSources` are read by the search screen and the detail screen.
class _FakeSources extends CatalogSourcesProvider {
  _FakeSources(this._seerr);

  final SeerrCatalogSource? _seerr;

  @override
  SeerrCatalogSource? get seerrSource => _seerr;

  @override
  List<CatalogSource> get connectedSources => const [];
}

class _FakeLibraryMatcher extends CatalogLibraryMatcher {
  _FakeLibraryMatcher(super.multiServer);

  @override
  Future<LibraryLookupResult> match(CatalogItem item) async => libraryLookupResult(const []);
}

Future<_Env> _pump(
  WidgetTester tester, {
  List<MediaItem> items = const [],
  required Map<String, dynamic> seerrBody,
  Duration delay = Duration.zero,
  int searchStatus = 200,
  bool linked = true,
  bool registerServer = true,
  SeerrProduct product = SeerrProduct.overseerr,
  MediaBackend backend = MediaBackend.plex,
  String serverId = _machine,
  List<MediaLibrary> libraries = const [],
}) async {
  TvDetectionService.debugSetAppleTVOverride(true);
  // Tall enough for every row of a test to be built.
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(1280, 2400);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final server = _FakeServer(serverIdValue: serverId, backend: backend, items: items);
  final manager = MultiServerManager();
  if (registerServer) manager.debugRegisterClientForTesting(server);
  final provider = testMultiServerProvider(manager);
  addTearDown(provider.dispose);

  final seerr = _Seerr(seerrBody, delay, searchStatus);
  final client = SeerrClient(
    SeerrSession(
      baseUrl: 'https://seerr.example.com',
      method: SeerrAuthMethod.local,
      identifier: 'a@b.c',
      secret: 'pw',
      cookie: 'cookie',
      userId: 7,
      permissions: SeerrPermission.admin,
      displayName: 'Alice',
      instanceLabel: 'Seerr',
      product: product,
      createdAt: 0,
    ),
    onSessionInvalidated: () {},
    httpClient: MockClient(seerr.handle),
  );
  addTearDown(client.dispose);
  final sources = _FakeSources(linked ? SeerrCatalogSource(client) : null);
  addTearDown(sources.dispose);
  final matcher = _FakeLibraryMatcher(provider);
  addTearDown(matcher.dispose);

  final hidden = HiddenLibrariesProvider();
  addTearDown(hidden.dispose);
  final librariesProvider = LibrariesProvider();
  addTearDown(librariesProvider.dispose);
  if (libraries.isNotEmpty) await librariesProvider.updateLibraryOrder(libraries);

  final key = GlobalKey<State<SearchScreen>>();
  final env = _Env(key, server, seerr);
  await tester.pumpWidget(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
          ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hidden),
          ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
          ChangeNotifierProvider<CatalogSourcesProvider>.value(value: sources),
          Provider<CatalogLibraryMatcher>.value(value: matcher),
        ],
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: MainScreenFocusScope(
            focusSidebar: () => env.sidebarFocusCalls++,
            sideNavigationWidth: 0,
            child: SearchScreen(key: key),
          ),
        ),
      ),
    ),
  );
  addTearDown(() async {
    // Dispose the search state (debounce, focus nodes) and let late answers land before the global reset.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
  await tester.pumpAndSettle();
  return env;
}

/// The media server: returns [items] whatever the query.
class _FakeServer implements MediaServerClient {
  _FakeServer({required this.serverIdValue, required this.items, this.backend = MediaBackend.plex});

  final String serverIdValue;
  final List<MediaItem> items;
  final List<String> queries = [];

  @override
  final MediaBackend backend;

  @override
  ServerId get serverId => ServerId(serverIdValue);

  @override
  String? get serverName => 'Server';

  @override
  ServerCapabilities get capabilities =>
      backend == MediaBackend.jellyfin ? ServerCapabilities.jellyfin : ServerCapabilities.plex;

  @override
  Future<List<MediaItem>> searchItems(
    String query, {
    int limit = 100,
    AbortController? abort,
    Set<String> excludedLibraryIds = const {},
  }) async {
    queries.add(query);
    abort?.throwIfAborted();
    return items;
  }

  @override
  Future<List<MediaPerson>> searchPeople(
    String query, {
    int limit = defaultPeopleSearchLimit,
    AbortController? abort,
    Set<String> excludedLibraryIds = const {},
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The Explore search source: one catalog title.
class _ExploreSource implements CatalogSource {
  @override
  CatalogSourceId get id => CatalogSourceId.trakt;

  @override
  String get displayName => 'Trakt';

  @override
  bool get supportsWatchlist => false;

  @override
  Future<List<CatalogItem>> search(String query, {int limit = 30}) async => [
    CatalogItem(source: id, kind: MediaKind.movie, title: 'Film Explorer', ids: const CatalogItemIds(tmdb: 1)),
  ];

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
