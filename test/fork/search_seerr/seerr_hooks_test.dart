// FORK: recherche-seerr — tests for the Seerr hooks used by the search screen (raw /search, catalog items, request list).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/fork/recent_requests/recent_requests_repository.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/seerr/seerr_auth_service.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';

SeerrSession _session() => const SeerrSession(
  baseUrl: 'https://seerr.example.com',
  method: SeerrAuthMethod.jellyfin,
  identifier: 'alice',
  secret: 'hunter2',
  cookie: 'old-cookie',
  userId: 7,
  permissions: 2,
  displayName: 'Alice',
  instanceLabel: 'Seerr',
  product: SeerrProduct.unknown,
  createdAt: 0,
);

http.Response _json(Object body, {int status = 200, Map<String, String>? headers}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json', ...?headers});

http.Response _sessionGone() =>
    _json({'status': 403, 'error': 'You do not have permission to access this endpoint'}, status: 403);

Map<String, dynamic> _user() => {'id': 7, 'displayName': 'Alice', 'permissions': 2, 'avatar': '/a.png'};

/// A `/search` page: one movie, one TV show, and one person (dropped by the mapper).
Map<String, dynamic> _searchBody() => {
  'page': 1,
  'totalPages': 1,
  'totalResults': 3,
  'results': [
    {'id': 11, 'mediaType': 'movie', 'title': 'Un film', 'releaseDate': '2020-01-01', 'posterPath': '/m.jpg'},
    {'id': 22, 'mediaType': 'tv', 'name': 'Une série', 'firstAirDate': '2021-02-02', 'posterPath': '/t.jpg'},
    {'id': 33, 'mediaType': 'person', 'name': 'Une personne'},
  ],
};

SeerrClient _client(MockClient mock) => SeerrClient(
  _session(),
  onSessionInvalidated: () => fail('must not invalidate'),
  authService: SeerrAuthService(httpClientFactory: () => mock),
  httpClient: mock,
);

void main() {
  group('SeerrClient.searchWithJsonForFork', () {
    test('sends one GET /search with query, page 1 and language, and nothing else', () async {
      final seen = <Uri>[];
      final mock = MockClient((request) async {
        seen.add(request.url);
        return _json(_searchBody());
      });
      final client = _client(mock);
      addTearDown(client.dispose);

      await client.searchWithJsonForFork('top boy');
      expect(seen, hasLength(1));
      expect(seen.single.path, '/api/v1/search');
      expect(seen.single.queryParameters.keys, containsAll(['query', 'page', 'language']));
      expect(seen.single.queryParameters, containsPair('query', 'top boy'));
      expect(seen.single.queryParameters, containsPair('page', '1'));
    });

    test('returns the raw JSON intact and a page without persons', () async {
      final mock = MockClient((request) async => _json(_searchBody()));
      final client = _client(mock);
      addTearDown(client.dispose);

      final (page, json) = await client.searchWithJsonForFork('x');
      expect(json, equals(_searchBody()));
      expect(page.items, hasLength(2));
      expect(page.items.map((m) => m.mediaType), ['movie', 'tv']);
    });

    test('a session expired on /search goes through one re-login, then a retry', () async {
      var searchCalls = 0;
      var loginCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/jellyfin') {
          loginCalls++;
          return _json(_user(), headers: {'set-cookie': '${SeerrConstants.sessionCookieName}=fresh'});
        }
        if (request.url.path == '/api/v1/auth/me') {
          return request.headers['Cookie'] == '${SeerrConstants.sessionCookieName}=fresh'
              ? _json(_user())
              : _sessionGone();
        }
        expect(request.url.path, '/api/v1/search');
        searchCalls++;
        if (request.headers['Cookie'] != '${SeerrConstants.sessionCookieName}=fresh') return _sessionGone();
        return _json(_searchBody());
      });
      final client = _client(mock);
      addTearDown(client.dispose);

      final (page, _) = await client.searchWithJsonForFork('x');
      expect(loginCalls, 1);
      expect(searchCalls, 2, reason: 'the rejected call and the retry');
      expect(page.items, hasLength(2));
    });
  });

  group('SeerrCatalogSource.catalogItemsForFork', () {
    test('uses the image proxy when the instance caches images', () async {
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('${SeerrConstants.apiPath}/settings/public')) {
          return _json({'initialized': true, 'cacheImages': true});
        }
        return _json(_searchBody());
      });
      final client = _client(mock);
      addTearDown(client.dispose);
      final source = SeerrCatalogSource(client);

      final (page, _) = await client.searchWithJsonForFork('x');
      final items = await source.catalogItemsForFork(page);
      expect(items, hasLength(2));
      expect(items.first.posterUrl, startsWith('https://seerr.example.com/imageproxy'));
    });
  });

  group('ForkRecentRequestsRepository.requestsForFork', () {
    test('reuses the cache: one GET /request for two calls within 30 s', () async {
      var requestCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('${SeerrConstants.apiPath}/settings/public')) {
          return _json({'initialized': true});
        }
        expect(request.url.path, '/api/v1/request');
        requestCalls++;
        return _json({'pageInfo': {}, 'results': []});
      });
      final client = _client(mock);
      addTearDown(client.dispose);
      final repository = ForkRecentRequestsRepository(client);

      final first = await repository.requestsForFork();
      final second = await repository.requestsForFork();
      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(requestCalls, 1);
    });
  });

  test('the FORK hooks are present in their upstream files, with their marker', () {
    const marker = 'FORK: recherche-seerr';
    final clientSrc = File('lib/services/seerr/seerr_client.dart').readAsStringSync();
    final sourceSrc = File('lib/services/catalog/seerr_catalog_source.dart').readAsStringSync();
    final repositorySrc = File('lib/fork/recent_requests/recent_requests_repository.dart').readAsStringSync();
    expect(clientSrc, contains('searchWithJsonForFork'));
    expect(clientSrc, contains(marker));
    expect(sourceSrc, contains('catalogItemsForFork'));
    expect(sourceSrc, contains(marker));
    expect(repositorySrc, contains('requestsForFork'));
    expect(repositorySrc, contains(marker));
  });
}
