// FORK: recherche-seerr — strict encoding of the Seerr query string
//
// Overseerr validates query values with an OpenAPI reserved-character rule that rejects raw `! ' ( ) *`, which
// `Uri.encodeComponent` leaves unescaped. See `docs/technique/recherche-seerr/plan.md` (T8).

/// Percent-encodes the characters that `Uri.encodeComponent` leaves raw and
/// that Overseerr refuses: `!` `'` `(` `)` `*`.
///
/// [encoded] must already be a query string produced by `encodeQueryParameters`.
/// Only those five characters are rewritten: existing `%XX` escapes, `&` and
/// `=` (already encoded inside values) are left as they are.
String forkStrictSeerrQuery(String encoded) {
  final buffer = StringBuffer();
  for (final unit in encoded.codeUnits) {
    switch (unit) {
      case 0x21: // !
        buffer.write('%21');
      case 0x27: // '
        buffer.write('%27');
      case 0x28: // (
        buffer.write('%28');
      case 0x29: // )
        buffer.write('%29');
      case 0x2A: // *
        buffer.write('%2A');
      default:
        buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}
