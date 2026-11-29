// FORK: recherche-seerr — guard on the upstream hook lines in the search screen

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final lines = File('lib/screens/search_screen.dart').readAsLinesSync();
  final source = lines.join('\n');
  const marker = 'FORK: recherche-seerr';

  test('every hook is present', () {
    for (final needle in [
      'seerr_search_session.dart',
      'seerr_search_badges.dart',
      'final _forkSeerr = ForkSeerrSearch();',
      '_forkSeerr.start(context, query);',
      'var result = await multiServerProvider',
      '_forkSeerr.merge(',
      'ForkSearchBadgeScope(',
      'state: _forkSeerr.badgesFor(lastSearchedQuery)',
      'bool _forkAppendLateSeerr(String query, ForkSeerrLate late)',
    ]) {
      expect(source, contains(needle), reason: 'missing hook: $needle');
    }
    expect(RegExp(r'_forkSeerr\.cancel\(\);').allMatches(source).length, 3);
  });

  test('every hook line is marked', () {
    for (final needle in ['_forkSeerr', 'ForkSearchBadgeScope', 'seerr_search_', 'var result = await']) {
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains(needle)) continue;
        // dart format may move a trailing comment to the end of a multi-line statement, or it sits on the line above.
        final window = lines.sublist(i > 0 ? i - 1 : 0, (i + 8).clamp(0, lines.length)).join('\n');
        expect(window, contains(marker), reason: 'line without FORK marker: ${lines[i]}');
      }
    }
  });

  test('the late-append method is framed by markers', () {
    final start = lines.indexWhere((l) => l.contains('bool _forkAppendLateSeerr'));
    expect(lines[start - 1].trim(), '// $marker');
    final end = lines.indexWhere((l) => l.trim() == '// $marker', start);
    expect(end, greaterThan(start));
  });

  test('start sits after hasConnectedServers and before the first await', () {
    final connected = lines.indexWhere((l) => l.contains('hasConnectedServers'));
    final start = lines.indexWhere((l) => l.contains('_forkSeerr.start('));
    final firstAwait = lines.indexWhere((l) => l.contains('await '), connected);
    expect(start, greaterThan(connected));
    expect(start, lessThan(firstAwait));
  });

  test('merge sits after both throws and before the pending outcome', () {
    final merge = lines.indexWhere((l) => l.contains('_forkSeerr.merge('));
    final throws = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].contains('throw ') && i < merge) i,
    ];
    expect(throws.length, greaterThanOrEqualTo(3)); // unavailable (x2) + cancelled
    final pending = lines.indexWhere((l) => l.contains('_pendingSearchOutcome = (query'));
    expect(merge, greaterThan(throws.last));
    expect(merge, lessThan(pending));
  });
}
