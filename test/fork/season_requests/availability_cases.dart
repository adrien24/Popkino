// FORK: demande-saisons-manquantes — shared case matrix for availability_test.dart and parity_test.dart
import 'package:plezy/models/seerr/seerr_session.dart';

class AvailabilityCase {
  final String name;
  final SeerrProduct product;
  final Map<String, dynamic> tv;
  final bool expected;

  /// `unknown` product cannot be reproduced through the real sheet (it always
  /// refreshes the product from /settings/public), so it is not parity-checked.
  final bool parity;

  const AvailabilityCase(this.name, this.product, this.tv, this.expected, {this.parity = true});
}

Map<String, dynamic> _season(int n, {int episodes = 10}) => {
  'seasonNumber': n,
  'episodeCount': episodes,
  'name': 'Season $n',
};

Map<String, dynamic> _tv({
  required List<Map<String, dynamic>> seasons,
  List<Map<String, dynamic>> infoSeasons = const [],
  List<Map<String, dynamic>> requests = const [],
  int status = 4,
  bool withInfo = true,
}) => {
  'id': 1,
  'name': 'Show',
  'seasons': seasons,
  if (withInfo) 'mediaInfo': {'status': status, 'status4k': 1, 'seasons': infoSeasons, 'requests': requests},
};

Map<String, dynamic> _info(int n, int status) => {'seasonNumber': n, 'status': status, 'status4k': 1};

Map<String, dynamic> _req(int status, List<int> seasons, {bool is4k = false}) => {
  'id': 1,
  'status': status,
  'is4k': is4k,
  'seasons': [
    for (final s in seasons) {'seasonNumber': s},
  ],
};

const _o = SeerrProduct.overseerr;
const _j = SeerrProduct.jellyseerr;

final availabilityCases = <AvailabilityCase>[
  AvailabilityCase(
    'all seasons available',
    _o,
    _tv(seasons: [_season(1), _season(2)], infoSeasons: [_info(1, 5), _info(2, 5)]),
    false,
  ),
  AvailabilityCase('one season missing', _o, _tv(seasons: [_season(1), _season(2)], infoSeasons: [_info(1, 5)]), true),
  AvailabilityCase(
    'one season missing (Jellyseerr)',
    _j,
    _tv(seasons: [_season(1), _season(2)], infoSeasons: [_info(1, 5)]),
    true,
  ),
  AvailabilityCase(
    'only partial, processing and pending seasons',
    _o,
    _tv(seasons: [_season(1), _season(2), _season(3)], infoSeasons: [_info(1, 4), _info(2, 3), _info(3, 2)]),
    false,
  ),
  AvailabilityCase(
    'only blocklisted season (Jellyseerr code 6)',
    _j,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 6)]),
    false,
  ),
  AvailabilityCase(
    'pending request covers the season',
    _o,
    _tv(
      seasons: [_season(1)],
      requests: [
        _req(1, [1]),
      ],
    ),
    false,
  ),
  AvailabilityCase(
    'approved request covers the season (Jellyseerr)',
    _j,
    _tv(
      seasons: [_season(1)],
      requests: [
        _req(2, [1]),
      ],
    ),
    false,
  ),
  AvailabilityCase(
    'failed request alone on a processing season',
    _o,
    _tv(
      seasons: [_season(1)],
      infoSeasons: [_info(1, 3)],
      requests: [
        _req(4, [1]),
      ],
    ),
    true,
  ),
  AvailabilityCase(
    'failed request plus active request on a processing season',
    _o,
    _tv(
      seasons: [_season(1)],
      infoSeasons: [_info(1, 3)],
      requests: [
        _req(4, [1]),
        _req(2, [1]),
      ],
    ),
    false,
  ),
  AvailabilityCase(
    'declined request does not block',
    _o,
    _tv(
      seasons: [_season(1)],
      requests: [
        _req(3, [1]),
      ],
    ),
    true,
  ),
  AvailabilityCase(
    'completed request does not block',
    _j,
    _tv(
      seasons: [_season(1)],
      requests: [
        _req(5, [1]),
      ],
    ),
    true,
  ),
  AvailabilityCase(
    'only season 0 is missing',
    _o,
    _tv(seasons: [_season(0), _season(1)], infoSeasons: [_info(1, 5)]),
    false,
  ),
  AvailabilityCase(
    'season without episodes is ignored',
    _o,
    _tv(seasons: [_season(1), _season(2, episodes: 0)], infoSeasons: [_info(1, 5)]),
    false,
  ),
  AvailabilityCase(
    '4K request alone does not block standard quality',
    _o,
    _tv(
      seasons: [_season(1)],
      requests: [
        _req(1, [1], is4k: true),
      ],
    ),
    true,
  ),
  AvailabilityCase(
    'season status 6 on Overseerr is deleted: requestable',
    _o,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 6)]),
    true,
  ),
  AvailabilityCase(
    'season status 7 on Overseerr is unknown: requestable',
    _o,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 7)]),
    true,
  ),
  AvailabilityCase(
    'season status 7 on Jellyseerr is deleted: requestable',
    _j,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 7)]),
    true,
  ),
  AvailabilityCase('no mediaInfo', _o, _tv(seasons: [_season(1)], withInfo: false), true),
  AvailabilityCase(
    'unknown product, code 6 is blocklisted',
    SeerrProduct.unknown,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 6)]),
    false,
    parity: false,
  ),
  AvailabilityCase(
    'unknown product, code 7 is blocklisted',
    SeerrProduct.unknown,
    _tv(seasons: [_season(1)], infoSeasons: [_info(1, 7)]),
    false,
    parity: false,
  ),
];
