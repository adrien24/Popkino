// FORK: touche-menu-sous-titres — guard on the upstream hook lines of the Menu-key feature

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _marker = 'FORK: touche-menu-sous-titres';

/// A hook block longer than this is a whole upstream function, not a hook.
const _maxBlockLines = 40;

List<String> _read(String path) {
  expect(File(path).existsSync(), isTrue, reason: 'missing hook file: $path');
  return File(path).readAsLinesSync();
}

void main() {
  test(
    'video_controls.dart attaches the Menu-key host in a short marked block, right after the global key handler',
    () {
      const path = 'lib/widgets/video_controls/video_controls.dart';
      final lines = _read(path);

      final attach = lines.indexWhere((l) => l.contains('ForkMenuTrackSheet.attach('));
      expect(attach, greaterThanOrEqualTo(0), reason: 'missing ForkMenuTrackSheet.attach in $path');
      expect(lines.where((l) => l.contains('ForkMenuTrackSheet.attach(')).length, 1);

      final remove = lines.indexWhere((l) => l.contains('HardwareKeyboard.instance.removeHandler(globalKeyHandler)'));
      expect(remove, greaterThanOrEqualTo(0));
      expect(attach, greaterThan(remove), reason: 'the hook must follow the global key handler disposer');

      var start = attach;
      while (start > 0 && !lines[start].contains(_marker)) {
        start--;
      }
      var end = attach;
      while (end < lines.length - 1 && !lines[end].contains(_marker)) {
        end++;
      }
      expect(lines[start], contains(_marker), reason: 'block start must carry the marker');
      expect(lines[end], contains(_marker), reason: 'block end must carry the marker');
      expect(end - start + 1, lessThanOrEqualTo(_maxBlockLines), reason: 'hook block too long');
      expect(start, greaterThan(remove - 1));
    },
  );

  test('key_event_simulator.dart calls the interceptor after observeSimulatedKeyEvent in _dispatchKeyEvent', () {
    const path = 'lib/utils/key_event_simulator.dart';
    final lines = _read(path);

    final hooks = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].contains('ForkKeyInterceptor.handleSimulated(')) i,
    ];
    expect(hooks, hasLength(1));
    expect(lines[hooks.single], contains(_marker));

    final declaration = lines.indexWhere((l) => l.contains('void _dispatchKeyEvent('));
    expect(declaration, greaterThanOrEqualTo(0));
    final observe = lines.indexWhere((l) => l.contains('observeSimulatedKeyEvent(event);'), declaration);
    expect(observe, greaterThan(declaration));
    expect(hooks.single, greaterThan(observe), reason: 'the hook must come after observeSimulatedKeyEvent');
    expect(hooks.single - declaration, lessThan(_maxBlockLines));
  });

  test('every fork/menu_tracks/ import in the hooked files is marked', () {
    const paths = ['lib/widgets/video_controls/video_controls.dart', 'lib/utils/key_event_simulator.dart'];
    for (final path in paths) {
      final lines = _read(path);
      final imports = [
        for (var i = 0; i < lines.length; i++)
          if (lines[i].contains('fork/menu_tracks/')) i,
      ];
      expect(imports, isNotEmpty, reason: 'missing fork/menu_tracks import in $path');
      for (final i in imports) {
        expect(lines[i], contains(_marker), reason: '$path:${i + 1} import without FORK marker');
      }
    }
  });
}
