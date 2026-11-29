// keyMessageHandler is the only hook that runs before the focus tree (see D20); the
// deprecation notice does not apply to this use.
// ignore_for_file: deprecated_member_use

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../utils/app_logger.dart';

/// Returns true when the feature takes [event] (the focus tree never sees it).
typedef ForkKeyClaim = bool Function(KeyEvent event, {required bool simulated});

/// Single fork entry point to take a key before the focus tree (D20).
///
/// Native keys: wraps `keyEventManager.keyMessageHandler` once. Simulated keys
/// (companion remote, gamepad): called from the key event simulator.
abstract final class ForkKeyInterceptor {
  static final List<ForkKeyClaim> _claims = [];
  static KeyMessageHandler? _original;
  static KeyMessageHandler? _wrapper;

  static VoidCallback register(ForkKeyClaim claim) {
    _install();
    _claims.add(claim);
    return () => _claims.remove(claim);
  }

  static void _install() {
    final manager = ServicesBinding.instance.keyEventManager;
    if (_wrapper != null && identical(manager.keyMessageHandler, _wrapper)) return;
    _original = manager.keyMessageHandler;
    bool wrapper(KeyMessage message) {
      if (_claims.isNotEmpty && message.events.isNotEmpty) {
        if (message.events.any((e) => _claimAll(e, simulated: false))) return true;
      }
      return _original?.call(message) ?? false;
    }

    _wrapper = wrapper;
    manager.keyMessageHandler = wrapper;
  }

  /// Called by the key event simulator before dispatching [event].
  static bool handleSimulated(KeyEvent event) => _claimAll(event, simulated: true);

  static bool _claimAll(KeyEvent event, {required bool simulated}) {
    var taken = false;
    for (final claim in List<ForkKeyClaim>.of(_claims)) {
      try {
        if (claim(event, simulated: simulated)) taken = true;
      } catch (e, st) {
        appLogger.w('ForkKeyInterceptor claim failed', error: e, stackTrace: st);
      }
    }
    return taken;
  }

  @visibleForTesting
  static void debugReset() {
    final manager = ServicesBinding.instance.keyEventManager;
    if (_wrapper != null && identical(manager.keyMessageHandler, _wrapper)) {
      manager.keyMessageHandler = _original;
    }
    _original = null;
    _wrapper = null;
    _claims.clear();
  }
}
