// FORK: recherche-seerr — status badges drawn on the rows of the search results list
//
// The state is local to the search screen and handed to `MediaCard` (list mode) through an `InheritedWidget`, so server
// items are never marked and a late badge does not replace the element. See `docs/technique/recherche-seerr/plan.md`.

import 'package:flutter/material.dart';

import '../../media/catalog_item_ref.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../recent_requests/recent_request_badge.dart';

@immutable
class ForkSearchBadgeState {
  static const ForkSearchBadgeState off = ForkSearchBadgeState(query: '', enabled: false);

  /// The query these badges belong to.
  final String query;

  /// Overseerr was linked when this search started.
  final bool enabled;

  /// `globalKey` of the server shows that Overseerr reports as partially available.
  final Set<String> partialServerKeys;

  /// `globalKey` of the Overseerr rows (not on the server) → badge.
  final Map<String, ForkRequestBadge> seerrRowBadges;

  const ForkSearchBadgeState({
    required this.query,
    required this.enabled,
    this.partialServerKeys = const {},
    this.seerrRowBadges = const {},
  });

  /// The badge of [item], or null (CA6, CA6b, CA7, CA8, CA20).
  ForkRequestBadge? badgeFor(MediaItem item) {
    if (!enabled) return null;
    if (item.isCatalogItem) return seerrRowBadges[item.globalKey];
    if (item.serverId == null) return null;
    return switch (item.kind) {
      MediaKind.movie => ForkRequestBadge.available,
      MediaKind.show =>
        partialServerKeys.contains(item.globalKey) ? ForkRequestBadge.partial : ForkRequestBadge.available,
      _ => null,
    };
  }

  /// A copy extended with the data of a late Overseerr answer.
  ForkSearchBadgeState withLate({
    Set<String> partialServerKeys = const {},
    Map<String, ForkRequestBadge> seerrRowBadges = const {},
  }) => ForkSearchBadgeState(
    query: query,
    enabled: enabled,
    partialServerKeys: {...this.partialServerKeys, ...partialServerKeys},
    seerrRowBadges: {...this.seerrRowBadges, ...seerrRowBadges},
  );
}

class ForkSearchBadgeScope extends InheritedWidget {
  final ForkSearchBadgeState state;

  const ForkSearchBadgeScope({super.key, required this.state, required super.child});

  @override
  bool updateShouldNotify(ForkSearchBadgeScope old) => !identical(old.state, state);
}

/// The list-row badge of [item], or null when there is no scope above, [item] is not a [MediaItem] or has no badge.
Widget? forkSearchRowBadge(BuildContext context, Object item) {
  if (item is! MediaItem) return null;
  final scope = context.dependOnInheritedWidgetOfExactType<ForkSearchBadgeScope>();
  if (scope == null) return null;
  final badge = scope.state.badgeFor(item);
  if (badge == null) return null;
  return forkRequestBadgeOverlay(badge, listRow: true);
}
