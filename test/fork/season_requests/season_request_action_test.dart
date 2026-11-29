// FORK: demande-saisons-manquantes — tests of forkSeasonRequestAction / forkWithSeasonRequest (real sheet, SeerrClient on a MockClient)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:plezy/focus/focusable_action_bar.dart';
import 'package:plezy/fork/recent_requests/recent_requests_repository.dart';
import 'package:plezy/fork/season_requests/season_request_action.dart';
import 'package:plezy/fork/season_requests/season_request_controller.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/providers/catalog_sources_provider.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';
import 'package:plezy/widgets/app_icon.dart';
import 'package:plezy/utils/external_ids.dart';
import 'package:plezy/widgets/overlay_sheet.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/media_items.dart';
import '../../test_helpers/theme.dart';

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

class _FakeServerClient implements MediaServerClient {
  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async => const ExternalIds(tmdb: 1399);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSources extends ChangeNotifier implements CatalogSourcesProvider {
  SeerrCatalogSource? source;

  _FakeSources(this.source);

  @override
  SeerrCatalogSource? get seerrSource => source;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingRepository extends ForkRecentRequestsRepository {
  int invalidations = 0;

  _CountingRepository(super.client);

  @override
  void invalidateList() {
    invalidations++;
    super.invalidateList();
  }
}

Widget _button(
  FocusableActionBuildState state, {
  required Widget icon,
  required VoidCallback? onPressed,
  String? tooltip,
  Color? foregroundColor,
}) => IconButton(onPressed: onPressed, icon: icon, tooltip: tooltip);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> posts;
  late bool failPost;
  late SeerrClient client;
  late SeerrCatalogSource source;
  late _FakeSources sources;
  late ForkSeasonRequestController controller;
  late _CountingRepository repository;
  final item = testMediaItem(id: 'show-1', kind: MediaKind.show, title: 'Show', serverId: 'srvA');

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
    posts = [];
    failPost = false;
    client = SeerrClient(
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
        switch (request.url.path) {
          case '/api/v1/settings/public':
            return _json({'initialized': true, 'partialRequestsEnabled': true});
          case '/api/v1/service/sonarr':
            return _json(<Object>[]);
          case '/api/v1/tv/1399':
            return _json(_partialTv);
          case '/api/v1/request':
            posts.add(request.body);
            if (failPost) return _json({'message': 'boom'}, status: 500);
            return _json({'id': 10, 'status': 1}, status: 201);
        }
        return _json({'message': 'Not Found'}, status: 404);
      }),
    );
    source = SeerrCatalogSource(client);
    sources = _FakeSources(source);
    controller = ForkSeasonRequestController();
    repository = _CountingRepository(client);
    ForkRecentRequestsRepository.debugOverride = (_) => repository;
  });

  tearDown(() {
    ForkRecentRequestsRepository.debugOverride = null;
    controller.dispose();
    source.dispose();
    client.dispose();
  });

  final visit = Object();

  Widget app({bool withController = true, bool Function()? isAlive}) {
    return MultiProvider(
      providers: [
        if (withController) ChangeNotifierProvider<ForkSeasonRequestController>.value(value: controller),
        ChangeNotifierProvider<CatalogSourcesProvider>.value(value: sources),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [testMonoTokens]),
        home: OverlaySheetHost(
          canPop: true,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                final fork = forkSeasonRequestAction(
                  context,
                  item,
                  visit: visit,
                  isAlive: isAlive ?? () => true,
                  offline: false,
                  serverClient: _FakeServerClient(),
                  button: _button,
                );
                return FocusableActionBar(
                  actions: [
                    FocusableAction(
                      debugLabel: 'first',
                      autofocus: true,
                      onPressed: () {},
                      builder: (c, s) => IconButton(onPressed: () {}, icon: const Icon(Icons.play_arrow)),
                    ),
                    ?fork,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

  Future<void> pumpVisible(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  testWidgets('no action without a controller', (tester) async {
    await tester.pumpWidget(app(withController: false));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byTooltip(t.seerr.request), findsNothing);
  });

  testWidgets('no action while loading, then it appears at the end and focus stays on the first action', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    // Loading: nothing yet.
    expect(find.byTooltip(t.seerr.request), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byTooltip(t.seerr.request), findsOneWidget);
    expect(focusLabel(), 'first');
    final play = tester.getCenter(find.byIcon(Icons.play_arrow));
    final request = tester.getCenter(find.byTooltip(t.seerr.request));
    expect(play.dx, lessThan(request.dx));
    final icon = tester.widget<AppIcon>(
      find.descendant(of: find.byTooltip(t.seerr.request), matching: find.byType(AppIcon)),
    );
    expect(icon.icon, Symbols.notifications_rounded);
    expect(find.byIcon(Symbols.download_rounded), findsNothing);
  });

  testWidgets('OK opens the sheet; Back closes it without POST, refocuses the button and invalidates the list', (
    tester,
  ) async {
    await pumpVisible(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focusLabel(), 'fork_season_request');

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('Season 2'), findsOneWidget);
    expect(find.text('Show'), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Season 2'), findsNothing);
    expect(posts, isEmpty);
    expect(repository.invalidations, 1);
    expect(focusLabel(), 'fork_season_request');
  });

  testWidgets('a validated request posts the checked season, confirms, keeps the button and focus', (tester) async {
    await pumpVisible(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Season 2'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Request'));
    await tester.pumpAndSettle();

    expect(posts, hasLength(1));
    expect((jsonDecode(posts.single) as Map<String, dynamic>)['seasons'], [2]);
    expect(find.text(t.seerr.requestSubmitted), findsOneWidget);
    expect(find.byTooltip(t.seerr.request), findsOneWidget);
    expect(repository.invalidations, 1);
    expect(focusLabel(), 'fork_season_request');
  });

  testWidgets('a failed POST shows the error in the sheet and leaves it usable', (tester) async {
    failPost = true;
    await pumpVisible(tester);
    await tester.tap(find.byTooltip(t.seerr.request));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Season 2'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Request'));
    await tester.pumpAndSettle();

    expect(posts, hasLength(1));
    expect(find.textContaining('boom'), findsWidgets);
    expect(find.text('Season 2'), findsOneWidget);
    expect(repository.invalidations, 0);
  });

  testWidgets('nothing opens when the source was disconnected before the press', (tester) async {
    await pumpVisible(tester);
    sources.source = null;
    await tester.tap(find.byTooltip(t.seerr.request));
    await tester.pumpAndSettle();
    expect(find.text('Season 2'), findsNothing);
    expect(repository.invalidations, 0);
  });

  group('forkWithSeasonRequest', () {
    final a = FocusableAction(debugLabel: 'a', onPressed: () {});
    final b = FocusableAction(debugLabel: 'b', onPressed: () {});
    final fork = FocusableAction(debugLabel: 'fork_season_request', onPressed: () {});

    Future<List<FocusableAction>> run(
      WidgetTester tester, {
      required List<FocusableAction> actions,
      required List<FocusableAction> all,
      required FocusableAction? forkAction,
      required bool Function(List<FocusableAction>) fits,
    }) async {
      late List<FocusableAction> result;
      await tester.pumpWidget(
        ChangeNotifierProvider<ForkSeasonRequestController>.value(
          value: controller,
          child: Builder(
            builder: (context) {
              result = forkWithSeasonRequest(
                context,
                actions,
                allActions: all,
                fork: forkAction,
                fits: fits,
                visit: visit,
              );
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('inserts before ⋮ when the full row fits', (tester) async {
      final more = FocusableAction(debugLabel: forkDetailMoreActionLabel, onPressed: () {});
      final all = [a, b, more];
      final r = await run(tester, actions: all, all: all, forkAction: fork, fits: (_) => true);
      expect(r, [a, b, fork, more]);
      expect(all, [a, b, more]);
    });

    testWidgets('no ⋮: appended at the end', (tester) async {
      final all = [a, b];
      final r = await run(tester, actions: all, all: all, forkAction: fork, fits: (_) => true);
      expect(r, [a, b, fork]);
      expect(all, [a, b]);
    });

    testWidgets('no fork action: unchanged', (tester) async {
      final all = [a, b];
      final r = await run(tester, actions: all, all: all, forkAction: null, fits: (_) => true);
      expect(identical(r, all), isTrue);
    });

    testWidgets('compact row: no addition', (tester) async {
      final all = [a, b];
      final compact = [a];
      final r = await run(tester, actions: compact, all: all, forkAction: fork, fits: (_) => true);
      expect(identical(r, compact), isTrue);
    });

    testWidgets('not enough width: no addition', (tester) async {
      final all = [a, b];
      final r = await run(tester, actions: all, all: all, forkAction: fork, fits: (_) => false);
      expect(identical(r, all), isTrue);
    });
  });
}
