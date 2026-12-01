import 'package:cambio/data/currencies.dart';
import 'package:cambio/logic/rows.dart';
import 'package:flutter_test/flutter_test.dart';

List<PriceRow> cadHome() =>
    buildRows(home: cad, foreign: jpy, rate: rateFor('CAD', 'JPY'));

void main() {
  test('rows are ordered by home value', () {
    final v = cadHome().map((r) => r.homeValue).toList();
    expect(v, orderedEquals([...v]..sort()));
    expect(v.first, greaterThanOrEqualTo(0.9));
    expect(v.last, lessThanOrEqualTo(200));
  });

  test('banknotes are marked on both sides', () {
    final rows = cadHome();
    PriceRow row(ExactSide s, int e) =>
        rows.firstWhere((r) => r.exactSide == s && r.exact == e);
    for (final n in [5, 10, 20, 50, 100]) {
      expect(row(ExactSide.home, n).isBill, isTrue, reason: 'CAD $n');
    }
    for (final n in [1000, 2000, 5000, 10000]) {
      expect(row(ExactSide.foreign, n).isBill, isTrue, reason: 'JPY $n');
    }
    expect(row(ExactSide.foreign, 1500).isBill, isFalse);
  });

  test('rounding: CAD to whole dollars, JPY to 10 yen', () {
    final rows = cadHome();
    final jpy1500 = rows.firstWhere(
      (r) => r.exactSide == ExactSide.foreign && r.exact == 1500,
    );
    expect(jpy1500.approx, 14); // 13.6
    final cad5 = rows.firstWhere(
      (r) => r.exactSide == ExactSide.home && r.exact == 5,
    );
    expect(cad5.approx, 550);
    final withOdd = buildRows(home: cad, foreign: jpy, rate: 113);
    for (final r in withOdd.where((r) => r.exactSide == ExactSide.home)) {
      expect(r.approx % 10, 0);
    }
  });

  test('isExact is true only when the conversion needs no rounding', () {
    final rows = buildRows(home: cad, foreign: jpy, rate: 110);
    PriceRow row(ExactSide s, int e) =>
        rows.firstWhere((r) => r.exactSide == s && r.exact == e);
    expect(row(ExactSide.home, 5).isExact, isTrue); // 550 yen
    expect(row(ExactSide.foreign, 1000).isExact, isFalse); // 9.09 dollars
    final r1 = buildRows(home: cad, foreign: jpy, rate: 100);
    expect(
      r1
          .firstWhere(
            (r) => r.exactSide == ExactSide.foreign && r.exact == 1000,
          )
          .isExact,
      isTrue, // 10 dollars
    );
  });

  test('near-duplicates collapse, keeping the banknote', () {
    // JPY 1000 = $9.09 (not a CAD note), CAD 10 = $10: within 10%.
    final rows = buildRows(
      home: cad,
      foreign: jpy,
      rate: 110,
      dedupeTolerance: 0.15,
    );
    expect(
      rows.any((r) => r.exactSide == ExactSide.home && r.exact == 10),
      isTrue,
    );
    // Both are banknotes, so both stay.
    expect(
      rows.any((r) => r.exactSide == ExactSide.foreign && r.exact == 1000),
      isTrue,
    );
    // JPY 700 ($6.36) vs CAD 5 note ($5): 27% apart, kept at 15%.
    // JPY 500 ($4.55) vs CAD 5 ($5): 10% apart, non-note dropped.
    expect(
      rows.any((r) => r.exactSide == ExactSide.foreign && r.exact == 500),
      isFalse,
    );
    // No two adjacent rows are within tolerance unless both are notes.
    for (var i = 1; i < rows.length; i++) {
      final close =
          (rows[i].homeValue - rows[i - 1].homeValue) / rows[i - 1].homeValue <
          0.15;
      if (close) expect(rows[i].isBill && rows[i - 1].isBill, isTrue);
    }
  });

  test('merge keeps the foreign-exact row, and a note beats a non-note', () {
    final rows = buildRows(home: cad, foreign: jpy, rate: 110);
    bool has(ExactSide s, int e) =>
        rows.any((r) => r.exactSide == s && r.exact == e);
    expect(has(ExactSide.foreign, 100), isTrue); // not CAD 1
    expect(has(ExactSide.home, 1), isFalse);
    expect(has(ExactSide.foreign, 200), isTrue); // not CAD 2
    expect(has(ExactSide.home, 2), isFalse);
    expect(has(ExactSide.home, 5), isTrue); // note beats JPY 500
    expect(has(ExactSide.foreign, 500), isFalse);
  });

  test('default list has no near-identical neighbours', () {
    final rows = cadHome();
    for (var i = 1; i < rows.length; i++) {
      final gap =
          (rows[i].homeValue - rows[i - 1].homeValue) / rows[i - 1].homeValue;
      expect(gap >= 0.15 || (rows[i].isBill && rows[i - 1].isBill), isTrue);
    }
  });

  test('swap: JPY home, CAD foreign', () {
    final rows = buildRows(
      home: jpy,
      foreign: cad,
      rate: rateFor('JPY', 'CAD'),
    );
    expect(rows.first.homeValue, greaterThanOrEqualTo(90));
    final sorted = rows.map((r) => r.homeValue).toList();
    expect(sorted, orderedEquals([...sorted]..sort()));
    final yen5000 = rows.firstWhere(
      (r) => r.exactSide == ExactSide.home && r.exact == 5000,
    );
    expect(yen5000.isBill, isTrue);
    expect(yen5000.approx, 45); // CAD, whole dollars
    final cad50 = rows.firstWhere(
      (r) => r.exactSide == ExactSide.foreign && r.exact == 50,
    );
    expect(cad50.isBill, isTrue);
    expect(cad50.approx, 5500); // JPY, nearest 10
    expect(rows.every((r) => r.homeAmount > 0 && r.foreignAmount > 0), isTrue);
  });

  test('convertWhole rounds to a whole number', () {
    expect(convertWhole(1, 110), 110);
    expect(convertWhole(1234567890, 110), 135802467900);
    expect(convertWhole(7, 1 / 110), 0);
  });

  test('no two neighbouring rows are near-duplicates unless both notes', () {
    for (final rows in [
      cadHome(),
      buildRows(home: jpy, foreign: cad, rate: rateFor('JPY', 'CAD')),
    ]) {
      for (var i = 1; i < rows.length; i++) {
        final a = rows[i - 1], b = rows[i];
        final close =
            (b.homeValue - a.homeValue) / a.homeValue < 0.15;
        if (close) expect(a.isBill && b.isBill, isTrue);
      }
    }
  });
}
