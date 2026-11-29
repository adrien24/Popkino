// FORK: recherche-seerr — tests for the pure merge of server results and Overseerr titles.

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/recent_requests/recent_request.dart';
import 'package:plezy/fork/recent_requests/recent_request_badge.dart';
import 'package:plezy/fork/recent_requests/server_link.dart';
import 'package:plezy/fork/search_seerr/seerr_search_entry.dart';
import 'package:plezy/fork/search_seerr/seerr_search_merge.dart';
import 'package:plezy/media/catalog_item_ref.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/search_hit.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/models/seerr/seerr_request.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/data_aggregation_service.dart';

import '../../test_helpers/media_items.dart';

SearchAggregationResult _server(List<MediaItem> items) => (
  hits: <SearchHit>[for (final i in items) MediaSearchHit(i)],
  candidates: items,
  people: const [],
  succeededServerIds: const <String>{'s1'},
  cancelledServerIds: const <String>{},
  failedServerIds: const <String>{},
);

MediaItem _srv(
  String id,
  String title, {
  MediaKind kind = MediaKind.movie,
  int? year = 2020,
  String? originalTitle,
  String serverId = 's1',
  MediaBackend backend = MediaBackend.plex,
}) => testMediaItem(
  id: id,
  title: title,
  kind: kind,
  year: year,
  originalTitle: originalTitle,
  serverId: serverId,
  backend: backend,
);

ForkSeerrSearchEntry _entry(
  int tmdb,
  String title, {
  MediaKind kind = MediaKind.movie,
  int? year = 2020,
  String? originalTitle,
  int? status,
  int? status4k,
  ForkServerLink? link,
  ForkServerLink? link4k,
  List<SeerrRequest> mine = const [],
}) => ForkSeerrSearchEntry(
  catalogItem: CatalogItem(
    source: CatalogSourceId.seerr,
    kind: kind,
    title: title,
    originalTitle: originalTitle,
    year: year,
    ids: CatalogItemIds(tmdb: tmdb),
  ),
  request: ForkRecentRequest(
    latestRequestId: 0,
    kind: kind,
    tmdbId: tmdb,
    mediaStatusCode: status,
    mediaStatus4kCode: status4k,
    myRequests: mine,
    link: link,
    link4k: link4k,
  ),
);

ForkSeerrMerge _merge(
  List<MediaItem> server,
  List<ForkSeerrSearchEntry> entries, {
  String query = 'alpha',
  SeerrProduct product = SeerrProduct.overseerr,
  ForkSeerrMergeMode mode = ForkSeerrMergeMode.mixed,
}) => mergeSeerrSearch(_server(server), entries, query: query, product: product, mode: mode);

const _plex = ForkServerLinkBackend.plex;
const _jf = ForkServerLinkBackend.jellyfin;

void main() {
  group('dedup by link', () {
    test('Plex link with server', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'Other name',
            status: 5,
            link: const ForkServerLink(backend: _plex, serverId: 's1', itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 1);
      expect(m.result.hits.length, 1);
      expect(m.stats.seerrRows, 0);
    });

    test('Plex link on another server does not match', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'Alpha',
            status: 5,
            link: const ForkServerLink(backend: _plex, serverId: 's2', itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 0);
      // Same title and year still dedups by title.
      expect(m.stats.dedupTitle, 1);
    });

    test('ratingKey alone: same title matches', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'alpha',
            status: 5,
            link: const ForkServerLink(backend: _plex, itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 1);
    });

    test('ratingKey alone: different title does not match by link', () {
      final m = _merge(
        [_srv('42', 'Alpha', year: null)],
        [
          _entry(
            1,
            'Beta',
            status: 5,
            link: const ForkServerLink(backend: _plex, itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 0);
      expect(m.stats.hiddenAvailable, 1);
      expect(m.result.hits.length, 1);
    });

    test('Jellyfin id with dashes and upper case', () {
      final m = _merge(
        [_srv('abcdef0123456789abcdef0123456789', 'Alpha', backend: MediaBackend.jellyfin)],
        [
          _entry(
            1,
            'Alpha',
            status: 5,
            link: const ForkServerLink(backend: _jf, serverId: 's1', itemId: 'ABCDEF01-2345-6789-ABCD-EF0123456789'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 1);
    });

    test('link4k matches', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'Zzz',
            status4k: 5,
            link4k: const ForkServerLink(backend: _plex, serverId: 's1', itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 1);
      expect(m.stats.linked, 1);
    });

    test('different kind never matches', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'Alpha',
            kind: MediaKind.show,
            status: 5,
            link: const ForkServerLink(backend: _plex, serverId: 's1', itemId: '42'),
          ),
        ],
      );
      expect(m.stats.dedupLink, 0);
      expect(m.stats.hiddenAvailable, 1);
    });
  });

  group('dedup by title', () {
    test('equal title and year', () {
      final m = _merge([_srv('1', 'Alpha')], [_entry(1, 'Alpha')]);
      expect(m.stats.dedupTitle, 1);
      expect(m.stats.seerrRows, 0);
    });

    test('year within one', () {
      final m = _merge([_srv('1', 'Alpha', year: 2021)], [_entry(1, 'Alpha')]);
      expect(m.stats.dedupTitle, 1);
    });

    test('year two apart does not match', () {
      final m = _merge([_srv('1', 'Alpha', year: 2022)], [_entry(1, 'Alpha')]);
      expect(m.stats.dedupTitle, 0);
      expect(m.stats.seerrRows, 1);
    });

    test('missing year does not match', () {
      expect(_merge([_srv('1', 'Alpha')], [_entry(1, 'Alpha', year: null)]).stats.dedupTitle, 0);
      expect(_merge([_srv('1', 'Alpha', year: null)], [_entry(1, 'Alpha')]).stats.dedupTitle, 0);
    });

    test('other kind does not match', () {
      final m = _merge([_srv('1', 'Alpha')], [_entry(1, 'Alpha', kind: MediaKind.show)]);
      expect(m.stats.dedupTitle, 0);
    });

    test('original title matches', () {
      final m = _merge([_srv('1', 'Alpha FR', originalTitle: 'Alpha')], [_entry(1, 'Alpha')]);
      expect(m.stats.dedupTitle, 1);
      final m2 = _merge([_srv('1', 'Alpha')], [_entry(1, 'Alpha US', originalTitle: 'Alpha')]);
      expect(m2.stats.dedupTitle, 1);
    });
  });

  group('availability and badges', () {
    test('available title missing from the server is hidden', () {
      final m = _merge([_srv('1', 'Other')], [_entry(1, 'Alpha', status: 5)]);
      expect(m.stats.hiddenAvailable, 1);
      expect(m.stats.seerrRows, 0);
      expect(m.result.hits.length, 1);
    });

    test('4K available title is hidden too', () {
      final m = _merge(const [], [_entry(1, 'Alpha', status4k: 4)]);
      expect(m.stats.hiddenAvailable, 1);
    });

    test('partial show linked to the server goes to partialServerKeys', () {
      final srv = _srv('9', 'Alpha', kind: MediaKind.show);
      final m = _merge([srv], [_entry(1, 'Alpha', kind: MediaKind.show, status: 4)]);
      expect(m.partialServerKeys, {srv.globalKey});
    });

    test('partial is never recorded on a movie', () {
      final m = _merge([_srv('9', 'Alpha')], [_entry(1, 'Alpha', status: 4)]);
      expect(m.partialServerKeys, isEmpty);
    });

    test('requested title absent from the server gets a badge', () {
      final m = _merge(const [], [_entry(1, 'Alpha', status: 2)]);
      expect(m.stats.seerrRows, 1);
      expect(m.seerrRowBadges.values.single, ForkRequestBadge.requested);
      final item = (m.result.hits.single as MediaSearchHit).item;
      expect(m.seerrRowBadges.keys.single, item.globalKey);
      expect(item.originalTitle, isNull);
    });

    test('never requested title has no badge', () {
      final m = _merge(const [], [_entry(1, 'Alpha')]);
      expect(m.stats.seerrRows, 1);
      expect(m.seerrRowBadges, isEmpty);
    });

    test('deleted and blocked, Overseerr and Jellyseerr codes', () {
      var m = _merge(const [], [_entry(1, 'Alpha', status: 6)]);
      expect(m.seerrRowBadges.values.single, ForkRequestBadge.deleted);
      m = _merge(const [], [_entry(1, 'Alpha', status: 6)], product: SeerrProduct.jellyseerr);
      expect(m.seerrRowBadges.values.single, ForkRequestBadge.blocked);
      m = _merge(const [], [_entry(1, 'Alpha', status: 7)], product: SeerrProduct.jellyseerr);
      expect(m.seerrRowBadges.values.single, ForkRequestBadge.deleted);
    });

    test('linked counts available entries with a link', () {
      final m = _merge(
        [_srv('42', 'Alpha')],
        [
          _entry(
            1,
            'Alpha',
            status: 5,
            link: const ForkServerLink(backend: _plex, serverId: 's1', itemId: '42'),
          ),
          _entry(2, 'Zed', status: 5),
        ],
      );
      expect(m.stats.linked, 1);
      expect(m.stats.available, 2);
    });
  });

  group('ranking', () {
    test('server wins score ties (CA1)', () {
      final srv = _srv('1', 'Alpha', year: 2000);
      final m = _merge([srv], [_entry(1, 'Alpha', year: 1990)]);
      expect(m.result.hits.length, 2);
      expect((m.result.hits.first as MediaSearchHit).item.serverId, 's1');
      expect((m.result.hits.last as MediaSearchHit).item.isCatalogItem, isTrue);
    });

    test('no truncation of server hits, candidates extended', () {
      final server = [for (var i = 0; i < 150; i++) _srv('$i', 'Alpha $i', year: 1900 + i)];
      final m = _merge(server, [_entry(1, 'Alpha extra', year: 2024)]);
      expect(m.result.hits.length, 151);
      expect(m.result.candidates.length, 151);
      m.result.candidates.add(server.first); // modifiable
      m.result.hits.add(m.result.hits.first);
    });

    test('episodes and people are never compared', () {
      final ep = _srv('5', 'Alpha', kind: MediaKind.episode);
      final m = _merge([ep], [_entry(1, 'Alpha')]);
      expect(m.stats.dedupTitle, 0);
      expect(m.stats.seerrRows, 1);
      expect(m.result.people, isEmpty);
    });

    test('late mode keeps the server result and ranks Overseerr rows apart', () {
      final server = _server([_srv('1', 'Alpha')]);
      final m = mergeSeerrSearch(
        server,
        [_entry(1, 'Alpha two', year: 2001), _entry(2, 'Alpha', year: 2002)],
        query: 'alpha',
        product: SeerrProduct.overseerr,
        mode: ForkSeerrMergeMode.late,
      );
      expect(identical(m.result, server), isTrue);
      expect(m.lateItems.length, 2);
      expect(m.lateHits.length, 2);
      expect((m.lateHits.first as MediaSearchHit).item.title, 'Alpha');
    });
  });
}
