// FORK: fiche-depuis-lecture — where the player's detail button leads

import '../../media/catalog_item_ref.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../utils/media_navigation_helper.dart';
import 'route_history.dart';

enum ForkDetailsLabel { show, movie }

sealed class ForkDetailsTarget {
  const ForkDetailsTarget();
}

/// Open the detail page of the item's title (series, season or movie).
class ForkOpenDetail extends ForkDetailsTarget {
  final MediaDetailNavigationTarget target;
  final ForkDetailsLabel label;
  const ForkOpenDetail(this.target, this.label);
}

/// Leave the player: the detail page right under it is the destination.
class ForkReturnToDetail extends ForkDetailsTarget {
  final ForkDetailsLabel label;
  const ForkReturnToDetail(this.label);
}

/// Target of the player's detail button, or null when there is none.
/// [detailBelow] is the tag of the route right under the player, if any.
ForkDetailsTarget? forkPlayerDetailsTarget(MediaItem item, {required bool isLive, ForkDetailTag? detailBelow}) {
  if (isLive || item.serverId == null || item.isCatalogItem) return null;
  switch (item.kind) {
    case MediaKind.episode:
      if (item.grandparentId == null && item.parentId == null) return null;
      return ForkOpenDetail(mediaDetailNavigationTargetFor(item), ForkDetailsLabel.show);
    case MediaKind.movie:
      return ForkOpenDetail(mediaDetailNavigationTargetFor(item), ForkDetailsLabel.movie);
    case MediaKind.clip:
      if (detailBelow == null) return null;
      final isShow = detailBelow.kind == MediaKind.show || detailBelow.kind == MediaKind.season;
      return ForkReturnToDetail(isShow ? ForkDetailsLabel.show : ForkDetailsLabel.movie);
    default:
      return null;
  }
}

/// Whether [tag] is the server detail page that [target] would open.
bool forkIsSameDetail(ForkDetailTag? tag, MediaDetailNavigationTarget target, {required bool isOffline}) {
  if (tag == null) return false;
  return !tag.isCatalog && tag.key == target.metadata.globalKey && tag.isOffline == isOffline;
}
