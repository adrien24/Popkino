// FORK: recherche-seerr — reads a raw Seerr `/search` page into entries carrying the media state of each title
//
// The shared Seerr models omit the `mediaInfo` fields we need (links to the media server, download status), so the
// raw JSON is read here and joined with the catalog items the shared mapper produced. See
// `docs/technique/recherche-seerr/plan.md`.

import '../../media/media_kind.dart';
import '../../models/catalog/catalog_item.dart';
import '../../models/seerr/seerr_request.dart';
import '../recent_requests/recent_request.dart';

/// Maximum number of Overseerr titles kept per search (first page only).
const int kForkSeerrSearchMaxEntries = 20;

class ForkSeerrSearchEntry {
  final CatalogItem catalogItem;

  /// Media state from `/search` plus the user's own requests.
  final ForkRecentRequest request;

  const ForkSeerrSearchEntry({required this.catalogItem, required this.request});

  MediaKind get kind => request.kind;
  int get tmdbId => request.tmdbId;
}

/// Pairs the movie / TV results of a `/search` [json] with their [items] (same kind and TMDB id), in Seerr's order.
/// The state always comes from `/search`; [myRequests] only supplies the user's own requests. Malformed elements are
/// skipped, never thrown.
List<ForkSeerrSearchEntry> parseSeerrSearchEntries(
  Map<String, dynamic> json,
  List<CatalogItem> items, {
  List<ForkRecentRequest>? myRequests,
}) {
  final results = json['results'];
  if (results is! List) return const [];

  final itemsByKey = <(MediaKind, int), CatalogItem>{};
  for (final item in items) {
    final tmdb = item.ids.tmdb;
    if (tmdb != null) itemsByKey.putIfAbsent((item.kind, tmdb), () => item);
  }
  final mine = <(MediaKind, int), ForkRecentRequest>{};
  for (final r in myRequests ?? const <ForkRecentRequest>[]) {
    mine.putIfAbsent((r.kind, r.tmdbId), () => r);
  }

  final seen = <(MediaKind, int)>{};
  final entries = <ForkSeerrSearchEntry>[];
  for (final raw in results) {
    if (entries.length >= kForkSeerrSearchMaxEntries) break;
    try {
      if (raw is! Map) continue;
      final kind = switch (raw['mediaType']) {
        'movie' => MediaKind.movie,
        'tv' => MediaKind.show,
        _ => null,
      };
      final id = raw['id'];
      if (kind == null || id is! int) continue;
      final key = (kind, id);
      final item = itemsByKey[key];
      if (item == null || !seen.add(key)) continue;

      final mediaInfo = raw['mediaInfo'];
      final own = mine[key];
      entries.add(
        ForkSeerrSearchEntry(
          catalogItem: item,
          request: forkRecentRequestFromMedia(
            mediaInfo is Map ? mediaInfo : const {},
            kind: kind,
            tmdbId: id,
            myRequests: own?.myRequests ?? const <SeerrRequest>[],
            latestRequestId: own?.latestRequestId ?? 0,
          ),
        ),
      );
    } catch (_) {
      continue;
    }
  }
  return entries;
}
