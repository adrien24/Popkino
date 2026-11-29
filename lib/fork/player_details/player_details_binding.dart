// FORK: fiche-depuis-lecture — what the video player publishes to its controls

import 'package:flutter/foundation.dart';

import '../../media/media_item.dart';
import '../../mpv/mpv.dart';

/// Data and exit action the video player exposes to the detail-page button.
@immutable
class ForkPlayerDetails {
  /// The item being played (follows episode chaining).
  final MediaItem metadata;
  final bool isLive;
  final bool isOffline;

  /// Starts the same exit as Back, with a full stop. Returns the exit
  /// operation, or null when the exit is refused (Back would not leave).
  final Future<void>? Function() beginExit;

  const ForkPlayerDetails({
    required this.metadata,
    required this.isLive,
    required this.isOffline,
    required this.beginExit,
  });

  static final Expando<ForkPlayerDetails> _byPlayer = Expando<ForkPlayerDetails>('ForkPlayerDetails');

  /// Publishes [details] for [player]; replaces any earlier binding.
  static void bind(Player player, ForkPlayerDetails details) => _byPlayer[player] = details;

  /// The binding of [player], or null when no player screen published one.
  static ForkPlayerDetails? of(Player player) => _byPlayer[player];
}
