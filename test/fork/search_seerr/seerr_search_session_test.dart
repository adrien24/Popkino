// FORK: recherche-seerr — tests for the search session (parallel legs, 2 s window, late addition, journal).
//
// Every test runs under the simulated clock of `testWidgets`: nothing waits for real, and the framework fails a test
// that leaves a timer pending.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:plezy/exceptions/media_server_exceptions.dart';
import 'package:plezy/fork/recent_requests/recent_request.dart';
import 'package:plezy/fork/recent_requests/recent_request_badge.dart';
import 'package:plezy/fork/search_seerr/seerr_search_session.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/search_hit.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/data_aggregation_service.dart';
import 'package:plezy/utils/app_logger.dart' as logging;
import 'package:plezy/utils/media_server_http_client.dart';

import '../../test_helpers/media_items.dart';

const _secret = 'zzsecretquery';

/// Controls the two legs: each call hands out a completer the test resolves when it wants.
class _Backend {
  final searchCalls = <String>[];
  var requestsCalls = 0;
  final search = Completer<({Map<String, dynamic> json, List<CatalogItem> items})>();
  final requests = Completer<List<ForkRecentRequest>?>();

  ForkSeerrSearchBackend get backend => ForkSeerrSearchBackend(
    product: SeerrProduct.overseerr,
    search: (q) {
      searchCalls.add(q);
      return search.future;
    },
    requests: () {
      requestsCalls++;
      return requests.future;
    },
  );

  /// `Alpha Show` (tv, partially available, linked to the server show 7) and `Alpha Requested` (movie, requested,
  /// not on the server).
  void answer() => search.complete(_answer());
}

({Map<String, dynamic> json, List<CatalogItem> items}) _answer() {
  final json = <String, dynamic>{
    'results': [
      {
        'id': 11,
        'mediaType': 'tv',
        'name': 'Alpha Show',
        'mediaInfo': {'status': 4, 'ratingKey': '7'},
      },
      {
        'id': 12,
        'mediaType': 'movie',
        'title': 'Alpha Requested',
        'mediaInfo': {'status': 3},
      },
    ],
  };
  final items = [
    const CatalogItem(
      source: CatalogSourceId.seerr,
      kind: MediaKind.show,
      title: 'Alpha Show',
      year: 2020,
      ids: CatalogItemIds(tmdb: 11),
    ),
    const CatalogItem(
      source: CatalogSourceId.seerr,
      kind: MediaKind.movie,
      title: 'Alpha Requested',
      year: 2020,
      ids: CatalogItemIds(tmdb: 12),
    ),
  ];
  return (json: json, items: items);
}

final _show = testMediaItem(id: '7', title: 'Alpha Show', kind: MediaKind.show, year: 2020, serverId: 's1');

SearchAggregationResult _server() => (
  hits: <SearchHit>[MediaSearchHit(_show)],
  candidates: <MediaItem>[_show],
  people: const [],
  succeededServerIds: const <String>{'s1'},
  cancelledServerIds: const <String>{},
  failedServerIds: const <String>{},
);

class _AllFilter extends LogFilter {
  @override
  bool shouldLog(LogEvent event) => true;
}

class _Harness {
  final WidgetTester tester;
  final session = ForkSeerrSearch();
  final fake = _Backend();
  late final BuildContext context;
  final late_ = <ForkSeerrLate>[];
  var lateAnswer = true;

  _Harness(this.tester);

  Future<void> setUp() async {
    await tester.pumpWidget(const SizedBox());
    context = tester.element(find.byType(SizedBox));
    ForkSeerrSearch.debugBackend = fake.backend;
    addTearDown(() => ForkSeerrSearch.debugBackend = null);
  }

  bool onLate(String query, ForkSeerrLate late) {
    late_.add(late);
    return lateAnswer;
  }

  final List<SearchAggregationResult> _box = [];
  final List<Object> _errors = [];
  SearchAggregationResult? get result => _box.isEmpty ? null : _box.single;
  Object? get error => _errors.isEmpty ? null : _errors.single;

  /// Starts a search and merges it right away (the media servers answer at once).
  void mergeNow(AbortController abort, {String query = 'alpha'}) {
    session.start(context, query);
    session.merge(query, _server(), abort: abort, onLate: onLate).then(_box.add, onError: _errors.add);
  }
}

/// Records the journal as (level, message) for the length of a test.
class _Logs extends LogOutput {
  final events = <(Level, String)>[];

  _Logs(WidgetTester tester) {
    final original = logging.appLogger;
    logging.appLogger = Logger(printer: SimplePrinter(), output: this, filter: _AllFilter());
    addTearDown(() => logging.appLogger = original);
  }

  @override
  void output(OutputEvent event) => events.add((event.level, event.origin.message.toString()));

  List<String> get lines => [for (final e in events) e.$2];

  List<String> at(Level level) => [
    for (final e in events)
      if (e.$1 == level) e.$2,
  ];
}

void main() {
  testWidgets('Overseerr answers before the media servers: mixed, no wait', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    h.session.start(h.context, 'alpha');
    h.fake.answer();
    await tester.pump();

    final merged = await h.session.merge('alpha', _server(), abort: AbortController(), onLate: h.onLate);

    expect(merged.hits.length, 2);
    expect(h.late_, isEmpty);
    expect(h.session.badgesFor('alpha').enabled, isTrue);
  });

  testWidgets('Overseerr answers 1.9 s after the servers: mixed', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    h.mergeNow(AbortController());
    await tester.pump(const Duration(milliseconds: 1900));
    expect(h.result, isNull);
    h.fake.answer();
    await tester.pump();

    expect(h.result!.hits.length, 2);
    expect(h.late_, isEmpty);
    final badges = h.session.badgesFor('alpha');
    expect(badges.partialServerKeys, {_show.globalKey});
    expect(badges.seerrRowBadges.values.single, ForkRequestBadge.requested);
  });

  testWidgets('Overseerr answers 2.1 s after: server-only, then one late addition', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final server = _server();
    h.session.start(h.context, 'alpha');
    SearchAggregationResult? result;
    unawaited(h.session.merge('alpha', server, abort: AbortController(), onLate: h.onLate).then((r) => result = r));

    await tester.pump(const Duration(milliseconds: 2000));
    expect(identical(result, server), isTrue);
    expect(h.session.badgesFor('alpha').enabled, isTrue);
    expect(h.session.badgesFor('alpha').partialServerKeys, isEmpty);
    expect(h.late_, isEmpty);

    await tester.pump(const Duration(milliseconds: 100));
    h.fake.answer();
    await tester.pump();

    expect(h.late_, hasLength(1));
    expect(h.late_.single.items.single.title, 'Alpha Requested');
    expect(h.late_.single.hits, hasLength(1));
    final badges = h.session.badgesFor('alpha');
    expect(badges.partialServerKeys, {_show.globalKey});
    expect(badges.seerrRowBadges.values.single, ForkRequestBadge.requested);
  });

  testWidgets('/search fails: server-only, no late addition, badges enabled', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final server = _server();
    h.session.start(h.context, 'alpha');
    SearchAggregationResult? result;
    unawaited(h.session.merge('alpha', server, abort: AbortController(), onLate: h.onLate).then((r) => result = r));

    await tester.pump(const Duration(milliseconds: 500));
    h.fake.search.completeError(StateError('boom'));
    await tester.pump();

    expect(identical(result, server), isTrue);
    expect(h.late_, isEmpty);
    expect(h.session.badgesFor('alpha').enabled, isTrue);
    expect(h.session.badgesFor('alpha').seerrRowBadges, isEmpty);
  });

  testWidgets('no Overseerr source: no timer, no call, same result', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    final session = ForkSeerrSearch();
    final server = _server();

    session.start(context, 'alpha');
    final result = await session.merge('alpha', server, abort: AbortController(), onLate: (_, _) => true);

    expect(identical(result, server), isTrue);
    expect(session.badgesFor('alpha').enabled, isFalse);
    expect(session.badgesFor('alpha').query, 'alpha');
  });

  testWidgets('the request list is never awaited', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final logs = _Logs(tester);
    h.mergeNow(AbortController());
    await tester.pump(const Duration(milliseconds: 300));
    h.fake.answer();
    await tester.pump();

    expect(h.result, isNotNull);
    expect(logs.lines.where((l) => l.contains('list mode=mixed')).single, contains('requests=pending'));

    // Resolving it afterwards changes nothing and does not throw.
    h.fake.requests.complete(const []);
    await tester.pump();
  });

  testWidgets('a request list already there is used', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final logs = _Logs(tester);
    h.fake.requests.complete(const []);
    h.mergeNow(AbortController());
    await tester.pump();
    h.fake.answer();
    await tester.pump();

    expect(logs.lines.where((l) => l.contains('list mode=mixed')).single, contains('requests=ok'));
  });

  testWidgets('cancel then arrival: no late addition (CA12)', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final logs = _Logs(tester);
    h.mergeNow(AbortController());
    await tester.pump(const Duration(milliseconds: 2100));
    h.session.cancel();
    h.fake.answer();
    await tester.pump();

    expect(h.late_, isEmpty);
    expect(logs.lines.where((l) => l.contains('late seerr=')).single, endsWith('stale'));
    // The badges of the list still shown are kept.
    expect(h.session.badgesFor('alpha').enabled, isTrue);
  });

  testWidgets('a new search makes the previous late answer stale', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    h.mergeNow(AbortController());
    await tester.pump(const Duration(milliseconds: 2100));
    h.session.start(h.context, 'alpha beta');
    h.fake.answer();
    await tester.pump();

    expect(h.late_, isEmpty);
  });

  testWidgets('a late sink that refuses leaves the badges unchanged', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final logs = _Logs(tester);
    h.lateAnswer = false;
    h.mergeNow(AbortController());
    await tester.pump(const Duration(milliseconds: 2100));
    final before = h.session.badgesFor('alpha');
    h.fake.answer();
    await tester.pump();

    expect(h.late_, hasLength(1));
    expect(identical(h.session.badgesFor('alpha'), before), isTrue);
    expect(before.partialServerKeys, isEmpty);
    expect(logs.lines.where((l) => l.contains('late seerr=')).single, endsWith('stale'));
  });

  testWidgets('abort during the window throws a cancellation, without waiting for the timer', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final abort = AbortController();
    h.mergeNow(abort);
    await tester.pump(const Duration(milliseconds: 500));
    abort.abort();
    await tester.pump();

    expect(h.error, isA<MediaServerHttpException>());
    expect((h.error! as MediaServerHttpException).isCancellation, isTrue);
    expect(h.late_, isEmpty);
  });

  testWidgets('badgesFor looks at the last two queries', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    expect(h.session.badgesFor('alpha').enabled, isFalse);

    h.mergeNow(AbortController(), query: 'alpha');
    h.fake.answer();
    await tester.pump();
    final alpha = h.session.badgesFor('alpha');
    expect(alpha.enabled, isTrue);

    // A second search starts while 'alpha' is still shown: its badges stay.
    h.session.start(h.context, 'beta');
    expect(identical(h.session.badgesFor('alpha'), alpha), isTrue);
    expect(h.session.badgesFor('beta').enabled, isFalse);
    await tester.pump();

    // Once 'beta' is published both are kept; a third query evicts the oldest.
    h.mergeNow(AbortController(), query: 'beta');
    await tester.pump();
    expect(h.session.badgesFor('alpha').enabled, isTrue);
    expect(h.session.badgesFor('beta').enabled, isTrue);
    h.mergeNow(AbortController(), query: 'gamma');
    await tester.pump();
    expect(h.session.badgesFor('alpha').enabled, isFalse);
    expect(h.session.badgesFor('gamma').enabled, isTrue);
  });

  testWidgets('journal lines carry the right level and never the typed text', (tester) async {
    final h = _Harness(tester);
    await h.setUp();
    final logs = _Logs(tester);

    h.mergeNow(AbortController(), query: _secret);
    await tester.pump(const Duration(milliseconds: 2100));
    h.fake.requests.complete(const []);
    h.fake.answer();
    await tester.pump();

    final debug = logs.at(Level.debug);
    final info = logs.at(Level.info);
    expect(debug.any((l) => l.contains('[recherche-seerr] start seerr=on')), isTrue);
    expect(debug.any((l) => l.contains('[recherche-seerr] seerr ok ') && l.contains('titles=2')), isTrue);
    expect(debug.any((l) => l.contains('[recherche-seerr] requests ok')), isTrue);
    expect(info.any((l) => l.contains('[recherche-seerr] list mode=server-only') && l.contains('seerr=late')), isTrue);
    expect(info.any((l) => l.contains('[recherche-seerr] late seerr=') && l.contains('applied')), isTrue);
    for (final line in logs.lines) {
      expect(line, isNot(contains(_secret)));
    }
  });
}
