/// What the fork does with the Menu key while the video player is shown.
enum ForkMenuKeyAction {
  /// Let the key through untouched (upstream behaviour).
  pass,

  /// Open the audio & subtitles sheet.
  open,

  /// Close the audio & subtitles sheet.
  close,

  /// Take the key and do nothing.
  swallow,
}

/// Pure decision table for the Menu key in the player.
ForkMenuKeyAction forkMenuKeyAction({
  required bool isTv,
  required bool playerRouteCurrent,
  required bool sheetOpen,
  required bool focusInTrackSheet,
  required bool textInputFocused,
  required bool sheetClosing,
  required bool contentStripVisible,
  required bool promptOpen,
}) {
  if (!isTv || !playerRouteCurrent) return ForkMenuKeyAction.pass;
  if (sheetOpen) {
    if (textInputFocused) return ForkMenuKeyAction.pass;
    if (focusInTrackSheet && !sheetClosing) return ForkMenuKeyAction.close;
    return ForkMenuKeyAction.swallow;
  }
  if (contentStripVisible || promptOpen) return ForkMenuKeyAction.swallow;
  return ForkMenuKeyAction.open;
}
