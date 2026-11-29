// FORK: fiche-depuis-lecture — navigation stack knowledge (D17)

import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../media/media_kind.dart';
import '../../models/catalog/catalog_item.dart';

/// Identity of a detail page route, used to recognise "the same title" under
/// the video player and the detail page of a bonus clip.
@immutable
class ForkDetailTag {
  /// `metadata.globalKey` for a server detail page, `'catalog:<ids>'` for an
  /// Explorer (catalog) detail page.
  final String key;
  final MediaKind kind;
  final bool isOffline;
  final bool isCatalog;

  const ForkDetailTag({required this.key, required this.kind, required this.isOffline, required this.isCatalog});

  /// Tag of an Explorer detail page: only the identity of the item matters.
  factory ForkDetailTag.catalog(CatalogItem item) => ForkDetailTag(
    key: 'catalog:${jsonEncode(item.ids.toJson())}',
    kind: item.kind,
    isOffline: false,
    isCatalog: true,
  );

  @override
  bool operator ==(Object other) =>
      other is ForkDetailTag &&
      other.key == key &&
      other.kind == kind &&
      other.isOffline == isOffline &&
      other.isCatalog == isCatalog;

  @override
  int get hashCode => Object.hash(key, kind, isOffline, isCatalog);
}

final Expando<ForkDetailTag> _tags = Expando<ForkDetailTag>('ForkDetailTag');

/// Marks [route] as a detail page. No effect when [route] is null.
void forkTagDetailRoute(Route<dynamic>? route, ForkDetailTag tag) {
  if (route == null) return;
  _tags[route] = tag;
}

/// The detail tag of [route], or null when it is not a marked detail page.
ForkDetailTag? forkDetailTagOf(Route<dynamic>? route) {
  if (route == null) return null;
  return _tags[route];
}

/// Read-only observer that keeps the route stack of a [Navigator], which
/// Flutter does not expose. It never navigates. One observer per navigator
/// (D17): extend this class or add a tag rather than creating another one.
class ForkRouteHistory extends NavigatorObserver {
  static final Expando<ForkRouteHistory> _byNavigator = Expando<ForkRouteHistory>('ForkRouteHistory');

  final List<Route<dynamic>> _routes = [];
  final List<void Function(Route<dynamic>)> _goneListeners = [];

  /// The history attached to [navigator], or null when none was observed yet.
  static ForkRouteHistory? of(NavigatorState navigator) => _byNavigator[navigator];

  /// The route directly under [route] (null when [route] is unknown or first).
  Route<dynamic>? routeBelow(Route<dynamic>? route) {
    if (route == null) return null;
    final index = _routes.indexOf(route);
    if (index <= 0) return null;
    return _routes[index - 1];
  }

  bool contains(Route<dynamic> route) => _routes.contains(route);

  void addRouteGoneListener(void Function(Route<dynamic>) cb) => _goneListeners.add(cb);

  void removeRouteGoneListener(void Function(Route<dynamic>) cb) => _goneListeners.remove(cb);

  void _gone(Route<dynamic> route) {
    if (!_routes.remove(route)) return;
    for (final cb in List.of(_goneListeners)) {
      cb(route);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final nav = navigator;
    if (nav != null) _byNavigator[nav] = this;
    _routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _gone(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _gone(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final nav = navigator;
    if (nav != null) _byNavigator[nav] = this;
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (newRoute != null) {
      if (index >= 0) {
        _routes[index] = newRoute;
      } else {
        _routes.add(newRoute);
      }
    } else if (index >= 0) {
      _routes.removeAt(index);
    }
    if (oldRoute != null) {
      for (final cb in List.of(_goneListeners)) {
        cb(oldRoute);
      }
    }
  }
}
