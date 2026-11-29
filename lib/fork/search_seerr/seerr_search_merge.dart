// FORK: recherche-seerr — pure merge of the media-server search result with the Overseerr titles
//
// No I/O here: the session (`seerr_search_session.dart`) feeds this with what it has at hand. See
// `docs/technique/recherche-seerr/plan.md`.

import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/search_hit.dart';
import '../../models/seerr/seerr_media.dart';
import '../../models/seerr/seerr_session.dart';
import '../../services/data_aggregation_service.dart';
import '../../utils/search_relevance.dart';
import '../recent_requests/recent_request_badge.dart';
import '../recent_requests/server_link.dart';
import 'seerr_search_entry.dart';

enum ForkSeerrMergeMode { mixed, late }

class ForkSeerrMerge {
  /// `mixed`: the merged result; `late`: the server result, unchanged.
  final SearchAggregationResult result;

  /// `late` only: the Overseerr rows, ranked among themselves.
  final List<SearchHit> lateHits;

  /// `late` only: the same rows as items (candidates pool).
  final List<MediaItem> lateItems;

  /// `globalKey` of the server shows that Overseerr reports as partially available.
  final Set<String> partialServerKeys;

  /// `globalKey` of the Overseerr rows (not on the server) → badge.
  final Map<String, ForkRequestBadge> seerrRowBadges;

  final ({int dedupLink, int dedupTitle, int hiddenAvailable, int linked, int available, int seerrRows}) stats;

  const ForkSeerrMerge({
    required this.result,
    required this.lateHits,
    required this.lateItems,
    required this.partialServerKeys,
    required this.seerrRowBadges,
    required this.stats,
  });
}

String _normalizeId(String id) => id.toLowerCase().replaceAll('-', '');

bool _isTitleKind(MediaKind kind) => kind == MediaKind.movie || kind == MediaKind.show;

/// Merges [entries] into [server] (CA1, CA2, CA3, CA4, CA6, CA6b, CA7, CA8, CA13).
ForkSeerrMerge mergeSeerrSearch(
  SearchAggregationResult server,
  List<ForkSeerrSearchEntry> entries, {
  required String query,
  required SeerrProduct product,
  required ForkSeerrMergeMode mode,
}) {
  // Server titles only: episodes, seasons and people are never compared.
  final serverTitles = [
    for (final c in server.candidates)
      if (_isTitleKind(c.kind)) c,
  ];
  final byTitle = <(MediaKind, String), List<MediaItem>>{};
  for (final c in serverTitles) {
    for (final t in {normalizeSearchText(c.title), normalizeSearchText(c.originalTitle)}) {
      if (t.isNotEmpty) byTitle.putIfAbsent((c.kind, t), () => []).add(c);
    }
  }

  Set<String> titlesOf(String? title, String? original) =>
      {normalizeSearchText(title), normalizeSearchText(original)}..remove('');

  MediaItem? matchLink(ForkSeerrSearchEntry e, ForkServerLink? link) {
    if (link == null) return null;
    final id = _normalizeId(link.itemId);
    final wanted = titlesOf(e.catalogItem.title, e.catalogItem.originalTitle);
    for (final c in serverTitles) {
      if (c.kind != e.kind || _normalizeId(c.id) != id) continue;
      if (link.serverId != null) {
        if (c.serverId == link.serverId) return c;
      } else if (titlesOf(c.title, c.originalTitle).any(wanted.contains)) {
        return c;
      }
    }
    return null;
  }

  MediaItem? matchTitle(ForkSeerrSearchEntry e) {
    final year = e.catalogItem.year;
    if (year == null) return null;
    final wanted = titlesOf(e.catalogItem.title, e.catalogItem.originalTitle);
    for (final t in wanted) {
      for (final c in byTitle[(e.kind, t)] ?? const <MediaItem>[]) {
        final cy = c.year;
        if (cy != null && (cy - year).abs() <= 1) return c;
      }
    }
    return null;
  }

  final partialServerKeys = <String>{};
  final seerrRowBadges = <String, ForkRequestBadge>{};
  final seerrItems = <MediaItem>[];
  var dedupLink = 0;
  var dedupTitle = 0;
  var hiddenAvailable = 0;
  var linked = 0;
  var available = 0;

  for (final e in entries) {
    final badge = forkRequestBadgeFor(e.request, product);
    final isAvailable = badge == ForkRequestBadge.available || badge == ForkRequestBadge.partial;
    if (isAvailable) {
      available++;
      if (e.request.link != null || e.request.link4k != null) linked++;
    }

    var match = matchLink(e, e.request.link) ?? matchLink(e, e.request.link4k);
    if (match != null) {
      dedupLink++;
    } else {
      match = matchTitle(e);
      if (match != null) dedupTitle++;
    }

    if (match != null) {
      if (e.kind == MediaKind.show && badge == ForkRequestBadge.partial) partialServerKeys.add(match.globalKey);
      continue;
    }

    final hd = SeerrMediaStatus.resolve(e.request.mediaStatusCode, product);
    final uhd = SeerrMediaStatus.resolve(e.request.mediaStatus4kCode, product);
    bool avail(SeerrMediaStatus s) => s == SeerrMediaStatus.available || s == SeerrMediaStatus.partiallyAvailable;
    if (avail(hd) || avail(uhd)) {
      hiddenAvailable++;
      continue;
    }

    final item = e.catalogItem.toMediaItem().copyWith(originalTitle: e.catalogItem.originalTitle);
    seerrItems.add(item);
    if (badge != null) seerrRowBadges[item.globalKey] = badge;
  }

  final seerrHits = <SearchHit>[for (final i in seerrItems) MediaSearchHit(i)];
  final stats = (
    dedupLink: dedupLink,
    dedupTitle: dedupTitle,
    hiddenAvailable: hiddenAvailable,
    linked: linked,
    available: available,
    seerrRows: seerrItems.length,
  );

  if (mode == ForkSeerrMergeMode.late) {
    return ForkSeerrMerge(
      result: server,
      lateHits: rankSearchHits(seerrHits, query),
      lateItems: seerrItems,
      partialServerKeys: partialServerKeys,
      seerrRowBadges: seerrRowBadges,
      stats: stats,
    );
  }

  final merged = (
    hits: rankSearchHits([...server.hits, ...seerrHits], query),
    candidates: <MediaItem>[...server.candidates, ...seerrItems],
    people: server.people,
    succeededServerIds: server.succeededServerIds,
    cancelledServerIds: server.cancelledServerIds,
    failedServerIds: server.failedServerIds,
  );
  return ForkSeerrMerge(
    result: merged,
    lateHits: <SearchHit>[],
    lateItems: <MediaItem>[],
    partialServerKeys: partialServerKeys,
    seerrRowBadges: seerrRowBadges,
    stats: stats,
  );
}
