// FORK: demande-saisons-manquantes — the real detail screen with the "Request" button (TV mode, fake servers and Seerr)
//
// CA1c: the Fire Stick (AFTMA08C15) reports `wm size` 1920x1080 (override of the 3840x2160 panel) and `wm density`
// 320 (physical, no override), i.e. a device pixel ratio of 2.0: 960x540 logical pixels.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/focus/focusable_action_bar.dart';
import 'package:drift/native.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/fork/season_requests/season_request_controller.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/library_query.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_rating.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/media/server_capabilities.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/providers/catalog_sources_provider.dart';
import 'package:plezy/providers/multi_server_provider.dart';
import 'package:plezy/screens/media_detail_screen.dart';
import 'package:plezy/services/catalog/catalog_source.dart';
import 'package:plezy/services/catalog/library_watchlist_candidates.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';
import 'package:plezy/providers/download_provider.dart';
import 'package:plezy/providers/offline_watch_provider.dart';
import 'package:plezy/services/download_manager_service.dart';
import 'package:plezy/services/download_storage_service.dart';
import 'package:plezy/services/jellyfin_api_cache.dart';
import 'package:plezy/services/multi_server_manager.dart';
import 'package:plezy/services/offline_watch_sync_service.dart';
import 'package:plezy/services/plex_api_cache.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/external_ids.dart';
import 'package:plezy/utils/media_server_http_client.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/media_items.dart';
import '../../test_helpers/multi_server_fixtures.dart';
import '../../test_helpers/prefs.dart';
import '../../test_helpers/profile_navigation.dart';

http.Response _json(Object body, {int status = 200}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

final Map<String, dynamic> _partialTv = {
  'id': 1399,
  'name': 'Show',
  'seasons': [
    {'seasonNumber': 1, 'episodeCount': 10, 'name': 'Season 1'},
    {'seasonNumber': 2, 'episodeCount': 10, 'name': 'Season 2'},
  ],
  'mediaInfo': {
    'status': 4,
    'status4k': 1,
    'seasons': [
      {'seasonNumber': 1, 'status': 5, 'status4k': 1},
    ],
    'requests': <Object>[],
  },
};

class _FakeServer implements MediaServerClient {
  _FakeServer(this.show, {required this.backend, this.onDeck, this.trailer});

  final MediaItem show;
  final MediaItem? onDeck;
  final MediaItem? trailer;
  int externalIdReads = 0;

  @override
  final MediaBackend backend;

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  ServerCapabilities get capabilities =>
      backend == MediaBackend.plex ? ServerCapabilities.plex : ServerCapabilities.jellyfin;

  @override
  Future<({MediaItem? item, MediaItem? onDeckEpisode})> fetchItemWithOnDeck(
    String id, {
    void Function(MediaItem item)? onItemReady,
  }) async {
    onItemReady?.call(show);
    return (item: show, onDeckEpisode: onDeck);
  }

  @override
  Future<MediaSourceInfo?> fetchCachedMediaSourceInfo(
    String itemId, {
    int mediaIndex = 0,
    String? mediaSourceId,
    String? preferredVersionSignature,
  }) async => null;

  @override
  Future<MediaItem?> fetchItem(String id) async => show;

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async => const [];

  @override
  Future<LibraryPage<MediaItem>> fetchChildrenPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async => LibraryPage(items: const <MediaItem>[], totalCount: 0, offset: start ?? 0);

  @override
  Future<List<MediaHub>> fetchRelatedHubs(String id, {int count = 10}) async => const [];

  @override
  Future<List<MediaItem>> fetchExtras(String id) async => [?trailer];

  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async {
    externalIdReads++;
    return const ExternalIds(tmdb: 1399);
  }

  @override
  String thumbnailUrl(String? path, {int? width, int? height, bool cover = true}) => '';

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTracker implements CatalogSource {
  @override
  bool get supportsWatchlist => true;

  @override
  Future<void> ensureWatchlistLoaded() async {}

  @override
  bool? isOnWatchlist(MediaKind kind, CatalogItemIds ids) => false;

  @override
  Listenable get watchlistChanges => ValueNotifier<int>(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSources extends ChangeNotifier implements CatalogSourcesProvider {
  _FakeSources(this.seerr, {this.withTracker = false});

  final SeerrCatalogSource? seerr;
  final bool withTracker;
  final _tracker = _FakeTracker();

  @override
  SeerrCatalogSource? get seerrSource => seerr;

  @override
  List<CatalogSource> get watchlistCapableSources => withTracker ? [_tracker] : const [];

  @override
  Future<List<WatchlistCandidate>> watchlistCandidatesFor(MediaItem item, {required MediaServerClient? client}) async =>
      withTracker ? [(source: _tracker, ids: const CatalogItemIds(tmdb: 1399))] : const [];

  @override
  Stream<List<MediaRatingSource>> communityRatingsForLibraryItem(
    MediaItem item, {
    required MediaServerClient? client,
  }) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SeerrClient seerrClient;
  late SeerrCatalogSource seerrSource;
  late ForkSeasonRequestController controller;
  late List<String> requestedPaths;
  Completer<void>? tvGate;

  setUp(() {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    TvDetectionService.debugSetAppleTVOverride(true);
    LocaleSettings.setLocaleSync(AppLocale.en);
    requestedPaths = [];
    tvGate = null;
    seerrClient = SeerrClient(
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
        createdAt: 0,
      ),
      onSessionInvalidated: () {},
      httpClient: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/api/v1/tv/1399') {
          await tvGate?.future;
          return _json(_partialTv);
        }
        return _json({'message': 'Not Found'}, status: 404);
      }),
    );
    seerrSource = SeerrCatalogSource(seerrClient);
    controller = ForkSeasonRequestController();
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
    controller.dispose();
    seerrSource.dispose();
    seerrClient.dispose();
  });

  MediaItem showItem({MediaBackend backend = MediaBackend.plex, MediaKind kind = MediaKind.show}) => testMediaItem(
    id: 'show_1',
    backend: backend,
    kind: kind,
    title: 'The Show',
    serverId: 'server_1',
    serverName: 'Server',
  );

  Future<_FakeServer> pumpDetail(
    WidgetTester tester, {
    MediaBackend backend = MediaBackend.plex,
    MediaKind kind = MediaKind.show,
    bool offline = false,
    bool full = false,
    Size logicalSize = const Size(1920, 1080),
    double pixelRatio = 1,
  }) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = logicalSize * pixelRatio;
    tester.view.devicePixelRatio = pixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final show = showItem(backend: backend, kind: kind);
    final onDeck = testMediaItem(
      id: 'ep_1012',
      backend: backend,
      kind: MediaKind.episode,
      title: 'Long episode',
      index: 12,
      parentIndex: 10,
      viewOffsetMs: full ? 60000 : null,
      grandparentId: show.id,
      serverId: 'server_1',
      serverName: 'Server',
    );
    final trailer = testMediaItem(
      id: 'trailer_1',
      backend: backend,
      kind: MediaKind.clip,
      title: 'Trailer',
      serverId: 'server_1',
      raw: const {'ExtraType': 'Trailer'},
    );
    final server = _FakeServer(show, backend: backend, onDeck: full ? onDeck : null, trailer: full ? trailer : null);
    final multi = testMultiServer(clients: [server]).provider;
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    PlexApiCache.initialize(database);
    JellyfinApiCache.initialize(database);
    final downloadManager = DownloadManagerService(
      database: database,
      storageService: DownloadStorageService.instance,
      clientResolver: (serverId, {clientScopeId}) => null,
    )..recoveryFuture = Future<void>.value();
    final downloads = DownloadProvider.forTesting(downloadManager: downloadManager, database: database);
    await tester.runAsync(downloads.ensureInitialized);
    final offlineWatch = OfflineWatchSyncService(database: database, serverManager: MultiServerManager());
    final offlineWatchProvider = OfflineWatchProvider(syncService: offlineWatch, downloadProvider: downloads);
    addTearDown(() async {
      offlineWatchProvider.dispose();
      downloads.dispose();
      downloadManager.dispose();
      offlineWatch.dispose();
      await database.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multi),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloads),
            ChangeNotifierProvider<OfflineWatchSyncService>.value(value: offlineWatch),
            ChangeNotifierProvider<OfflineWatchProvider>.value(value: offlineWatchProvider),
            ChangeNotifierProvider<CatalogSourcesProvider>.value(value: _FakeSources(seerrSource, withTracker: full)),
            ChangeNotifierProvider<ForkSeasonRequestController>.value(value: controller),
          ],
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark),
            home: withProfileNavigationScope(
              child: MediaDetailScreen(metadata: show, isOffline: offline),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
    return server;
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;
  Finder requestButton() => find.byTooltip(t.seerr.request);

  double? focusCenterX() {
    final box = FocusManager.instance.primaryFocus?.context?.findRenderObject();
    if (box is! RenderBox) return null;
    return box.localToGlobal(box.size.center(Offset.zero)).dx;
  }

  Future<void> walkLeftToFirst(WidgetTester tester) async {
    for (var i = 0; i < 12 && focusLabel() != 'play_button'; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }
  }

  Future<void> walkRightTo(WidgetTester tester, String label) async {
    for (var i = 0; i < 12 && focusLabel() != label; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(focusLabel(), label);
  }

  for (final backend in [MediaBackend.plex, MediaBackend.jellyfin]) {
    testWidgets('partial series (${backend.name}): the button sits right before ⋮, focus stays on Play', (
      tester,
    ) async {
      tvGate = Completer<void>();
      await pumpDetail(tester, backend: backend);
      expect(requestButton(), findsNothing);

      // Put the focus on Play, then let the answer arrive: the button shows up without moving it.
      tester.state<FocusableActionBarState>(find.byType(FocusableActionBar)).requestFocusOnFirst();
      await tester.pump();
      expect(focusLabel(), 'play_button');
      tvGate!.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(requestButton(), findsOneWidget);
      expect(requestedPaths.where((p) => p == '/api/v1/tv/1399'), hasLength(1));
      expect(focusLabel(), 'play_button');

      // RIGHT walks the row: the button comes right before ⋮, which stays the last stop (CA2).
      final stops = <String?>[focusLabel()];
      for (var i = 0; i < 10; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        if (stops.last != focusLabel()) stops.add(focusLabel());
      }
      expect(stops.sublist(stops.length - 2), ['fork_season_request', 'detail_more']);

      // LEFT walks back through the same stops (CA3), then RIGHT again.
      final before = stops[stops.length - 3];
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focusLabel(), 'fork_season_request');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focusLabel(), before);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(focusLabel(), 'fork_season_request');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(focusLabel(), 'detail_more');
    });

    testWidgets('partial series (${backend.name}): the focus follows ⋮ when the button arrives', (tester) async {
      tvGate = Completer<void>();
      await pumpDetail(tester, backend: backend);
      expect(requestButton(), findsNothing);

      final bar = tester.state<FocusableActionBarState>(find.byType(FocusableActionBar));
      bar.requestFocusOnFirst();
      await tester.pump();
      final playX = focusCenterX();
      await walkRightTo(tester, 'detail_more');
      final moreXBefore = focusCenterX();

      tvGate!.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(requestButton(), findsOneWidget);

      // CA4: the focus stayed on ⋮, which slid to the right; Play did not move.
      expect(focusLabel(), 'detail_more');
      expect(focusCenterX(), greaterThan(moreXBefore!));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(focusLabel(), 'fork_season_request');
      await walkLeftToFirst(tester);
      expect(focusLabel(), 'play_button');
      expect(focusCenterX(), playX);
    });
  }

  for (final kind in [MediaKind.movie, MediaKind.season, MediaKind.episode]) {
    testWidgets('${kind.name}: no button and no Seerr call', (tester) async {
      await pumpDetail(tester, kind: kind);
      expect(requestButton(), findsNothing);
      expect(requestedPaths, isEmpty);
    });
  }

  testWidgets('offline: no button, no server call, no Seerr call', (tester) async {
    final server = await pumpDetail(tester, offline: true);
    expect(requestButton(), findsNothing);
    expect(server.externalIdReads, 0);
    expect(requestedPaths, isEmpty);
  });

  testWidgets('CA1c: every other button plus a long resume label on a Fire Stick screen (960x540 logical)', (
    tester,
  ) async {
    await pumpDetail(tester, full: true, logicalSize: const Size(960, 540), pixelRatio: 2);
    // The row really is the fullest one: trailer, shuffle, download, watched, watchlist and ⋮ are all there.
    expect(find.text('S10E12'), findsWidgets);
    expect(find.byTooltip(t.tooltips.playTrailer), findsOneWidget);
    expect(find.byTooltip(t.tooltips.shufflePlay), findsOneWidget);
    expect(find.byTooltip(t.explore.addToWatchlist), findsOneWidget);
    expect(requestButton(), findsOneWidget);

    // The button sits to the left of ⋮ (CA1c).
    final requestX = tester.getCenter(requestButton()).dx;
    tester.state<FocusableActionBarState>(find.byType(FocusableActionBar)).requestFocusOnFirst();
    await tester.pump();
    await walkRightTo(tester, 'detail_more');
    expect(requestX, lessThan(focusCenterX()!));
  });
}
