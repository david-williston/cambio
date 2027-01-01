import 'dart:io';
import 'dart:typed_data';

import 'package:cambio/data/currencies.dart';
import 'package:flutter_test/flutter_test.dart';

/// The characters [path] has glyphs for, from the Unicode table every font
/// carries for the first 65,536 (cmap format 4).
Set<int> charactersIn(String path) {
  final font = ByteData.sublistView(File(path).readAsBytesSync());
  int u16(int at) => font.getUint16(at);
  int u32(int at) => font.getUint32(at);
  var cmap = 0;
  for (var i = 0; i < u16(4); i++) {
    final record = 12 + i * 16;
    if (u32(record) == 0x636D6170) cmap = u32(record + 8); // "cmap"
  }
  final found = <int>{};
  for (var i = 0; i < u16(cmap + 2); i++) {
    final table = cmap + u32(cmap + 4 + i * 8 + 4);
    if (u16(table) != 4) continue;
    final size = u16(table + 6); // two bytes a segment
    for (var s = 0; s < size; s += 2) {
      final end = u16(table + 14 + s);
      final start = u16(table + 16 + size + s);
      final delta = u16(table + 16 + 2 * size + s);
      final rangeAt = table + 16 + 3 * size + s;
      final range = u16(rangeAt);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        final glyph = range == 0
            ? (c + delta) & 0xFFFF
            : u16(rangeAt + range + 2 * (c - start));
        if (glyph != 0) found.add(c);
      }
    }
  }
  return found;
}

void main() {
  test('Nunito can draw every currency sign', () {
    final has = charactersIn('assets/fonts/Nunito.ttf');
    for (final c in currencies.values) {
      for (final other in currencies.values) {
        for (final char in c.signBeside(other).runes) {
          expect(
            has,
            contains(char),
            reason: '${c.code}: ${String.fromCharCode(char)}',
          );
        }
      }
    }
  });
}
