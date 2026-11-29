// FORK: recherche-seerr — tests for reading a raw Seerr /search page into entries.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/recent_requests/recent_request.dart';
import 'package:plezy/fork/recent_requests/server_link.dart';
import 'package:plezy/fork/search_seerr/seerr_search_entry.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/models/seerr/seerr_request.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fork/search_seerr/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;

/// Catalog items as the shared mapper would produce them: movies and shows only, with their TMDB id.
List<CatalogItem> _itemsFor(Map<String, dynamic> json) => [
  for (final r in json['results'] as List)
    if (r is Map && (r['mediaType'] == 'movie' || r['mediaType'] == 'tv') && r['id'] is int)
      CatalogItem(
        source: CatalogSourceId.seerr,
        kind: r['mediaType'] == 'movie' ? MediaKind.movie : MediaKind.show,
        title: (r['title'] ?? r['name']) as String,
        ids: CatalogItemIds(tmdb: r['id'] as int),
      ),
];

void main() {
  group('overseerr fixture', () {
    final json = _fixture('overseerr_search.json');
    final entries = parseSeerrSearchEntries(json, _itemsFor(json));

    test('keeps movies and shows in order, without persons or duplicates', () {
      expect(entries.map((e) => (e.kind, e.tmdbId)), [
        (MediaKind.movie, 101),
        (MediaKind.show, 102),
        (MediaKind.show, 103),
        (MediaKind.movie, 104),
        (MediaKind.movie, 105),
      ]);
    });

    test('reads status codes, download flag and links', () {
      final movie = entries[0].request;
      expect(movie.mediaStatusCode, 5);
      expect(movie.link?.backend, ForkServerLinkBackend.plex);
      expect(movie.link?.serverId, 'machine-anon-0001');
      expect(movie.link?.itemId, '500');

      final partial = entries[1].request;
      expect(partial.mediaStatusCode, 4);
      expect(partial.tvdbId, 9102);
      expect(partial.seasons.map((s) => s.seasonNumber), [1, 2]);
      expect(partial.link, isNotNull);

      final requested = entries[2].request;
      expect(requested.mediaStatusCode, 3);
      expect(requested.downloading, isTrue);
      expect(requested.link, isNull);

      expect(entries[3].request.mediaStatusCode, 7);
      expect(entries[3].request.link, isNull);
    });

    test('a title without mediaInfo has no state and no requests', () {
      final unknown = entries[4].request;
      expect(unknown.mediaStatusCode, isNull);
      expect(unknown.link, isNull);
      expect(unknown.myRequests, isEmpty);
      expect(unknown.latestRequestId, 0);
    });
  });

  group('jellyseerr fixture', () {
    final json = _fixture('jellyseerr_search.json');
    final entries = parseSeerrSearchEntries(json, _itemsFor(json));

    test('reads Jellyfin links and codes 6 and 7', () {
      expect(entries.map((e) => e.tmdbId), [201, 202, 203, 204, 205, 206]);
      final film = entries[0].request.link!;
      expect(film.backend, ForkServerLinkBackend.jellyfin);
      expect(film.serverId, 'srv-anon');
      expect(entries[1].request.link, isNotNull);
      expect(entries[2].request.link, isNull);
      expect(entries[3].request.mediaStatusCode, 6);
      expect(entries[4].request.mediaStatusCode, 7);
    });
  });

  group('limits and robustness', () {
    test('keeps at most 20 titles', () {
      final json = {
        'results': [
          for (var i = 1; i <= 30; i++) {'id': i, 'mediaType': 'movie', 'title': 't$i'},
        ],
      };
      final entries = parseSeerrSearchEntries(json, _itemsFor(json));
      expect(entries, hasLength(kForkSeerrSearchMaxEntries));
      expect(entries.first.tmdbId, 1);
      expect(entries.last.tmdbId, 20);
    });

    test('skips results without a catalog item', () {
      final json = _fixture('overseerr_search.json');
      final items = _itemsFor(json).where((i) => i.ids.tmdb != 102).toList();
      expect(parseSeerrSearchEntries(json, items).map((e) => e.tmdbId), isNot(contains(102)));
    });

    test('incomplete JSON never throws', () {
      expect(parseSeerrSearchEntries(const {}, const []), isEmpty);
      expect(parseSeerrSearchEntries({'results': 'oops'}, const []), isEmpty);
      final json = {
        'results': [
          null,
          42,
          {'mediaType': 'movie'},
          {'id': '5', 'mediaType': 'movie'},
          {'id': 7, 'mediaType': 'movie', 'title': 'ok', 'mediaInfo': 'not a map'},
          {
            'id': 8,
            'mediaType': 'movie',
            'title': 'bad',
            'mediaInfo': {'seasons': 3, 'status': 'x', 'downloadStatus': 1},
          },
        ],
      };
      final entries = parseSeerrSearchEntries(json, _itemsFor(json));
      expect(entries.map((e) => e.tmdbId), [7, 8]);
    });
  });

  group('myRequests', () {
    test('attach to the right title without taking the list state', () {
      final json = _fixture('overseerr_search.json');
      final mine = [
        ForkRecentRequest(
          latestRequestId: 77,
          kind: MediaKind.show,
          tmdbId: 103,
          mediaStatusCode: 5, // stale list state: must be ignored
          myRequests: [SeerrRequest(id: 77, status: SeerrRequestStatus.fromCode(2))],
        ),
        const ForkRecentRequest(latestRequestId: 78, kind: MediaKind.movie, tmdbId: 103), // same id, other kind
      ];
      final entries = parseSeerrSearchEntries(json, _itemsFor(json), myRequests: mine);
      final requested = entries.firstWhere((e) => e.tmdbId == 103).request;
      expect(requested.latestRequestId, 77);
      expect(requested.myRequests.single.id, 77);
      expect(requested.mediaStatusCode, 3);
      expect(entries.firstWhere((e) => e.tmdbId == 101).request.myRequests, isEmpty);
    });
  });
}
