import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/menu_tracks/menu_key_rule.dart';

ForkMenuKeyAction _rule({
  bool isTv = true,
  bool route = true,
  bool sheetOpen = false,
  bool inSheet = false,
  bool text = false,
  bool closing = false,
  bool strip = false,
  bool prompt = false,
}) => forkMenuKeyAction(
  isTv: isTv,
  playerRouteCurrent: route,
  sheetOpen: sheetOpen,
  focusInTrackSheet: inSheet,
  textInputFocused: text,
  sheetClosing: closing,
  contentStripVisible: strip,
  promptOpen: prompt,
);

void main() {
  test('not TV or route not current always passes', () {
    for (final sheet in [false, true]) {
      for (final strip in [false, true]) {
        expect(_rule(isTv: false, sheetOpen: sheet, strip: strip), ForkMenuKeyAction.pass);
        expect(_rule(route: false, sheetOpen: sheet, strip: strip), ForkMenuKeyAction.pass);
      }
    }
  });

  test('sheet open: text input passes', () {
    expect(_rule(sheetOpen: true, text: true, inSheet: true), ForkMenuKeyAction.pass);
    expect(_rule(sheetOpen: true, text: true), ForkMenuKeyAction.pass);
  });

  test('sheet open: close only when focus in track sheet and not closing', () {
    expect(_rule(sheetOpen: true, inSheet: true), ForkMenuKeyAction.close);
    expect(_rule(sheetOpen: true, inSheet: true, closing: true), ForkMenuKeyAction.swallow);
    expect(_rule(sheetOpen: true), ForkMenuKeyAction.swallow);
    expect(_rule(sheetOpen: true, strip: true, prompt: true), ForkMenuKeyAction.swallow);
  });

  test('sheet closed: strip or prompt swallow, otherwise open', () {
    expect(_rule(strip: true), ForkMenuKeyAction.swallow);
    expect(_rule(prompt: true), ForkMenuKeyAction.swallow);
    expect(_rule(strip: true, prompt: true), ForkMenuKeyAction.swallow);
    expect(_rule(), ForkMenuKeyAction.open);
    expect(_rule(inSheet: true, closing: true), ForkMenuKeyAction.open);
  });
}
