// FORK: demande-saisons-manquantes
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/fork/season_requests/season_request_availability.dart';
import 'package:plezy/models/seerr/seerr_details.dart';

import 'availability_cases.dart';

void main() {
  for (final c in availabilityCases) {
    test('${c.name} [${c.product.name}] -> ${c.expected}', () {
      final tv = SeerrDetails.fromJson(c.tv);
      expect(forkHasRequestableSeason(tv, c.product), c.expected);
    });
  }

  test('matrix covers Overseerr and Jellyseerr with at least 10 parity cases', () {
    final parity = availabilityCases.where((c) => c.parity);
    expect(parity.length, greaterThanOrEqualTo(10));
    expect(parity.map((c) => c.product).toSet().length, 2);
  });
}
