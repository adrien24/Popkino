import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/menu_tracks/key_interceptor.dart';

void main() {
  tearDown(ForkKeyInterceptor.debugReset);

  Future<List<KeyEvent>> pump(WidgetTester tester) async {
    final received = <KeyEvent>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      Focus(
        focusNode: node,
        autofocus: true,
        onKeyEvent: (_, event) {
          received.add(event);
          return KeyEventResult.handled;
        },
        child: const SizedBox(),
      ),
    );
    await tester.pump();
    return received;
  }

  testWidgets('without registration keys reach the focus tree', (tester) async {
    final received = await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(received.length, 2);
  });

  testWidgets('claimed key never reaches focus, others do; removal restores', (tester) async {
    final received = await pump(tester);
    final claimed = <KeyEvent>[];
    final remove = ForkKeyInterceptor.register((event, {required simulated}) {
      if (event.logicalKey != LogicalKeyboardKey.contextMenu) return false;
      claimed.add(event);
      return true;
    });

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(received, isEmpty);
    expect(claimed.length, 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(received.length, 2);

    remove();
    received.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(received.length, 2);
  });

  testWidgets('throwing claim counts as false', (tester) async {
    final received = await pump(tester);
    ForkKeyInterceptor.register((event, {required simulated}) => throw StateError('boom'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(received.length, 2);
  });

  test('handleSimulated reports simulated source', () {
    bool? sim;
    ForkKeyInterceptor.register((event, {required simulated}) {
      sim = simulated;
      return true;
    });
    const event = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.contextMenu,
      logicalKey: LogicalKeyboardKey.contextMenu,
      timeStamp: Duration.zero,
    );
    expect(ForkKeyInterceptor.handleSimulated(event), isTrue);
    expect(sim, isTrue);
  });
}
