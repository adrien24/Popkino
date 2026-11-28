// FORK: demande-saisons-manquantes — requestable-season rule, copied from SeerrRequestSheet (non-4K); kept in sync by parity_test.dart
import 'package:collection/collection.dart';

import '../../models/seerr/seerr_details.dart';
import '../../models/seerr/seerr_media.dart';
import '../../models/seerr/seerr_request.dart';
import '../../models/seerr/seerr_session.dart';

/// Whether [tv] has at least one season the Seerr request sheet would let the
/// user tick (standard quality only, 4K is out of scope).
///
/// Copied from `_SeerrRequestSheetState` in `lib/widgets/seerr_request_sheet.dart`
/// with `_is4k == false`: `_load` (season filter), `_seasonBlockedLabel`,
/// `_blockedLabel`, `_activeRequests`, `_failedRequests` and `_coversSeason`.
bool forkHasRequestableSeason(SeerrDetails tv, SeerrProduct product) {
  final seasons = [
    for (final season in tv.seasons ?? const <SeerrSeason>[])
      if (season.seasonNumber > 0 && (season.episodeCount ?? 0) > 0) season,
  ];
  final info = tv.mediaInfo;
  // Without media info nothing is blocked (same as the sheet).
  if (info == null) return seasons.isNotEmpty;

  final requests = info.requests ?? const <SeerrRequest>[];
  final active = requests.where(
    (r) => !(r.is4k ?? false) && (r.status == SeerrRequestStatus.pending || r.status == SeerrRequestStatus.approved),
  );
  final failed = requests.where((r) => !(r.is4k ?? false) && r.status == SeerrRequestStatus.failed);

  bool covers(SeerrRequest request, int number) => request.seasons?.any((s) => s.seasonNumber == number) ?? false;

  for (final season in seasons) {
    final number = season.seasonNumber;
    final seasonInfo = info.seasons?.firstWhereOrNull((s) => s.seasonNumber == number);
    final status = SeerrMediaStatus.resolve(seasonInfo?.statusCode, product);
    final coveredByRequest = active.any((r) => covers(r, number));
    final coveredByFailed = failed.any((r) => covers(r, number));
    final blocked = switch (status) {
      SeerrMediaStatus.available || SeerrMediaStatus.partiallyAvailable => true,
      // Stale pipeline status left by a failed arr push: re-requestable.
      SeerrMediaStatus.processing || SeerrMediaStatus.pending when coveredByFailed && !coveredByRequest => false,
      SeerrMediaStatus.processing || SeerrMediaStatus.pending => true,
      SeerrMediaStatus.blocklisted => true,
      SeerrMediaStatus.unknown || SeerrMediaStatus.deleted when coveredByRequest => true,
      SeerrMediaStatus.unknown || SeerrMediaStatus.deleted => false,
    };
    if (!blocked) return true;
  }
  return false;
}
