// FORK: demande-saisons-manquantes — controller deciding, once per detail-screen visit, whether the "Request" button shows
//
// Everything is lazy: the controller does nothing on construction; the only entry point is [stateFor], called while a
// series detail screen builds. It never calls the network during the build: the work starts in a microtask, after the
// route-opening animation, and `notifyListeners()` is only called after an `await`. See
// `docs/technique/demande-saisons-manquantes/plan.md`.

import 'dart:async';
import 'dart:collection';

import 'package:clock/clock.dart';
import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../../media/media_item.dart';
import '../../media/media_item_types.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../services/catalog/seerr_catalog_source.dart';
import '../../services/seerr/seerr_client.dart';
import '../../services/seerr/seerr_exceptions.dart';
import '../../utils/app_logger.dart';
import '../../utils/external_ids.dart';
import 'season_request_availability.dart';

/// Visibility of the "Request" button for one detail-screen visit.
enum ForkSeasonRequestStatus { hidden, loading, visible }

/// What [ForkSeasonRequestController.stateFor] answers to the detail screen.
typedef ForkSeasonRequestVisitState = ({ForkSeasonRequestStatus status, int? tmdbId});

const Duration _idsTimeout = Duration(milliseconds: 2500);
const Duration _tvTimeout = Duration(seconds: 8);
const Duration _failureBackoff = Duration(seconds: 60);
const int _maxCachedIds = 200;

const ForkSeasonRequestVisitState _hidden = (status: ForkSeasonRequestStatus.hidden, tmdbId: null);

/// State of one visit (one detail-screen `State`).
class _Visit {
  final String key;
  final SeerrClient? client;
  final bool Function() isAlive;

  ForkSeasonRequestStatus status = ForkSeasonRequestStatus.loading;
  int? tmdbId;

  /// Set when this visit was replaced or abandoned: its pending work stops without notifying.
  bool abandoned = false;

  bool rowFullLogged = false;
  String? skipLogged;

  _Visit({required this.key, required this.client, required this.isAlive});

  /// A visit that only remembers that a skip reason was logged (no load was started).
  _Visit.skipped(this.isAlive) : key = '', client = null, status = ForkSeasonRequestStatus.hidden;

  bool get stale => abandoned || !isAlive();
}

class ForkSeasonRequestController extends ChangeNotifier {
  static final ForkSeasonRequestController instance = ForkSeasonRequestController();

  /// Does nothing: no subscription, no read, no call.
  ForkSeasonRequestController();

  /// Per detail-screen `State`; follows the lifetime of the `State`.
  final Expando<_Visit> _visits = Expando('ForkSeasonRequestVisit');

  /// Failure time of the last Seerr call per client; follows the lifetime of the client.
  static final Expando<DateTime> _failureAt = Expando('ForkSeasonRequestFailureAt');

  /// External ids by `serverId/itemId`, most recently used last, [_maxCachedIds] at most.
  final LinkedHashMap<String, ExternalIds> _ids = LinkedHashMap();

  bool _disposed = false;

  /// The button state of [visit] (the detail screen's `State`). Called from `build`: never calls the network itself.
  ///
  /// [isAlive] tells whether the screen is still usable (false once its `State` is disposed).
  ForkSeasonRequestVisitState stateFor(
    Object visit, {
    required MediaItem item,
    required bool offline,
    required MediaServerClient? serverClient,
    required SeerrCatalogSource? source,
    required Animation<double>? routeAnimation,
    required bool Function() isAlive,
  }) {
    final existing = _visits[visit];
    final serverId = item.serverId;
    final key = '$serverId/${item.id}';

    // Once visible, the button stays until the next opening of the screen.
    if (existing != null &&
        !existing.abandoned &&
        existing.status == ForkSeasonRequestStatus.visible &&
        existing.key == key &&
        (source == null || identical(source.client, existing.client))) {
      return (status: existing.status, tmdbId: existing.tmdbId);
    }

    final reason = offline
        ? 'offline'
        : !item.isShow
        ? '!item.isShow'
        : serverId == null
        ? 'item.serverId == null'
        : serverClient == null
        ? 'serverClient == null'
        : source == null
        ? 'source == null'
        : !source.canRequest(MediaKind.show)
        ? '!canRequest'
        : null;
    if (reason != null || serverId == null || serverClient == null || source == null) {
      var marker = existing;
      if (marker == null || marker.client != null) {
        marker?.abandoned = true;
        marker = _Visit.skipped(isAlive);
        _visits[visit] = marker;
      }
      if (marker.skipLogged != reason) {
        marker.skipLogged = reason;
        appLogger.d('SeasonRequest: hidden ($reason)');
      }
      return _hidden;
    }

    if (existing != null && !existing.abandoned && existing.client != null) {
      if (existing.key == key && identical(existing.client, source.client)) {
        return (status: existing.status, tmdbId: existing.tmdbId);
      }
    }

    // New visit, or the series or the Seerr client changed under it: restart.
    existing?.abandoned = true;
    final created = _Visit(key: key, client: source.client, isAlive: isAlive);
    _visits[visit] = created;
    scheduleMicrotask(
      () => _load(
        visit,
        created,
        itemId: item.id,
        serverClient: serverClient,
        source: source,
        routeAnimation: routeAnimation,
      ),
    );
    return (status: ForkSeasonRequestStatus.loading, tmdbId: null);
  }

  /// Logs once per visit that the button was dropped because the action row had no room for it.
  void noteRowFull(Object visit) {
    final v = _visits[visit];
    if (v == null || v.rowFullLogged) return;
    v.rowFullLogged = true;
    appLogger.d('SeasonRequest: hidden (row full)');
  }

  @visibleForTesting
  void debugReset() => _ids.clear();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _load(
    Object visit,
    _Visit v, {
    required String itemId,
    required MediaServerClient serverClient,
    required SeerrCatalogSource source,
    required Animation<double>? routeAnimation,
  }) async {
    final client = source.client;

    // 1. External ids (LRU cache, then the media server).
    var ids = _ids.remove(v.key);
    if (ids != null) {
      _ids[v.key] = ids;
    } else {
      try {
        ids = await serverClient.fetchExternalIds(itemId).timeout(_idsTimeout);
      } catch (_) {
        if (v.stale) return;
        _finish(v, ForkSeasonRequestStatus.hidden, 'ids failed');
        return;
      }
      _ids[v.key] = ids;
      while (_ids.length > _maxCachedIds) {
        _ids.remove(_ids.keys.first);
      }
    }
    if (v.stale) return;
    final tmdbId = ids.tmdb;
    if (tmdbId == null) {
      _finish(v, ForkSeasonRequestStatus.hidden, 'no tmdb');
      return;
    }

    // 2. Negative cache after a network failure.
    final failedAt = _failureAt[client];
    if (failedAt != null && clock.now().difference(failedAt) < _failureBackoff) {
      _finish(v, ForkSeasonRequestStatus.hidden, 'backoff');
      return;
    }

    // 3. Wait for the end of the route-opening animation (the JSON is decoded on the main isolate).
    if (!await _waitForRoute(routeAnimation, v.isAlive)) {
      v.abandoned = true;
      if (identical(_visits[visit], v)) _visits[visit] = null;
      appLogger.d('SeasonRequest: abandoned (screen left during opening)');
      return;
    }
    if (v.stale) return;

    // 4. A single `GET /tv/{id}`; only a boolean is kept.
    appLogger.d('SeasonRequest: GET /tv/$tmdbId');
    try {
      final details = await client.getTv(tmdbId).timeout(_tvTimeout);
      if (v.stale) return;
      if (forkHasRequestableSeason(details, client.session.product)) {
        v.tmdbId = tmdbId;
        _finish(v, ForkSeasonRequestStatus.visible, 'requestable season');
      } else {
        _finish(v, ForkSeasonRequestStatus.hidden, 'nothing requestable');
      }
    } on SeerrApiException catch (e) {
      if (v.stale) return;
      if (e.statusCode >= 400 && e.statusCode < 500) {
        _finish(v, ForkSeasonRequestStatus.hidden, 'tv rejected (${e.statusCode})');
      } else {
        _failTv(client, v);
      }
    } on SeerrPermissionException {
      if (v.stale) return;
      _finish(v, ForkSeasonRequestStatus.hidden, 'tv rejected (permission)');
    } catch (_) {
      if (v.stale) return;
      _failTv(client, v);
    }
  }

  void _failTv(SeerrClient client, _Visit v) {
    _failureAt[client] = clock.now();
    _finish(v, ForkSeasonRequestStatus.hidden, 'tv failed');
  }

  /// Sets the final state of [v] and notifies. Always called after an `await`.
  void _finish(_Visit v, ForkSeasonRequestStatus status, String reason) {
    v.status = status;
    appLogger.d('SeasonRequest: ${status == ForkSeasonRequestStatus.visible ? 'visible' : 'hidden'} ($reason)');
    if (!_disposed) notifyListeners();
  }

  /// Completes true when the route animation is finished (or absent), false when the user left the screen first.
  Future<bool> _waitForRoute(Animation<double>? animation, bool Function() isAlive) {
    if (animation == null || animation.status == AnimationStatus.completed) return Future.value(true);
    final done = Completer<bool>();
    late final AnimationStatusListener listener;
    listener = (status) {
      if (done.isCompleted) return;
      final bool? result;
      if (status == AnimationStatus.completed) {
        result = isAlive();
      } else if (status == AnimationStatus.reverse || status == AnimationStatus.dismissed || !isAlive()) {
        result = false;
      } else {
        result = null;
      }
      if (result == null) return;
      animation.removeStatusListener(listener);
      done.complete(result);
    };
    animation.addStatusListener(listener);
    return done.future;
  }
}
