// FORK: fiche-depuis-lecture — leave the player and open the title's detail page

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../screens/media_detail_screen.dart';
import '../../utils/app_logger.dart';
import '../../utils/media_navigation_helper.dart';
import 'player_details_binding.dart';
import 'player_details_target.dart';
import 'route_history.dart';

/// Fallback of decision 4: when true, the detail page is pushed only once the
/// player exit completed (stopped player removed first), instead of in the
/// same event-loop turn. Switch it on only if the memory check on the Fire TV
/// Stick (R15 of the plan) shows pressure during the first second.
const bool kForkDetailsOpenAfterExit = false;

/// How long a stopped player may stay under a detail page before the fork
/// stops waiting for it (decision 8).
const Duration kForkCoveredPlayerMaxWait = Duration(milliseconds: 1500);

const Duration _kPollInterval = Duration(milliseconds: 50);

typedef ForkDetailRouteBuilder = Route<dynamic> Function(MediaDetailNavigationTarget target, bool isOffline);

Route<dynamic> _defaultDetailRoute(MediaDetailNavigationTarget target, bool isOffline) => mediaDetailRoute(
  metadata: target.metadata,
  isOffline: isOffline,
  initialSeasonIndex: target.initialSeasonIndex,
  initialSeasonId: target.initialSeasonId,
  initialEpisodeId: target.initialEpisodeId,
);

/// Leaves the player (same exit as Back, full stop) and opens [target].
///
/// [openAfterExit] and [detailRouteBuilder] exist for tests only.
Future<void> openForkPlayerDetails(
  BuildContext context,
  ForkPlayerDetails details,
  ForkDetailsTarget target, {
  @visibleForTesting bool openAfterExit = kForkDetailsOpenAfterExit,
  @visibleForTesting ForkDetailRouteBuilder detailRouteBuilder = _defaultDetailRoute,
}) async {
  final sw = Stopwatch()..start();
  appLogger.i('[fiche-depuis-lecture] ok');

  final navigator = Navigator.of(context);
  final playerRoute = ModalRoute.of(context);
  final history = ForkRouteHistory.of(navigator);
  final below = history?.routeBelow(playerRoute);
  final belowTag = forkDetailTagOf(below);

  final exit = details.beginExit();
  if (exit == null) return;

  // The detail page right under the player is the destination: leaving is enough.
  if (target is! ForkOpenDetail) return;
  final openTarget = target.target;

  if (openAfterExit) {
    await exit;
    if (!navigator.mounted) return;
  } else {
    forkMarkCoveredPlayer(navigator, playerRoute, history);
  }

  final route = detailRouteBuilder(openTarget, details.isOffline);
  unawaited(navigator.push<dynamic>(route));

  // At most one detail page per title: drop the one the player was launched from.
  if (below != null && below.isActive && forkIsSameDetail(belowTag, openTarget, isOffline: details.isOffline)) {
    navigator.removeRoute(below);
  }

  _logWhenReady(route, sw);
}

/// Logs how long the first focus took inside [route] (cap 10 s).
void _logWhenReady(Route<dynamic> route, Stopwatch sw) {
  Timer? cap;
  late final VoidCallback listener;
  void stop() {
    cap?.cancel();
    FocusManager.instance.removeListener(listener);
  }

  listener = () {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    if (focusContext == null || !focusContext.mounted) return;
    if (ModalRoute.of(focusContext) != route) return;
    stop();
    appLogger.i('[fiche-depuis-lecture] ready ${sw.elapsedMilliseconds} ms');
  };
  cap = Timer(const Duration(seconds: 10), stop);
  FocusManager.instance.addListener(listener);
}

class _CoveredMark {
  final Timer timer;
  final void Function() clear;
  _CoveredMark(this.timer, this.clear);
}

final Expando<_CoveredMark> _covered = Expando<_CoveredMark>('ForkCoveredPlayer');

/// Records that the fork left a stopped player under a detail page on
/// [navigator]. Cleared when [history] reports [playerRoute] gone, or after
/// [kForkCoveredPlayerMaxWait].
@visibleForTesting
void forkMarkCoveredPlayer(NavigatorState navigator, Route<dynamic>? playerRoute, ForkRouteHistory? history) {
  _covered[navigator]?.clear();
  late final _CoveredMark mark;
  void onGone(Route<dynamic> gone) {
    if (gone == playerRoute) mark.clear();
  }

  void clear() {
    mark.timer.cancel();
    history?.removeRouteGoneListener(onGone);
    if (identical(_covered[navigator], mark)) _covered[navigator] = null;
  }

  mark = _CoveredMark(Timer(kForkCoveredPlayerMaxWait, () => clear()), clear);
  _covered[navigator] = mark;
  history?.addRouteGoneListener(onGone);
}

/// Null when the fork left no player under a detail page on [navigator], or
/// when [stillActive] is already false. Otherwise a future that completes as
/// soon as [stillActive] turns false, or after [kForkCoveredPlayerMaxWait].
Future<void>? forkCoveredPlayerRetirement(NavigatorState navigator, bool Function() stillActive) {
  if (_covered[navigator] == null || !stillActive()) return null;
  final done = Completer<void>();
  var elapsed = Duration.zero;
  Timer.periodic(_kPollInterval, (timer) {
    elapsed += _kPollInterval;
    if (!stillActive() || elapsed >= kForkCoveredPlayerMaxWait) {
      timer.cancel();
      appLogger.i('[fiche-depuis-lecture] waited ${elapsed.inMilliseconds} ms for covered player');
      done.complete();
    }
  });
  return done.future;
}
