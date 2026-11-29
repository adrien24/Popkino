import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../../focus/dpad_navigator.dart';
import '../../mpv/mpv.dart';
import '../../utils/app_logger.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/video_controls/models/track_controls_state.dart';
import '../../widgets/video_controls/sheets/sheet_split_columns.dart';
import '../../widgets/video_controls/sheets/subtitle_search_sheet.dart';
import '../../widgets/video_controls/sheets/track_sheet.dart';
import 'key_interceptor.dart';
import 'menu_key_rule.dart';

const _logTag = '[touche-menu-sous-titres]';

/// Maximum number of frames spent looking for the playing track to focus.
const _maxFocusFrames = 15;

/// Everything the Menu key needs from the player, as closures read at key time.
class ForkMenuTrackSheetHost {
  const ForkMenuTrackSheetHost({
    required this.context,
    required this.isActive,
    required this.player,
    required this.trackControlsState,
    required this.controlsVisible,
    required this.contentStripVisible,
    required this.promptOpen,
    required this.onSheetOpened,
    required this.onSheetClosed,
    required this.claimSurfaceFocus,
  });

  final BuildContext Function() context;

  /// Mounted and the player route is the current one.
  final bool Function() isActive;
  final Player Function() player;
  final TrackControlsState Function() trackControlsState;
  final bool Function() controlsVisible;
  final bool Function() contentStripVisible;
  final bool Function() promptOpen;
  final VoidCallback onSheetOpened;
  final VoidCallback onSheetClosed;
  final VoidCallback claimSurfaceFocus;
}

/// Opens, closes and focuses the audio & subtitles sheet from the Menu key.
abstract final class ForkMenuTrackSheet {
  static _MenuTrackSheetController? _current;

  /// Registers [host] with the key interceptor and returns the removal function.
  /// Only one host is active at a time: a new one replaces the previous one.
  static VoidCallback attach(ForkMenuTrackSheetHost host) {
    _current?.detach();
    final controller = _MenuTrackSheetController(host);
    _current = controller;
    controller._unregister = ForkKeyInterceptor.register(controller.claim);
    return () {
      controller.detach();
      if (identical(_current, controller)) _current = null;
    };
  }
}

/// One open of the sheet by the Menu key (restore info and timing).
class _Session {
  _Session({required this.restoreNode, required this.wasVisible, required this.controller});

  final FocusNode? restoreNode;
  final bool wasVisible;
  final OverlaySheetController controller;
  final Stopwatch stopwatch = Stopwatch()..start();
  bool closed = false;
  bool closedByMenu = false;
}

class _MenuTrackSheetController {
  _MenuTrackSheetController(this.host);

  final ForkMenuTrackSheetHost host;
  VoidCallback? _unregister;
  bool _detached = false;

  LogicalKeyboardKey? _heldKey;
  bool _closing = false;
  VoidCallback? _closingListener;
  _Session? _session;

  void detach() {
    _detached = true;
    _clearClosingListener();
    _unregister?.call();
    _unregister = null;
  }

  bool claim(KeyEvent event, {required bool simulated}) {
    if (_detached || !event.logicalKey.isContextMenuKey) return false;

    if (event is KeyDownEvent) {
      // A new press always starts clean: the simulator can drop a key up when
      // the pressed node is unmounted by the action itself.
      _heldKey = null;
      final action = _decide();
      if (action == ForkMenuKeyAction.pass) return false;
      _heldKey = event.logicalKey;
      _execute(action, simulated: simulated);
      return true;
    }

    if (_heldKey != event.logicalKey) return false;
    if (event is KeyUpEvent) _heldKey = null;
    return true;
  }

  // ---------------------------------------------------------------- decision

  _Decision? _lastDecision;

  ForkMenuKeyAction _decide() {
    final isTv = PlatformDetector.isTV();
    if (!isTv || !host.isActive()) return ForkMenuKeyAction.pass;

    final context = host.context();
    final controller = OverlaySheetController.maybeOf(context);
    if (controller == null) return ForkMenuKeyAction.pass;

    final sheetOpen = controller.isOpen;
    if (!sheetOpen) _closing = false;

    final primary = FocusManager.instance.primaryFocus;
    final focusContext = primary?.context;
    final focusInTrackSheet =
        focusContext != null &&
        (focusContext.findAncestorWidgetOfExactType<TrackSheet>() != null ||
            focusContext.findAncestorWidgetOfExactType<SubtitleSearchSheet>() != null);
    final textInputFocused =
        focusContext != null &&
        (focusContext.widget is EditableText || focusContext.findAncestorWidgetOfExactType<EditableText>() != null);
    final stripVisible = host.contentStripVisible();
    final promptOpen = host.promptOpen();

    final action = forkMenuKeyAction(
      isTv: isTv,
      playerRouteCurrent: true,
      sheetOpen: sheetOpen,
      focusInTrackSheet: focusInTrackSheet,
      textInputFocused: textInputFocused,
      sheetClosing: _closing,
      contentStripVisible: stripVisible,
      promptOpen: promptOpen,
    );
    _lastDecision = _Decision(
      controller: controller,
      reason: action == ForkMenuKeyAction.swallow
          ? (sheetOpen ? 'sheet-other' : (stripVisible ? 'strip' : 'prompt'))
          : '-',
    );
    return action;
  }

  void _execute(ForkMenuKeyAction action, {required bool simulated}) {
    final decision = _lastDecision!;
    appLogger.d(
      '$_logTag key action=${action.name} source=${simulated ? 'simulated' : 'native'} '
      'chrome=${_chrome(host.controlsVisible())} reason=${decision.reason}',
    );
    switch (action) {
      case ForkMenuKeyAction.open:
        _open(decision.controller);
      case ForkMenuKeyAction.close:
        _close(decision.controller);
      case ForkMenuKeyAction.swallow:
      case ForkMenuKeyAction.pass:
        break;
    }
  }

  String _chrome(bool visible) => visible ? 'visible' : 'hidden';

  // -------------------------------------------------------------------- open

  void _open(OverlaySheetController controller) {
    _closing = false;
    _clearClosingListener();
    final session = _Session(
      restoreNode: FocusManager.instance.primaryFocus,
      wasVisible: host.controlsVisible(),
      controller: controller,
    );
    _session = session;

    host.onSheetOpened();
    final result = controller.show<void>(
      builder: (_) => TrackSheet(player: host.player(), trackControlsState: host.trackControlsState()),
    );
    result.whenComplete(() => _onSheetComplete(session));

    _afterNextFrame(() => _logOpened(session));
    _placeFocus(session);
  }

  void _logOpened(_Session session) {
    if (session.closed || !session.controller.isOpen) return;
    appLogger.d('$_logTag opened in ${session.stopwatch.elapsedMilliseconds} ms');
  }

  // ------------------------------------------------------------------- focus

  void _placeFocus(_Session session) {
    var frames = 0;
    FocusNode? firstSeen;

    void fallback(String reason) => appLogger.d('$_logTag focus fallback=first reason=$reason');

    void step() {
      if (_detached) return;
      if (session.closed || !session.controller.isOpen) {
        fallback('closed');
        return;
      }
      frames++;
      final primary = FocusManager.instance.primaryFocus;
      if (primary?.context?.findAncestorWidgetOfExactType<TrackSheet>() != null) {
        firstSeen ??= primary;
        if (!identical(primary, firstSeen)) {
          fallback('moved');
          return;
        }
        final found = _findPlayingRow(primary!);
        if (found != null) {
          found.node.requestFocus();
          appLogger.d(
            '$_logTag focus column=${found.column} selected=true after $frames frames '
            'in ${session.stopwatch.elapsedMilliseconds} ms',
          );
          return;
        }
      }
      if (frames >= _maxFocusFrames) {
        fallback('timeout');
        return;
      }
      _afterNextFrame(step);
    }

    _afterNextFrame(step);
  }

  _FocusTarget? _findPlayingRow(FocusNode primary) {
    final scope = primary.enclosingScope;
    final primaryContext = primary.context;
    if (scope == null || primaryContext == null) return null;
    final split = primaryContext.findAncestorWidgetOfExactType<SheetSplitColumns>();

    for (final node in scope.traversalDescendants) {
      final nodeContext = node.context;
      if (nodeContext == null) continue;
      final tile = nodeContext.findAncestorWidgetOfExactType<FocusableListTile>();
      if (tile == null || !tile.selected) continue;
      if (split == null) return _FocusTarget(node, 'single');
      if (_hasAncestorWidget(nodeContext, split.end)) return _FocusTarget(node, 'subtitles');
    }
    return null;
  }

  bool _hasAncestorWidget(BuildContext context, Widget widget) {
    var found = false;
    context.visitAncestorElements((element) {
      if (identical(element.widget, widget)) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  // ------------------------------------------------------------------- close

  void _close(OverlaySheetController controller) {
    _closing = true;
    _session?.closedByMenu = true;
    _clearClosingListener();
    // The sheet decrements this counter when the close animation is over: that
    // ends the closing window even for a sheet we did not open ourselves.
    final startCount = OverlaySheetController.openSheetCount.value;
    void listener() {
      if (OverlaySheetController.openSheetCount.value < startCount) {
        _closing = false;
        _clearClosingListener();
      }
    }

    _closingListener = listener;
    OverlaySheetController.openSheetCount.addListener(listener);
    controller.close();
  }

  void _clearClosingListener() {
    final listener = _closingListener;
    if (listener != null) {
      OverlaySheetController.openSheetCount.removeListener(listener);
      _closingListener = null;
    }
  }

  // ----------------------------------------------------------------- restore

  void _onSheetComplete(_Session session) {
    session.closed = true;
    final byMenu = session.closedByMenu;
    _closing = false;
    _clearClosingListener();
    if (identical(_session, session)) _session = null;
    host.onSheetClosed();
    if (_detached) return;

    // The previously focused node is only restored by Flutter once the sheet is
    // unmounted, i.e. in the frame after the sheet reports it is closed.
    _afterNextFrame(() {
      final result = _restore(session);
      appLogger.d(
        '$_logTag closed by=${byMenu ? 'menu' : 'other'} chrome=${_chrome(host.controlsVisible())} restore=$result',
      );
    });
  }

  String _restore(_Session session) {
    if (_detached || !host.isActive() || session.controller.isOpen) return 'skipped';
    if (session.wasVisible) {
      final node = session.restoreNode;
      if (node != null && node.context != null) {
        if (node.hasPrimaryFocus) return 'native';
        node.requestFocus();
        return 'repaired';
      }
      return 'native';
    }
    if (!host.controlsVisible()) {
      host.claimSurfaceFocus();
      return 'surface';
    }
    return 'native';
  }

  void _afterNextFrame(VoidCallback callback) {
    SchedulerBinding.instance.addPostFrameCallback((_) => callback());
    SchedulerBinding.instance.scheduleFrame();
  }
}

class _Decision {
  const _Decision({required this.controller, required this.reason});

  final OverlaySheetController controller;
  final String reason;
}

class _FocusTarget {
  const _FocusTarget(this.node, this.column);

  final FocusNode node;
  final String column;
}
