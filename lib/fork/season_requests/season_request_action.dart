// FORK: demande-saisons-manquantes — the "Request" action of the series detail screen and its row-fitting helper
//
// Builds the action only; the upstream hooks (`action_buttons.dart`) call [forkSeasonRequestAction] and
// [forkWithSeasonRequest]. The button sits right before the upstream "⋮" action (see [forkDetailMoreActionLabel]).
// See `docs/technique/demande-saisons-manquantes/plan.md` and `docs/technique/bouton-demande-cloche/plan.md`.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_action_bar.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../providers/catalog_sources_provider.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/seerr_request_sheet.dart';
import '../recent_requests/recent_requests_repository.dart';
import 'season_request_controller.dart';

/// debugLabel of the upstream ⋮ action in action_buttons.dart
const String forkDetailMoreActionLabel = 'detail_more';

/// Same signature as the local `iconActionButton` of the detail screen's action buttons.
typedef ForkIconActionButton =
    Widget Function(
      FocusableActionBuildState state, {
      required Widget icon,
      required VoidCallback? onPressed,
      String? tooltip,
      Color? foregroundColor,
    });

/// One flag per detail-screen visit: ignores a second OK while the sheet is open.
final Expando<bool> _opening = Expando('ForkSeasonRequestOpening');

/// The "Request" action for [metadata], or null when the button must not show (yet).
FocusableAction? forkSeasonRequestAction(
  BuildContext context,
  MediaItem metadata, {
  required Object visit,
  required bool Function() isAlive,
  required bool offline,
  required MediaServerClient? serverClient,
  required ForkIconActionButton button,
}) {
  final controller = context.watch<ForkSeasonRequestController?>();
  if (controller == null) return null;

  final source = context.read<CatalogSourcesProvider?>()?.seerrSource;
  final state = controller.stateFor(
    visit,
    item: metadata,
    offline: offline,
    serverClient: serverClient,
    source: source,
    routeAnimation: ModalRoute.of(context)?.animation,
    isAlive: isAlive,
  );
  final tmdbId = state.tmdbId;
  if (state.status != ForkSeasonRequestStatus.visible || tmdbId == null || source == null) return null;

  final visitClient = source.client;

  Future<void> open() async {
    if (_opening[visit] == true) return;
    final node = FocusManager.instance.primaryFocus;

    final live = context.read<CatalogSourcesProvider?>()?.seerrSource;
    if (live == null || !identical(live.client, visitClient) || !live.canRequest(MediaKind.show)) return;

    _opening[visit] = true;
    try {
      await showSeerrRequestSheet(
        context,
        source: live,
        kind: MediaKind.show,
        tmdbId: tmdbId,
        title: metadata.title ?? '',
      );
    } finally {
      _opening[visit] = false;
    }
    ForkRecentRequestsRepository.of(live.client).invalidateList();

    if (context.mounted && InputModeTracker.isKeyboardMode(context, listen: false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (node != null && node.context != null && node.canRequestFocus) node.requestFocus();
      });
    }
  }

  return FocusableAction(
    debugLabel: 'fork_season_request',
    onPressed: open,
    builder: (context, state) => button(
      state,
      icon: const AppIcon(Symbols.notifications_rounded, fill: 1),
      onPressed: open,
      tooltip: t.seerr.request,
    ),
  );
}

/// Inserts [fork] right before ⋮ ([forkDetailMoreActionLabel]) when the row is the full one and still fits, or appends
/// it when ⋮ is absent. Otherwise leaves [actions] untouched. Never mutates [actions] (upstream reuses [allActions]).
List<FocusableAction> forkWithSeasonRequest(
  BuildContext context,
  List<FocusableAction> actions, {
  required List<FocusableAction> allActions,
  required FocusableAction? fork,
  required bool Function(List<FocusableAction>) fits,
  required Object visit,
}) {
  if (fork == null) return actions;
  if (identical(actions, allActions) && fits([...actions, fork])) {
    final result = [...actions];
    final moreIndex = result.indexWhere((a) => a.debugLabel == forkDetailMoreActionLabel);
    if (moreIndex < 0) {
      result.add(fork);
    } else {
      result.insert(moreIndex, fork);
    }
    return result;
  }
  context.read<ForkSeasonRequestController?>()?.noteRowFull(visit);
  return actions;
}
