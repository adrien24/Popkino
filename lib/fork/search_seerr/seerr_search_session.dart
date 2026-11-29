// FORK: recherche-seerr — one Overseerr search session per search screen
//
// Starts the Overseerr `/search` (and, at most, one `/request`) next to the media-server search, waits at most
// [kForkSeerrExtraWait] after the servers answered, then merges. An answer that comes after the window is handed to the
// screen as a late addition. The typed text is never logged. See `docs/technique/recherche-seerr/plan.md`.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../media/media_item.dart';
import '../../media/search_hit.dart';
import '../../models/catalog/catalog_item.dart';
import '../../models/seerr/seerr_session.dart';
import '../../providers/catalog_sources_provider.dart';
import '../../services/catalog/seerr_catalog_source.dart';
import '../../services/data_aggregation_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/media_server_http_client.dart';
import '../recent_requests/recent_request.dart';
import '../recent_requests/recent_requests_repository.dart';
import 'seerr_search_badges.dart';
import 'seerr_search_entry.dart';
import 'seerr_search_merge.dart';

/// How long the merge waits for Overseerr once the media servers have answered.
const Duration kForkSeerrExtraWait = Duration(seconds: 2);

/// What an Overseerr answer that came after the window adds to the list shown: rows ranked among themselves.
class ForkSeerrLate {
  final List<SearchHit> hits;
  final List<MediaItem> items;

  const ForkSeerrLate({required this.hits, required this.items});
}

/// Appends [late] to the list shown for [query]; returns false when it cannot (the screen moved on).
typedef ForkSeerrLateSink = bool Function(String query, ForkSeerrLate late);

/// The two calls the session makes; replaced in tests.
class ForkSeerrSearchBackend {
  final SeerrProduct product;

  /// The raw `/search` page and the catalog items the shared mapper produced from it.
  final Future<({Map<String, dynamic> json, List<CatalogItem> items})> Function(String query) search;

  /// The user's requests (cached by the repository); null on failure.
  final Future<List<ForkRecentRequest>?> Function() requests;

  const ForkSeerrSearchBackend({required this.product, required this.search, required this.requests});
}

enum _RequestsState { pending, ok, failed }

/// The state of one search (one [ForkSeerrSearch.start]).
class _Run {
  final int token;
  final ForkSeerrSearchBackend? backend;
  final Stopwatch watch;

  _Run(this.token, this.backend, this.watch);

  bool get enabled => backend != null;

  // `/search` leg.
  bool searchFinished = false;
  bool searchOk = false;
  int searchMs = 0;
  Map<String, dynamic>? json;
  List<CatalogItem>? items;
  final Completer<void> searchDone = Completer<void>();

  // `/request` leg (never awaited).
  _RequestsState requestsState = _RequestsState.pending;
  List<ForkRecentRequest>? requestList;

  /// The badge state recorded for this run, once the list was published.
  ForkSearchBadgeState? badges;

  int get ms => watch.elapsedMilliseconds;
}

class ForkSeerrSearch {
  /// Replaces the source and repository calls in tests.
  @visibleForTesting
  static ForkSeerrSearchBackend? debugBackend;

  int _token = 0;
  _Run? _run;

  /// The last two recorded badge states, oldest first.
  final List<ForkSearchBadgeState> _states = [];

  /// Starts the Overseerr legs of a search, without waiting for anything.
  void start(BuildContext context, String query) {
    final token = ++_token;
    final backend = debugBackend ?? _backendOf(context);
    final run = _Run(token, backend, clock.stopwatch()..start());
    _run = run;
    appLogger.d('[recherche-seerr] start seerr=${backend == null ? 'off' : 'on'}');
    if (backend == null) return;
    unawaited(_runSearch(run, backend, query));
    unawaited(_runRequests(run, backend));
  }

  ForkSeerrSearchBackend? _backendOf(BuildContext context) {
    final SeerrCatalogSource? source = context.read<CatalogSourcesProvider?>()?.seerrSource;
    if (source == null) return null;
    final client = source.client;
    return ForkSeerrSearchBackend(
      product: client.session.product,
      search: (query) async {
        final (page, json) = await client.searchWithJsonForFork(query);
        return (json: json, items: await source.catalogItemsForFork(page));
      },
      requests: () => ForkRecentRequestsRepository.of(client).requestsForFork(),
    );
  }

  Future<void> _runSearch(_Run run, ForkSeerrSearchBackend backend, String query) async {
    try {
      final answer = await backend.search(query);
      run.json = answer.json;
      run.items = answer.items;
      run.searchOk = true;
      run.searchMs = run.ms;
      appLogger.d('[recherche-seerr] seerr ok ${run.searchMs} ms titles=${answer.items.length}');
    } catch (e) {
      run.searchMs = run.ms;
      appLogger.d('[recherche-seerr] seerr failed ${run.searchMs} ms ${e.runtimeType}');
    } finally {
      run.searchFinished = true;
      run.searchDone.complete();
    }
  }

  Future<void> _runRequests(_Run run, ForkSeerrSearchBackend backend) async {
    try {
      final list = await backend.requests();
      if (list == null) {
        run.requestsState = _RequestsState.failed;
        appLogger.d('[recherche-seerr] requests failed ${run.ms} ms');
      } else {
        run.requestList = list;
        run.requestsState = _RequestsState.ok;
        appLogger.d('[recherche-seerr] requests ok ${run.ms} ms');
      }
    } catch (_) {
      run.requestsState = _RequestsState.failed;
      appLogger.d('[recherche-seerr] requests failed ${run.ms} ms');
    }
  }

  /// Merges the Overseerr titles into [server]; never waits more than [kForkSeerrExtraWait] for Overseerr.
  Future<SearchAggregationResult> merge(
    String query,
    SearchAggregationResult server, {
    required AbortController abort,
    required ForkSeerrLateSink onLate,
  }) async {
    final run = _run;
    final backend = run?.backend;
    if (run == null || backend == null) {
      // Overseerr is not linked: no await, nothing to wait for (CA20).
      _record(ForkSearchBadgeState(query: query, enabled: false));
      appLogger.i(
        '[recherche-seerr] list mode=off server=${run?.ms ?? 0} rows=${server.hits.length} '
        'serverRows=${server.hits.length} requests=none',
      );
      return server;
    }

    final serverMs = run.ms;
    var onTime = run.searchFinished;
    if (!onTime) {
      final done = Completer<bool>();
      final timer = Timer(kForkSeerrExtraWait, () {
        if (!done.isCompleted) done.complete(false);
      });
      unawaited(
        run.searchDone.future.then((_) {
          if (!done.isCompleted) done.complete(true);
        }),
      );
      unawaited(
        abort.trigger.then((_) {
          if (!done.isCompleted) done.complete(true);
        }),
      );
      try {
        onTime = await done.future;
      } finally {
        timer.cancel();
      }
    }
    abort.throwIfAborted();
    final waited = run.ms - serverMs;

    if (onTime && run.searchOk) {
      final entries = parseSeerrSearchEntries(run.json!, run.items!, myRequests: run.requestList);
      final merged = mergeSeerrSearch(
        server,
        entries,
        query: query,
        product: backend.product,
        mode: ForkSeerrMergeMode.mixed,
      );
      final state = ForkSearchBadgeState(
        query: query,
        enabled: true,
        partialServerKeys: merged.partialServerKeys,
        seerrRowBadges: merged.seerrRowBadges,
      );
      run.badges = state;
      _record(state);
      final s = merged.stats;
      appLogger.i(
        '[recherche-seerr] list mode=mixed server=$serverMs seerr=${run.searchMs} waited=$waited '
        'rows=${merged.result.hits.length} serverRows=${server.hits.length} seerrRows=${s.seerrRows} '
        'dedupLink=${s.dedupLink} dedupTitle=${s.dedupTitle} hiddenAvailable=${s.hiddenAvailable} '
        'partial=${merged.partialServerKeys.length} linked=${s.linked}/${s.available} '
        'requests=${_requestsLabel(run)}',
      );
      return merged.result;
    }

    // Seerr failed or the window elapsed: every server title reads "Available" (CA21).
    final state = ForkSearchBadgeState(query: query, enabled: true);
    run.badges = state;
    _record(state);
    final seerr = onTime ? 'error' : 'late';
    appLogger.i(
      '[recherche-seerr] list mode=server-only server=$serverMs seerr=$seerr waited=$waited '
      'rows=${server.hits.length} serverRows=${server.hits.length} requests=${_requestsLabel(run)}',
    );
    if (!onTime) {
      unawaited(
        run.searchDone.future.then((_) {
          try {
            _lateArrived(run, backend, query, server, onLate);
          } catch (e) {
            appLogger.d('[recherche-seerr] late failed ${e.runtimeType}');
          }
        }),
      );
    }
    return server;
  }

  /// The `/search` answer came after the window: appended to the list when the screen still shows [query].
  void _lateArrived(
    _Run run,
    ForkSeerrSearchBackend backend,
    String query,
    SearchAggregationResult server,
    ForkSeerrLateSink onLate,
  ) {
    if (!run.searchOk) return;
    final entries = parseSeerrSearchEntries(run.json!, run.items!, myRequests: run.requestList);
    final merged = mergeSeerrSearch(
      server,
      entries,
      query: query,
      product: backend.product,
      mode: ForkSeerrMergeMode.late,
    );
    final s = merged.stats;
    final summary =
        'late seerr=${run.searchMs} +${s.seerrRows} rows partial=${merged.partialServerKeys.length} '
        'linked=${s.linked}/${s.available}';

    var applied = false;
    if (run.token == _token) {
      applied = onLate(query, ForkSeerrLate(hits: merged.lateHits, items: merged.lateItems));
    }
    if (applied) {
      final before = run.badges;
      if (before != null) {
        final after = before.withLate(
          partialServerKeys: merged.partialServerKeys,
          seerrRowBadges: merged.seerrRowBadges,
        );
        run.badges = after;
        final i = _states.indexWhere((st) => identical(st, before));
        if (i >= 0) {
          _states[i] = after;
        } else {
          _record(after);
        }
      }
    }
    appLogger.i('[recherche-seerr] $summary ${applied ? 'applied' : 'stale'}');
  }

  /// Ignores the search in flight: no late addition. Recorded badge states stay, the list shown may still be the
  /// previous one.
  void cancel() {
    _token++;
  }

  /// The badges of the list showing [shownQuery], among the last two recorded states.
  ForkSearchBadgeState badgesFor(String shownQuery) {
    for (final state in _states.reversed) {
      if (state.query == shownQuery) return state;
    }
    return ForkSearchBadgeState.off;
  }

  void _record(ForkSearchBadgeState state) {
    _states.removeWhere((s) => s.query == state.query);
    _states.add(state);
    while (_states.length > 2) {
      _states.removeAt(0);
    }
  }

  static String _requestsLabel(_Run run) => switch (run.requestsState) {
    _RequestsState.pending => 'pending',
    _RequestsState.ok => 'ok',
    _RequestsState.failed => 'failed',
  };
}
