// FORK: fiche-depuis-lecture — detail-page button of the player's icon group

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../watch_together/providers/watch_together_provider.dart';
import '../../widgets/video_controls/video_control_button.dart';
import '../../mpv/mpv.dart';
import 'player_details_binding.dart';
import 'player_details_navigation.dart';
import 'player_details_target.dart';
import 'route_history.dart';

/// What the button shows and does.
@immutable
class ForkPlayerDetailsEntry {
  final String label;
  final VoidCallback onPressed;
  const ForkPlayerDetailsEntry({required this.label, required this.onPressed});
}

/// The entry of the detail button for [player], or null when the button must
/// be absent (no binding, live, watch together, first screen, no target).
ForkPlayerDetailsEntry? forkPlayerDetailsEntryFor(BuildContext context, Player player) {
  final details = ForkPlayerDetails.of(player);
  if (details == null || details.isLive) return null;
  if (context.watch<WatchTogetherProvider?>()?.isInSession == true) return null;
  final navigator = Navigator.of(context);
  if (!navigator.canPop()) return null;

  final below = ForkRouteHistory.of(navigator)?.routeBelow(ModalRoute.of(context));
  final target = forkPlayerDetailsTarget(details.metadata, isLive: details.isLive, detailBelow: forkDetailTagOf(below));
  if (target == null) return null;

  final label = switch (target) {
    ForkOpenDetail(:final label) => label,
    ForkReturnToDetail(:final label) => label,
  };
  return ForkPlayerDetailsEntry(
    label: label == ForkDetailsLabel.show ? t.fork.playerDetails.show : t.fork.playerDetails.movie,
    onPressed: () => openForkPlayerDetails(context, details, target),
  );
}

/// Icon button that shows its label while focused.
class ForkPlayerDetailsButton extends StatefulWidget {
  final ForkPlayerDetailsEntry entry;
  final FocusNode? focusNode;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;
  final ValueChanged<bool>? onFocusChange;

  const ForkPlayerDetailsButton({super.key, required this.entry, this.focusNode, this.onKeyEvent, this.onFocusChange});

  @override
  State<ForkPlayerDetailsButton> createState() => _ForkPlayerDetailsButtonState();
}

class _ForkPlayerDetailsButtonState extends State<ForkPlayerDetailsButton> {
  @override
  void initState() {
    super.initState();
    widget.focusNode?.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(ForkPlayerDetailsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_onFocus);
      widget.focusNode?.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode?.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final hasFocus = widget.focusNode?.hasFocus ?? false;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: VideoControlButton(
        icon: Symbols.info_rounded,
        tooltip: entry.label,
        semanticLabel: entry.label,
        label: hasFocus ? entry.label : null,
        focusNode: widget.focusNode,
        onKeyEvent: widget.onKeyEvent,
        onFocusChange: widget.onFocusChange,
        onPressed: entry.onPressed,
      ),
    );
  }
}
