// FORK: fiche-depuis-lecture — target of the player's detail button

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/player_details/player_details_target.dart';
import 'package:plezy/fork/player_details/route_history.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/catalog/catalog_item.dart';
import 'package:plezy/utils/media_navigation_helper.dart';

MediaItem _plexEpisode({String? grandparentId = 'show1', String? parentId = 'season1', String? serverId = 's1'}) =>
    MediaItem.plex(
      id: 'ep1',
      kind: MediaKind.episode,
      title: 'Episode',
      grandparentId: grandparentId,
      grandparentTitle: 'Show',
      parentId: parentId,
      parentIndex: 2,
      serverId: serverId,
    );

MediaItem _jellyfinEpisode() => const MediaItem.jellyfin(
  id: 'ep1',
  kind: MediaKind.episode,
  title: 'Episode',
  grandparentId: 'show1',
  grandparentTitle: 'Show',
  parentId: 'season1',
  parentIndex: 2,
  serverId: 's1',
);

const _plexMovie = MediaItem.plex(id: 'm1', kind: MediaKind.movie, title: 'Movie', serverId: 's1');
const _jellyfinMovie = MediaItem.jellyfin(id: 'm1', kind: MediaKind.movie, title: 'Movie', serverId: 's1');
const _clip = MediaItem.plex(id: 'c1', kind: MediaKind.clip, title: 'Bonus', serverId: 's1');

ForkDetailTag _tag(MediaKind kind, {String key = 's1:show1', bool isOffline = false, bool isCatalog = false}) =>
    ForkDetailTag(key: key, kind: kind, isOffline: isOffline, isCatalog: isCatalog);

void main() {
  group('forkPlayerDetailsTarget', () {
    for (final entry in {'plex': _plexEpisode(), 'jellyfin': _jellyfinEpisode()}.entries) {
      test('${entry.key} episode opens the series with its season and episode', () {
        final target = forkPlayerDetailsTarget(entry.value, isLive: false);
        expect(target, isA<ForkOpenDetail>());
        final open = target! as ForkOpenDetail;
        expect(open.label, ForkDetailsLabel.show);
        expect(open.target.metadata.kind, MediaKind.show);
        expect(open.target.metadata.id, 'show1');
        expect(open.target.initialSeasonId, 'season1');
        expect(open.target.initialSeasonIndex, 2);
        expect(open.target.initialEpisodeId, 'ep1');
      });
    }

    test('episode with only a season opens the season page', () {
      final target = forkPlayerDetailsTarget(_plexEpisode(grandparentId: null), isLive: false);
      final open = target! as ForkOpenDetail;
      expect(open.label, ForkDetailsLabel.show);
      expect(open.target.metadata.kind, MediaKind.season);
      expect(open.target.metadata.id, 'season1');
      expect(open.target.initialEpisodeId, 'ep1');
    });

    test('orphan episode has no target', () {
      expect(forkPlayerDetailsTarget(_plexEpisode(grandparentId: null, parentId: null), isLive: false), isNull);
    });

    for (final entry in {'plex': _plexMovie, 'jellyfin': _jellyfinMovie}.entries) {
      test('${entry.key} movie opens its own page', () {
        final open = forkPlayerDetailsTarget(entry.value, isLive: false)! as ForkOpenDetail;
        expect(open.label, ForkDetailsLabel.movie);
        expect(open.target.metadata.id, 'm1');
        expect(open.target.metadata.kind, MediaKind.movie);
      });
    }

    test('clip under a server show page returns to it with the show label', () {
      final target = forkPlayerDetailsTarget(_clip, isLive: false, detailBelow: _tag(MediaKind.show));
      expect(target, isA<ForkReturnToDetail>());
      expect((target! as ForkReturnToDetail).label, ForkDetailsLabel.show);
    });

    test('clip under a season page uses the show label', () {
      final target = forkPlayerDetailsTarget(_clip, isLive: false, detailBelow: _tag(MediaKind.season));
      expect((target! as ForkReturnToDetail).label, ForkDetailsLabel.show);
    });

    test('clip under an Explorer movie page returns to it with the movie label', () {
      final target = forkPlayerDetailsTarget(
        _clip,
        isLive: false,
        detailBelow: _tag(MediaKind.movie, key: 'catalog:{}', isCatalog: true),
      );
      expect((target! as ForkReturnToDetail).label, ForkDetailsLabel.movie);
    });

    test('clip without a detail page below has no target', () {
      expect(forkPlayerDetailsTarget(_clip, isLive: false), isNull);
    });

    test('live has no target', () {
      expect(forkPlayerDetailsTarget(_plexEpisode(), isLive: true), isNull);
      expect(forkPlayerDetailsTarget(_plexMovie, isLive: true), isNull);
    });

    test('item without a server id has no target', () {
      expect(forkPlayerDetailsTarget(_plexEpisode(serverId: null), isLive: false), isNull);
    });

    test('catalog item has no target', () {
      const catalog = CatalogItem(
        source: CatalogSourceId.trakt,
        kind: MediaKind.movie,
        title: 'Movie',
        ids: CatalogItemIds(tmdb: 1),
      );
      expect(forkPlayerDetailsTarget(catalog.toMediaItem(), isLive: false), isNull);
    });

    test('other kinds have no target', () {
      const track = MediaItem.plex(id: 't1', kind: MediaKind.track, serverId: 's1');
      expect(forkPlayerDetailsTarget(track, isLive: false), isNull);
    });
  });

  group('forkIsSameDetail', () {
    final target = mediaDetailNavigationTargetFor(_plexEpisode());
    final key = target.metadata.globalKey;

    test('same key and same offline flag', () {
      expect(forkIsSameDetail(_tag(MediaKind.show, key: key), target, isOffline: false), isTrue);
    });

    test('different key', () {
      expect(forkIsSameDetail(_tag(MediaKind.show, key: 's1:other'), target, isOffline: false), isFalse);
    });

    test('different offline flag', () {
      expect(forkIsSameDetail(_tag(MediaKind.show, key: key, isOffline: true), target, isOffline: false), isFalse);
    });

    test('catalog page is never the same', () {
      expect(forkIsSameDetail(_tag(MediaKind.show, key: key, isCatalog: true), target, isOffline: false), isFalse);
    });

    test('no tag', () {
      expect(forkIsSameDetail(null, target, isOffline: false), isFalse);
    });
  });
}
