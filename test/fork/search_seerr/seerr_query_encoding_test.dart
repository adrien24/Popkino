import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/fork/search_seerr/seerr_query_encoding.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_http_client.dart';
import 'package:plezy/utils/url_utils.dart';

SeerrSession _session() => SeerrSession(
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

http.Response _emptySearch() => http.Response(
  jsonEncode({'page': 1, 'totalPages': 1, 'totalResults': 0, 'results': <Object>[]}),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('forkStrictSeerrQuery', () {
    test('encodes each reserved character Overseerr refuses', () {
      expect(forkStrictSeerrQuery("!'()*"), '%21%27%28%29%2A');
    });

    test('leaves a string without those characters unchanged', () {
      expect(forkStrictSeerrQuery('the%20handmaid%20tale'), 'the%20handmaid%20tale');
      expect(forkStrictSeerrQuery('abc'), 'abc');
    });

    test('does not encode an existing escape a second time', () {
      expect(forkStrictSeerrQuery('handmaid%27s'), 'handmaid%27s');
    });

    test('keeps accents already encoded and separators intact', () {
      expect(forkStrictSeerrQuery('caf%C3%A9&page=2'), 'caf%C3%A9&page=2');
    });

    test('encodes raw characters inside an encoded query', () {
      expect(forkStrictSeerrQuery("query=the%20handmaid's%20tale(2017)"), 'query=the%20handmaid%27s%20tale%282017%29');
    });

    test('round-trips through Uri.queryParameters', () {
      const original = "the handmaid's tale (2017)! *";
      final encoded = forkStrictSeerrQuery(encodeQueryParameters({'query': original}));
      expect(encoded, isNot(contains("'")));
      expect(Uri.parse('http://x/?$encoded').queryParameters['query'], original);
    });

    test('SeerrHttpClient sends the strict query and Uri decodes the original input', () async {
      late Uri seen;
      final client = SeerrHttpClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MockClient((request) async {
          seen = request.url;
          return _emptySearch();
        }),
      );
      await client.send('GET', '/search', query: {'query': "the handmaid's tale", 'page': 2, 'language': 'fr'});
      expect(seen.query, 'query=the%20handmaid%27s%20tale&page=2&language=fr');
      expect(seen.queryParameters['query'], "the handmaid's tale");
    });
  });

  group('Overseerr search requests', () {
    test('searchWithJsonForFork sends the apostrophe encoded', () async {
      late Uri seen;
      final client = SeerrClient(
        _session(),
        onSessionInvalidated: () {},
        httpClient: MockClient((request) async {
          seen = request.url;
          return _emptySearch();
        }),
      );
      await client.searchWithJsonForFork("the handmaid's tale");
      expect(seen.query, contains('query=the%20handmaid%27s%20tale'));
      expect(seen.queryParameters['query'], "the handmaid's tale");
      expect(seen.queryParameters['page'], '1');
    });

    test('Explorer search (SeerrClient.search) sends the same query and page', () async {
      late Uri seen;
      final client = SeerrClient(
        _session(),
        onSessionInvalidated: () {},
        httpClient: MockClient((request) async {
          seen = request.url;
          return _emptySearch();
        }),
      );
      await client.search("l'institut (fr)!*", page: 3);
      expect(seen.query, contains('query=l%27institut%20%28fr%29%21%2A'));
      expect(seen.queryParameters['query'], "l'institut (fr)!*");
      expect(seen.queryParameters['page'], '3');
    });
  });
}
