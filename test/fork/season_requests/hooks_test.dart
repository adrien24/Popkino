// FORK: demande-saisons-manquantes — guard on the upstream hook lines (detail screen, action buttons, main.dart)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/season_requests/season_request_action.dart';

const _marker = 'FORK: demande-saisons-manquantes';

List<String> _lines(String path) => File(path).readAsLinesSync();

/// `dart format` moves a trailing comment written after an opening `(` to the next line, so a line that ends with
/// `(` carries its marker there. Every other hook line must carry it itself.
void _expectMarked(List<String> lines, int index) {
  final line = lines[index];
  if (line.contains(_marker)) return;
  expect(
    line.trimRight().endsWith('(') && index + 1 < lines.length && lines[index + 1].contains(_marker),
    isTrue,
    reason: 'line without FORK marker: $line',
  );
}

void main() {
  test('media_detail_screen.dart carries the import, marked', () {
    final lines = _lines('lib/screens/media_detail_screen.dart');
    final matching = lines.where((l) => l.contains('season_request_action.dart')).toList();
    expect(matching, hasLength(1));
    expect(matching.single, contains(_marker));
  });

  test('action_buttons.dart carries the action and the row hook, each fork line marked', () {
    final lines = _lines('lib/screens/media_detail/action_buttons.dart');
    final source = lines.join('\n');
    expect(source, contains('forkSeasonRequestAction('));
    expect(source, contains('forkWithSeasonRequest('));

    for (final start in [
      lines.indexWhere((l) => l.contains('forkSeasonRequestAction(')),
      lines.indexWhere((l) => l.contains('forkWithSeasonRequest(')),
    ]) {
      expect(start, greaterThanOrEqualTo(0));
      // Both calls are closed by a `);` line that carries the marker; every line in between is a hook line,
      // except the upstream expression that the hook wraps (kept as it was, only re-indented).
      final end = lines.indexWhere((l) => l.trim().startsWith(');'), start);
      expect(end, greaterThan(start));
      _expectMarked(lines, start);
      for (var i = start + 1; i <= end; i++) {
        final upstream = lines[i].contains('isTv || !maxWidth.isFinite') || lines[i].trim().startsWith('? allActions');
        if (upstream) continue;
        _expectMarked(lines, i);
      }
    }
  });

  test('action_buttons.dart still labels ⋮ as forkDetailMoreActionLabel', () {
    final source = _lines('lib/screens/media_detail/action_buttons.dart').join('\n');
    // Guard: if upstream renames the label, the bell would silently fall back to the end of the row.
    expect("debugLabel: '$forkDetailMoreActionLabel'".allMatches(source), hasLength(1));
  });

  test('main.dart carries the import and the controller provider, outside any distribution condition (D7)', () {
    final lines = _lines('lib/main.dart');
    final source = lines.join('\n');
    expect(source, contains('ForkSeasonRequestController.instance'));

    final imports = lines.where((l) => l.contains('season_request_controller.dart')).toList();
    expect(imports, hasLength(1));
    expect(imports.single, contains(_marker));

    final providerLine = lines.indexWhere((l) => l.contains('ChangeNotifierProvider<ForkSeasonRequestController>'));
    expect(providerLine, greaterThan(0));
    expect(lines[providerLine].replaceAll(' ', ''), isNot(startsWith('if(')));

    // The previous non-empty line closes the sideload-only update provider: the new provider sits after the
    // `if (kForkSideloadUpdates)` block, never inside it.
    var previous = providerLine - 1;
    while (lines[previous].trim().isEmpty) {
      previous--;
    }
    final previousTrimmed = lines[previous].replaceAll(' ', '');
    expect(previousTrimmed, isNot(startsWith('if(')));
    expect(lines[previous], contains('FORK: bouton-mise-a-jour'));

    // The provider's own lines are marked (the formatter splits the call over three lines).
    for (var i = providerLine; i < providerLine + 3; i++) {
      _expectMarked(lines, i);
    }
  });
}
