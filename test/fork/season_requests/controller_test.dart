// FORK: demande-saisons-manquantes — tests of ForkSeasonRequestController (real SeerrClient over a MockClient, fake server client)

import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/fork/season_requests/season_request_controller.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';
import 'package:plezy/utils/external_ids.dart';

import '../../test_helpers/media_items.dart';

http.Response _json(Object body, {int status = 200}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// A series with one season present and one missing: requestable.
final Map<String, dynamic> _partialTv = {
  'id': 1,
  'name': 'Show',
  'seasons': [
    {'seasonNumber': 1, 'episodeCount': 10},
    {'seasonNumber': 2, 'episodeCount': 10},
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

/// A complete series: nothing to request.
final Map<String, dynamic> _completeTv = {
  ..._partialTv,
  'mediaInfo': {
    'status': 5,
    'status4k': 1,
    'seasons': [
      {'seasonNumber': 1, 'status': 5, 'status4k': 1},
      {'seasonNumber': 2, 'status': 5, 'status4k': 1},
    ],
    'requests': <Object>[],
  },
};

/// Fake Seerr server counting `GET /tv/{id}`.
class _Backend {
  Map<String, dynamic> tv = _partialTv;
  Future<http.Response> Function()? tvHandler;
  final List<String> tvCalls = [];
  int otherCalls = 0;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path == '/api/v1/settings/public') return _json({'initialized': true});
    if (path.startsWith('/api/v1/tv/')) {
      tvCalls.add(path.substring('/api/v1/tv/'.length));
      final handler = tvHandler;
      if (handler != null) return handler();
      return _json(tv);
    }
    otherCalls++;
    return _json({'message': 'Not Found'}, status: 404);
  }
}

class _FakeServerClient implements MediaServerClient {
  final List<String> fetched = [];
  Future<ExternalIds> Function(String id)? handler;
  int? tmdb = 1399;

  @override
  Future<ExternalIds> fetchExternalIds(String itemId) {
    fetched.add(itemId);
    final h = handler;
    if (h != null) return h(itemId);
    return Future.value(ExternalIds(tmdb: tmdb));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A route animation whose status the test drives, and whose listeners it counts.
class _FakeAnimation extends Animation<double> with AnimationLocalListenersMixin, AnimationLocalStatusListenersMixin {
  AnimationStatus _status;
  int statusListeners = 0;

  _FakeAnimation([this._status = AnimationStatus.forward]);

  void emit(AnimationStatus status) {
    _status = status;
    notifyStatusListeners(status);
  }

  @override
  void addStatusListener(AnimationStatusListener listener) {
    statusListeners++;
    super.addStatusListener(listener);
  }

  @override
  void removeStatusListener(AnimationStatusListener listener) {
    statusListeners--;
    super.removeStatusListener(listener);
  }

  @override
  void didRegisterListener() {}

  @override
  void didUnregisterListener() {}

  @override
  AnimationStatus get status => _status;

  @override
  double get value => _status == AnimationStatus.completed ? 1 : 0.5;
}

SeerrClient _client(_Backend backend, {int permissions = SeerrPermission.admin}) => SeerrClient(
  SeerrSession(
    baseUrl: 'https://seerr.example.com',
    method: SeerrAuthMethod.local,
    identifier: 'a@b.c',
    secret: 'pw',
    cookie: 'cookie',
    userId: 7,
    permissions: permissions,
    displayName: 'Alice',
    instanceLabel: 'Seerr',
    createdAt: 0,
  ),
  onSessionInvalidated: () {},
  httpClient: MockClient((request) => backend.handle(request)),
);

MediaItem _show({String id = 'show-1', MediaBackend backend = MediaBackend.plex, String? serverId = 'srvA'}) =>
    testMediaItem(id: id, kind: MediaKind.show, backend: backend, serverId: serverId);

class _Harness {
  final _Backend backend = _Backend();
  final _FakeServerClient server = _FakeServerClient();
  late final SeerrClient client = _client(backend);
  late final SeerrCatalogSource source = SeerrCatalogSource(client);
  final ForkSeasonRequestController controller = ForkSeasonRequestController();
  int notifications = 0;
  bool alive = true;

  _Harness() {
    controller.addListener(() => notifications++);
  }

  ForkSeasonRequestVisitState stateFor(
    Object visit, {
    MediaItem? item,
    bool offline = false,
    bool noServer = false,
    SeerrCatalogSource? Function()? sourceOverride,
    Animation<double>? animation,
    bool Function()? isAlive,
  }) => controller.stateFor(
    visit,
    item: item ?? _show(),
    offline: offline,
    serverClient: noServer ? null : server,
    source: sourceOverride != null ? sourceOverride() : source,
    routeAnimation: animation,
    isAlive: isAlive ?? () => alive,
  );

  int get totalCalls => backend.tvCalls.length + backend.otherCalls + server.fetched.length;

  void dispose() {
    controller.dispose();
    source.dispose();
    client.dispose();
  }
}

void main() {
  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  ForkSeasonRequestStatus statusOf(_Harness h, Object visit, {MediaItem? item, Animation<double>? animation}) =>
      h.stateFor(visit, item: item, animation: animation).status;

  test('building the controller calls nothing', () {
    fakeAsync((async) {
      final h = _Harness();
      async.elapse(const Duration(minutes: 5));
      expect(h.totalCalls, 0);
      expect(h.notifications, 0);
      h.dispose();
    });
  });

  group('skipped without any call', () {
    final cases = <String, ForkSeasonRequestVisitState Function(_Harness h)>{
      'offline': (h) => h.stateFor(Object(), offline: true),
      'movie': (h) => h.stateFor(
        Object(),
        item: testMediaItem(kind: MediaKind.movie, serverId: 'srvA'),
      ),
      'season': (h) => h.stateFor(
        Object(),
        item: testMediaItem(kind: MediaKind.season, serverId: 'srvA'),
      ),
      'episode': (h) => h.stateFor(
        Object(),
        item: testMediaItem(kind: MediaKind.episode, serverId: 'srvA'),
      ),
      'no server id': (h) => h.stateFor(Object(), item: _show(serverId: null)),
      'no server client': (h) => h.stateFor(Object(), noServer: true),
      'no seerr': (h) => h.stateFor(Object(), sourceOverride: () => null),
      'cannot request': (h) =>
          h.stateFor(Object(), sourceOverride: () => SeerrCatalogSource(_client(h.backend, permissions: 0))),
    };
    for (final entry in cases.entries) {
      test(entry.key, () {
        fakeAsync((async) {
          final h = _Harness();
          final state = entry.value(h);
          async.elapse(const Duration(seconds: 30));
          expect(state.status, ForkSeasonRequestStatus.hidden);
          expect(state.tmdbId, isNull);
          expect(h.totalCalls, 0);
          expect(h.notifications, 0);
          h.dispose();
        });
      });
    }
  });

  test('visible for a partial series, notified after the load, never during build', () {
    fakeAsync((async) {
      final h = _Harness();
      final visit = Object();
      final first = h.stateFor(visit);
      expect(first.status, ForkSeasonRequestStatus.loading);
      expect(h.notifications, 0);
      expect(h.totalCalls, 0, reason: 'nothing is called from build itself');

      async.flushMicrotasks();
      expect(h.server.fetched, ['show-1']);
      expect(h.backend.tvCalls, ['1399']);
      expect(h.notifications, 1);
      final state = h.stateFor(visit);
      expect(state.status, ForkSeasonRequestStatus.visible);
      expect(state.tmdbId, 1399);
      h.dispose();
    });
  });

  test('a complete series stays hidden', () {
    fakeAsync((async) {
      final h = _Harness()..backend.tv = _completeTv;
      final visit = Object();
      h.stateFor(visit);
      async.flushMicrotasks();
      expect(h.stateFor(visit).status, ForkSeasonRequestStatus.hidden);
      expect(h.backend.tvCalls, hasLength(1));
      h.dispose();
    });
  });

  test('no TMDB id: hidden and no GET /tv', () {
    fakeAsync((async) {
      final h = _Harness()..server.tmdb = null;
      final visit = Object();
      h.stateFor(visit);
      async.flushMicrotasks();
      expect(h.stateFor(visit).status, ForkSeasonRequestStatus.hidden);
      expect(h.backend.tvCalls, isEmpty);
      expect(h.notifications, 1);
      h.dispose();
    });
  });

  test('visible stays visible on later builds, without a new call', () {
    fakeAsync((async) {
      final h = _Harness();
      final visit = Object();
      h.stateFor(visit);
      async.flushMicrotasks();
      expect(h.stateFor(visit).status, ForkSeasonRequestStatus.visible);
      // The series became complete meanwhile, the screen was rebuilt offline...
      h.backend.tv = _completeTv;
      expect(h.stateFor(visit, offline: true).status, ForkSeasonRequestStatus.visible);
      async.elapse(const Duration(minutes: 2));
      expect(h.stateFor(visit).status, ForkSeasonRequestStatus.visible);
      expect(h.backend.tvCalls, hasLength(1));
      h.dispose();
    });
  });

  group('route animation', () {
    test('GET /tv waits for the end of the opening animation', () {
      fakeAsync((async) {
        final h = _Harness();
        final animation = _FakeAnimation();
        final visit = Object();
        expect(statusOf(h, visit, animation: animation), ForkSeasonRequestStatus.loading);
        async.elapse(const Duration(seconds: 5));
        expect(h.server.fetched, hasLength(1), reason: 'the ids do not wait');
        expect(h.backend.tvCalls, isEmpty);
        expect(animation.statusListeners, 1);

        animation.emit(AnimationStatus.completed);
        async.flushMicrotasks();
        expect(animation.statusListeners, 0, reason: 'listener removed at the first final status');
        expect(h.backend.tvCalls, ['1399']);
        expect(statusOf(h, visit, animation: animation), ForkSeasonRequestStatus.visible);
        h.dispose();
      });
    });

    test('an already completed animation does not wait', () {
      fakeAsync((async) {
        final h = _Harness();
        final animation = _FakeAnimation(AnimationStatus.completed);
        h.stateFor(Object(), animation: animation);
        async.flushMicrotasks();
        expect(h.backend.tvCalls, hasLength(1));
        expect(animation.statusListeners, 0);
        h.dispose();
      });
    });

    test('screen left during the opening animation: no GET /tv, listener removed, nothing notified', () {
      fakeAsync((async) {
        final h = _Harness();
        final animation = _FakeAnimation();
        h.stateFor(Object(), animation: animation);
        async.flushMicrotasks();
        expect(animation.statusListeners, 1);

        animation.emit(AnimationStatus.reverse);
        animation.emit(AnimationStatus.dismissed);
        async.elapse(const Duration(minutes: 1));
        expect(h.backend.tvCalls, isEmpty);
        expect(animation.statusListeners, 0);
        expect(h.notifications, 0);
        h.dispose();
      });
    });

    test('State unusable when the animation ends: no GET /tv', () {
      fakeAsync((async) {
        final h = _Harness();
        final animation = _FakeAnimation();
        h.stateFor(Object(), animation: animation);
        async.flushMicrotasks();
        h.alive = false;
        animation.emit(AnimationStatus.completed);
        async.elapse(const Duration(minutes: 1));
        expect(h.backend.tvCalls, isEmpty);
        expect(animation.statusListeners, 0);
        expect(h.notifications, 0);
        h.dispose();
      });
    });
  });

  group('timeouts', () {
    test('ids taking more than 2.5 s: hidden, no exception, no Seerr call', () {
      fakeAsync((async) {
        final h = _Harness();
        h.server.handler = (_) => Completer<ExternalIds>().future;
        final visit = Object();
        h.stateFor(visit);
        async.elapse(const Duration(seconds: 2));
        expect(h.stateFor(visit).status, ForkSeasonRequestStatus.loading);
        async.elapse(const Duration(seconds: 1));
        expect(h.stateFor(visit).status, ForkSeasonRequestStatus.hidden);
        expect(h.backend.tvCalls, isEmpty);
        h.dispose();
      });
    });

    test('ids failing: hidden, and the failure is not cached', () {
      fakeAsync((async) {
        final h = _Harness();
        h.server.handler = (_) => Future.error(StateError('server down'));
        final first = Object();
        h.stateFor(first);
        async.flushMicrotasks();
        expect(h.stateFor(first).status, ForkSeasonRequestStatus.hidden);

        h.server.handler = null;
        final second = Object();
        h.stateFor(second);
        async.flushMicrotasks();
        expect(h.server.fetched, hasLength(2), reason: 'a failure is not cached');
        expect(h.stateFor(second).status, ForkSeasonRequestStatus.visible);
        h.dispose();
      });
    });

    test('Seerr taking more than 8 s: hidden, no exception', () {
      fakeAsync((async) {
        final h = _Harness();
        h.backend.tvHandler = () => Completer<http.Response>().future;
        final visit = Object();
        h.stateFor(visit);
        async.elapse(const Duration(seconds: 7));
        expect(h.stateFor(visit).status, ForkSeasonRequestStatus.loading);
        async.elapse(const Duration(seconds: 2));
        expect(h.stateFor(visit).status, ForkSeasonRequestStatus.hidden);
        expect(h.backend.tvCalls, hasLength(1));
        h.dispose();
      });
    });
  });

  group('negative cache', () {
    test('5 visits in less than 60 s during an outage: one GET /tv, then a new one after 60 s', () {
      fakeAsync((async) {
        final h = _Harness();
        h.backend.tvHandler = () => Future.error(http.ClientException('connection refused'));
        for (var i = 0; i < 5; i++) {
          final visit = Object();
          h.stateFor(visit);
          async.elapse(const Duration(seconds: 1));
          expect(h.stateFor(visit).status, ForkSeasonRequestStatus.hidden);
        }
        expect(h.backend.tvCalls, hasLength(1));

        async.elapse(const Duration(seconds: 60));
        h.backend.tvHandler = null;
        final visit = Object();
        h.stateFor(visit);
        async.elapse(const Duration(seconds: 1));
        expect(h.backend.tvCalls, hasLength(2));
        expect(h.stateFor(visit).status, ForkSeasonRequestStatus.visible);
        h.dispose();
      });
    });

    test('a timeout arms it too', () {
      fakeAsync((async) {
        final h = _Harness();
        h.backend.tvHandler = () => Completer<http.Response>().future;
        h.stateFor(Object());
        async.elapse(const Duration(seconds: 9));
        h.stateFor(Object());
        async.elapse(const Duration(seconds: 1));
        expect(h.backend.tvCalls, hasLength(1));
        h.dispose();
      });
    });

    test('a 5xx arms it', () {
      fakeAsync((async) {
        final h = _Harness();
        h.backend.tvHandler = () async => _json({'message': 'boom'}, status: 500);
        h.stateFor(Object());
        async.elapse(const Duration(seconds: 1));
        h.stateFor(Object());
        async.elapse(const Duration(seconds: 1));
        expect(h.backend.tvCalls, hasLength(1));
        h.dispose();
      });
    });

    test('a 404 does not arm it', () {
      fakeAsync((async) {
        final h = _Harness();
        h.backend.tvHandler = () async => _json({'message': 'Not Found'}, status: 404);
        final first = Object();
        h.stateFor(first);
        async.elapse(const Duration(seconds: 1));
        expect(h.stateFor(first).status, ForkSeasonRequestStatus.hidden);

        final second = Object();
        h.stateFor(second);
        async.elapse(const Duration(seconds: 1));
        expect(h.backend.tvCalls, hasLength(2));
        h.dispose();
      });
    });
  });

  test('the ids cache keeps 200 entries, the oldest one is dropped first', () {
    fakeAsync((async) {
      final h = _Harness()..backend.tv = _completeTv;
      for (var i = 0; i < 201; i++) {
        h.stateFor(Object(), item: _show(id: 's$i'));
        async.flushMicrotasks();
      }
      expect(h.server.fetched, hasLength(201));

      // The newest ones are cached.
      h.stateFor(Object(), item: _show(id: 's200'));
      h.stateFor(Object(), item: _show(id: 's1'));
      async.flushMicrotasks();
      expect(h.server.fetched, hasLength(201));

      // The oldest one was dropped.
      h.stateFor(Object(), item: _show(id: 's0'));
      async.flushMicrotasks();
      expect(h.server.fetched, hasLength(202));
      expect(h.server.fetched.last, 's0');

      h.controller.debugReset();
      h.stateFor(Object(), item: _show(id: 's200'));
      async.flushMicrotasks();
      expect(h.server.fetched, hasLength(203));
      h.dispose();
    });
  });

  test('two visits on the same series are independent', () {
    fakeAsync((async) {
      final h = _Harness();
      final leftAnimation = _FakeAnimation();
      final stayAnimation = _FakeAnimation();
      final left = Object();
      final stay = Object();
      h.stateFor(left, animation: leftAnimation);
      h.stateFor(stay, animation: stayAnimation);
      async.flushMicrotasks();

      leftAnimation.emit(AnimationStatus.reverse);
      stayAnimation.emit(AnimationStatus.completed);
      async.flushMicrotasks();

      expect(h.backend.tvCalls, hasLength(1));
      expect(h.stateFor(stay, animation: stayAnimation).status, ForkSeasonRequestStatus.visible);
      h.dispose();
    });
  });

  test('a screen disposed before the answer is not notified', () {
    fakeAsync((async) {
      final h = _Harness();
      h.backend.tvHandler = () => Future<http.Response>.delayed(const Duration(seconds: 3), () => _json(_partialTv));
      final visit = Object();
      h.stateFor(visit);
      async.elapse(const Duration(seconds: 1));
      h.alive = false;
      async.elapse(const Duration(seconds: 5));
      expect(h.backend.tvCalls, hasLength(1));
      expect(h.notifications, 0);
      h.dispose();
    });
  });

  test('the Seerr client changing under a visit restarts it', () {
    fakeAsync((async) {
      final h = _Harness();
      final visit = Object();
      h.stateFor(visit);
      async.flushMicrotasks();
      expect(h.stateFor(visit).status, ForkSeasonRequestStatus.visible);

      final other = _Harness()..backend.tv = _completeTv;
      expect(
        h
            .stateFor(
              visit,
              item: _show(id: 'other-show'),
              sourceOverride: () => other.source,
            )
            .status,
        ForkSeasonRequestStatus.loading,
      );
      async.flushMicrotasks();
      expect(other.backend.tvCalls, hasLength(1));
      other.dispose();
      h.dispose();
    });
  });

  test('noteRowFull does not throw, for a known visit or not', () {
    fakeAsync((async) {
      final h = _Harness();
      final visit = Object();
      h.stateFor(visit);
      async.flushMicrotasks();
      h.controller.noteRowFull(visit);
      h.controller.noteRowFull(visit);
      h.controller.noteRowFull(Object());
      h.dispose();
    });
  });

  for (final backend in [MediaBackend.plex, MediaBackend.jellyfin]) {
    test('works the same for ${backend.name}', () {
      fakeAsync((async) {
        final h = _Harness();
        final visit = Object();
        final item = _show(backend: backend);
        h.stateFor(visit, item: item);
        async.flushMicrotasks();
        final state = h.stateFor(visit, item: item);
        expect(state.status, ForkSeasonRequestStatus.visible);
        expect(state.tmdbId, 1399);
        h.dispose();
      });
    });
  }
}
