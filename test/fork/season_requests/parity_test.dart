// FORK: demande-saisons-manquantes — parity between forkHasRequestableSeason and the real SeerrRequestSheet
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/widgets/focusable_list_tile.dart';
import 'package:plezy/fork/season_requests/season_request_availability.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/seerr/seerr_details.dart';
import 'package:plezy/models/seerr/seerr_session.dart';
import 'package:plezy/services/catalog/seerr_catalog_source.dart';
import 'package:plezy/services/seerr/seerr_client.dart';
import 'package:plezy/services/seerr/seerr_constants.dart';
import 'package:plezy/widgets/overlay_sheet.dart';
import 'package:plezy/widgets/seerr_request_sheet.dart';

import '../../test_helpers/theme.dart';
import 'availability_cases.dart';

http.Response _json(Object body, {int status = 200}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

SeerrCatalogSource _source(MockClient mock) {
  final client = SeerrClient(
    SeerrSession(
      baseUrl: 'https://seerr.example.com',
      method: SeerrAuthMethod.local,
      identifier: 'a@b.c',
      secret: 'pw',
      cookie: 'cookie',
      userId: 1,
      permissions: SeerrPermission.request,
      displayName: 'Alice',
      instanceLabel: 'Seerr',
      createdAt: 0,
    ),
    onSessionInvalidated: () {},
    httpClient: mock,
  );
  final source = SeerrCatalogSource(client);
  addTearDown(() {
    source.dispose();
    client.dispose();
  });
  return source;
}

Map<String, dynamic> _publicSettings({int? mediaServerType}) => {
  'initialized': true,
  'localLogin': true,
  'mediaServerLogin': true,
  'mediaServerType': ?mediaServerType,
  'movie4kEnabled': false,
  'series4kEnabled': false,
  'partialRequestsEnabled': true,
};

/// Copied from test/widgets/seerr_request_sheet_test.dart: the sheet is opened
/// on a pushed route hosting its own OverlaySheetHost, like in production.
Future<void> _pumpSheet(
  WidgetTester tester, {
  required SeerrCatalogSource source,
  required MediaKind kind,
  required int tmdbId,
  required String title,
}) async {
  final app = MaterialApp(
    theme: ThemeData(extensions: const [testMonoTokens]),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OverlaySheetHost(
                  canPop: true,
                  child: Scaffold(
                    body: Builder(
                      builder: (context) => Center(
                        child: TextButton(
                          onPressed: () =>
                              showSeerrRequestSheet(context, source: source, kind: kind, tmdbId: tmdbId, title: title),
                          child: const Text('request'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpWidget(app);
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('request'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  for (final c in availabilityCases.where((c) => c.parity)) {
    testWidgets('sheet and fork rule agree: ${c.name} [${c.product.name}]', (tester) async {
      final mock = MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/settings/public':
            return _json(
              _publicSettings(
                mediaServerType: c.product == SeerrProduct.jellyseerr ? SeerrMediaServerType.jellyfin : null,
              ),
            );
          case '/api/v1/tv/1':
            return _json(c.tv);
        }
        fail('unexpected request ${request.url.path}');
      });
      final source = _source(mock);

      await _pumpSheet(tester, source: source, kind: MediaKind.show, tmdbId: 1, title: 'Show');

      final tiles = tester
          .widgetList<FocusableCheckboxListTile>(find.byType(FocusableCheckboxListTile))
          .where((t) => (t.focusNode?.debugLabel ?? '').startsWith('seerr_season_') && t.onChanged != null);
      final sheetSaysRequestable = tiles.isNotEmpty;

      expect(source.client.session.product, c.product);
      expect(sheetSaysRequestable, c.expected, reason: 'matrix expectation vs real sheet');
      expect(forkHasRequestableSeason(SeerrDetails.fromJson(c.tv), c.product), sheetSaysRequestable);
    });
  }
}
