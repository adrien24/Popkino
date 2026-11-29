// FORK: fiche-depuis-lecture — guard on the upstream hook lines of the player-details feature

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _marker = 'FORK: fiche-depuis-lecture';

/// A hook block longer than this is a whole upstream function, not a hook: a marker inside it proves nothing.
const _maxBlockLines = 40;

String _code(String line) => line.replaceFirst(RegExp(r'(^|\s)//.*$'), '');

/// Net bracket depth opened by [line] (comments ignored).
int _delta(String line) {
  var depth = 0;
  for (final c in _code(line).split('')) {
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c)) depth--;
  }
  return depth;
}

/// Last line of the bracket group that starts on [start]; [start] itself when it opens nothing.
int _groupEnd(List<String> lines, int start) {
  var depth = 0;
  for (var j = start; j < lines.length; j++) {
    depth += _delta(lines[j]);
    if (depth <= 0) return j;
  }
  return lines.length - 1;
}

/// Spans (inclusive line indexes) that hold line [i]: its own statement, then each bracket opened above it that
/// still encloses it, innermost first, at most [levels] of them.
List<(int, int)> _spans(List<String> lines, int i, {int levels = 4}) {
  final spans = <(int, int)>[(i, _groupEnd(lines, i))];
  var sum = 0;
  var best = 0;
  for (var j = i - 1; j >= 0 && spans.length <= levels; j--) {
    sum += _delta(lines[j]);
    if (sum > best) {
      best = sum;
      spans.add((j, _groupEnd(lines, j)));
    }
  }
  return spans;
}

/// True when line [i] carries the marker itself, or sits in a short enough block that carries it. Formatter line
/// breaks are therefore tolerated: the marker may sit on the opening or closing line of the call.
bool _covered(List<String> lines, int i) {
  if (lines[i].contains(_marker)) return true;
  return _spans(lines, i).any((span) {
    final (start, end) = span;
    if (end - start + 1 > _maxBlockLines) return false;
    return lines.sublist(start, end + 1).any((l) => l.contains(_marker));
  });
}

List<String> _read(String path) {
  expect(File(path).existsSync(), isTrue, reason: 'missing hook file: $path');
  return File(path).readAsLinesSync();
}

/// Every line containing [token] must be covered by the marker, and [token] must occur at least once.
void _expectTokenLinesCovered(String path, String token) {
  final lines = _read(path);
  final indexes = [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].contains(token)) i,
  ];
  expect(indexes, isNotEmpty, reason: 'missing hook in $path: $token');
  for (final i in indexes) {
    expect(_covered(lines, i), isTrue, reason: '$path:${i + 1} hook without FORK marker: ${lines[i]}');
  }
}

void main() {
  test('video_player/parts/build.dart carries the bind block, closed by a marker', () {
    const path = 'lib/screens/video_player/parts/build.dart';
    final lines = _read(path);
    final source = lines.join('\n');

    expect(source, contains('ForkPlayerDetails.bind('));
    expect(source, contains('stop: true'));
    expect(source, contains('PipService.setAutoPipReady(ready: false)'));

    final bind = lines.indexWhere((l) => l.contains('ForkPlayerDetails.bind('));
    expect(bind, greaterThanOrEqualTo(0));
    // The bind call has no marker on its own line: its block must be bounded by markers at its start and end.
    expect(lines.sublist(bind, _groupEnd(lines, bind) + 1).any((l) => l.contains(_marker)), isTrue);

    _expectTokenLinesCovered(path, 'ForkPlayerDetails.bind(');
    _expectTokenLinesCovered(path, 'stop: true');
    _expectTokenLinesCovered(path, 'PipService.setAutoPipReady(ready: false)');
  });

  test('video_player_navigation.dart carries the retirement wait, each fork line marked', () {
    const path = 'lib/utils/video_player_navigation.dart';
    expect(_read(path).join('\n'), contains('forkCoveredPlayerRetirement('));
    _expectTokenLinesCovered(path, 'forkCoveredPlayerRetirement(');
  });

  test('profile_session_screen.dart carries the route history, observer and import marked', () {
    const path = 'lib/navigation/profile_session_screen.dart';
    expect(_read(path).join('\n'), contains('ForkRouteHistory()'));
    _expectTokenLinesCovered(path, 'ForkRouteHistory()');
    _expectTokenLinesCovered(path, '_forkRouteHistory,');
  });

  test('media_detail_screen.dart and catalog_item_detail_screen.dart tag their detail routes', () {
    const paths = ['lib/screens/media_detail_screen.dart', 'lib/screens/catalog_item_detail_screen.dart'];
    var occurrences = 0;
    for (final path in paths) {
      final lines = _read(path);
      occurrences += lines.where((l) => l.contains('forkTagDetailRoute(')).length;
      _expectTokenLinesCovered(path, 'forkTagDetailRoute(');
    }
    expect(occurrences, 2, reason: 'forkTagDetailRoute( must be called once per detail screen');
  });

  test('track_chapter_controls.dart carries the detail button and the shifted settings index', () {
    const path = 'lib/widgets/video_controls/widgets/track_chapter_controls.dart';
    expect(_read(path).join('\n'), contains('forkPlayerDetailsEntryFor('));
    _expectTokenLinesCovered(path, 'forkPlayerDetailsEntryFor(');
    _expectTokenLinesCovered(path, 'forkSettingsIndex');
  });

  test('desktop_video_controls.dart sizes the track focus nodes to 9, the count line marked', () {
    const path = 'lib/widgets/video_controls/desktop_video_controls.dart';
    final lines = _read(path);
    // The formatter splits `List.generate(` and its count onto two lines: look for the pair.
    final starts = [
      for (var i = 0; i + 1 < lines.length; i++)
        if (lines[i].contains('List.generate(') && lines[i + 1].trim().startsWith('9,')) i,
    ];
    expect(starts, isNotEmpty, reason: 'List.generate(9 missing in $path');
    for (final i in starts) {
      expect(_covered(lines, i + 1), isTrue, reason: '$path:${i + 2} count without FORK marker: ${lines[i + 1]}');
    }
  });

  test('every fork/player_details/ import in the hooked files is marked', () {
    const paths = [
      'lib/navigation/profile_session_screen.dart',
      'lib/utils/video_player_navigation.dart',
      'lib/screens/catalog_item_detail_screen.dart',
      'lib/screens/media_detail_screen.dart',
      'lib/screens/video_player_screen.dart',
      'lib/screens/video_player/parts/build.dart',
      'lib/widgets/video_controls/widgets/track_chapter_controls.dart',
      'lib/widgets/video_controls/desktop_video_controls.dart',
    ];
    for (final path in paths) {
      final lines = _read(path);
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('fork/player_details/')) continue;
        expect(lines[i], contains(_marker), reason: '$path:${i + 1} import without FORK marker');
      }
    }
  });
}
