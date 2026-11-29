// FORK: cloche-demander-explorer — guard on the upstream hook line of the Explore detail screen

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _marker = 'FORK: cloche-demander-explorer';
const _detailScreen = 'lib/screens/catalog_item_detail_screen.dart';

void main() {
  final lines = File(_detailScreen).readAsLinesSync();

  test('the Explore Request action is the only catalog_request row, with the bell icon marked', () {
    final rows = [
      for (var i = 0; i < lines.length; i++)
        if (lines[i].contains("debugLabel: 'catalog_request'")) i,
    ];
    expect(rows, hasLength(1));

    final row = rows.single;
    final window = lines.sublist(row + 1, (row + 4).clamp(0, lines.length));
    final iconLines = window.where((l) => l.contains('icon: Symbols.notifications_rounded') && l.contains(_marker));
    expect(iconLines, hasLength(1), reason: 'bell icon with FORK marker expected within 3 lines after debugLabel');
  });

  test('the Explore detail screen no longer uses the download arrow', () {
    expect(lines.any((l) => l.contains('Symbols.download_rounded')), isFalse);
  });

  test('parity: the series request action uses the same bell as the Explore detail screen', () {
    final content = File('lib/fork/season_requests/season_request_action.dart').readAsStringSync();
    expect(content, contains('AppIcon(Symbols.notifications_rounded, fill: 1)'));
  });
}
