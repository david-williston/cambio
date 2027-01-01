import 'package:cambio/data/currencies.dart';
import 'package:cambio/logic/rows.dart';
import 'package:flutter_test/flutter_test.dart';

List<PriceRow> cadHome() =>
    buildRows(home: cad, foreign: jpy, rate: rateFor('CAD', 'JPY'));

void main() {
  pairsTest();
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
        final close = (b.homeValue - a.homeValue) / a.homeValue < 0.15;
        if (close) expect(a.isBill && b.isBill, isTrue);
      }
    }
  });

  group('MXN', () {
    test('CAD home: notes, rounding tiers, order', () {
      final rows = buildRows(home: cad, foreign: mxn, rate: 13);
      PriceRow row(ExactSide s, int e) =>
          rows.firstWhere((r) => r.exactSide == s && r.exact == e);
      // 100 pesos is a note, worth $7.69 -> $8.
      expect(row(ExactSide.foreign, 100).isBill, isTrue);
      expect(row(ExactSide.foreign, 100).approx, 8);
      // $100 is 1,300 pesos (10s from 1,000); $50 is 650 (5s from 100).
      expect(row(ExactSide.home, 100).approx, 1300);
      expect(row(ExactSide.home, 50).approx % 5, 0);
      final v = rows.map((r) => r.homeValue).toList();
      expect(v, orderedEquals([...v]..sort()));
    });

    test('rounding tiers: 1 peso, then 5 from 100, 10 from 1,000', () {
      expect(mxn.stepFor(99), 1);
      expect(mxn.stepFor(100), 5);
      expect(mxn.stepFor(999), 5);
      expect(mxn.stepFor(1000), 10);
      expect(jpy.stepFor(50000), 10);
      // $5 at 12.9 = 64.5 pesos -> whole pesos.
      final rows = buildRows(home: cad, foreign: mxn, rate: 12.93);
      final c5 = rows.firstWhere(
        (r) => r.exactSide == ExactSide.home && r.exact == 5,
      );
      expect(c5.approx, 65);
    });

    test('MXN home: range MX\$15 to 3,000, notes on the left', () {
      final rows = buildRows(home: mxn, foreign: cad, rate: 1 / 13);
      expect(rows.first.homeValue, greaterThanOrEqualTo(15));
      expect(rows.last.homeValue, lessThanOrEqualTo(3000));
      expect(
        rows.any((r) => r.exactSide == ExactSide.home && r.exact == 500),
        isTrue,
      );
    });

    test('cross pair JPY home, MXN foreign uses the derived rate', () {
      final rate = rateFor('JPY', 'MXN');
      expect(rate, closeTo(13 / 110, 1e-12));
      final rows = buildRows(home: jpy, foreign: mxn, rate: rate);
      expect(rows, isNotEmpty);
      expect(
        rows.every((r) => r.homeAmount > 0 && r.foreignAmount > 0),
        isTrue,
      );
    });
  });

  group('EUR', () {
    test('CAD home: notes, whole euros', () {
      final rows = buildRows(home: cad, foreign: eur, rate: 0.62);
      PriceRow row(ExactSide s, int e) =>
          rows.firstWhere((r) => r.exactSide == s && r.exact == e);
      expect(row(ExactSide.foreign, 50).isBill, isTrue);
      expect(row(ExactSide.foreign, 50).approx, 81); // 80.6 dollars
      expect(row(ExactSide.home, 20).approx, 12); // 12.4 euros
      final v = rows.map((r) => r.homeValue).toList();
      expect(v, orderedEquals([...v]..sort()));
    });

    test('cross pair EUR home, JPY foreign', () {
      final rate = rateFor('EUR', 'JPY', {'CAD': 1, 'JPY': 108.4, 'EUR': 0.62});
      expect(rate, closeTo(174.84, 0.01));
      final rows = buildRows(home: eur, foreign: jpy, rate: rate);
      final e10 = rows.firstWhere(
        (r) => r.exactSide == ExactSide.home && r.exact == 10,
      );
      expect(e10.isBill, isTrue);
      expect(e10.approx, 1750);
    });
  });

  test('every currency is complete: notes have looks, seed rate set', () {
    for (final c in currencies.values) {
      expect(c.seedUnitsPerCad, greaterThan(0), reason: c.code);
      for (final b in c.bills) {
        expect(c.looks.containsKey(b), isTrue, reason: '${c.code} $b');
      }
    }
    expect(currencies.keys.toSet(), {
      'CAD',
      'USD',
      'MXN',
      'COP',
      'BRL',
      'PEN',
      'EUR',
      'ETB',
      'JPY',
      'VND',
      'CNY',
      'THB',
      'AUD',
      'RUB',
      'GBP', //
    });
  });

  group('every currency against CAD, both ways', () {
    for (final c in currencies.values.where((c) => c.code != 'CAD')) {
      test(c.code, () {
        final r = rateFor('CAD', c.code);
        for (final (h, f, rate) in [(cad, c, r), (c, cad, 1 / r)]) {
          final rows = buildRows(home: h, foreign: f, rate: rate);
          expect(rows.length, greaterThanOrEqualTo(8), reason: h.code);
          final v = rows.map((x) => x.homeValue).toList();
          expect(v, orderedEquals([...v]..sort()));
          expect(
            rows.every((x) => x.homeAmount > 0 && x.foreignAmount > 0),
            isTrue,
          );
          // Some of c's own notes show up.
          expect(
            rows.any(
              (x) =>
                  x.isBill &&
                  (x.exactSide == ExactSide.home ? h : f).code == c.code,
            ),
            isTrue,
            reason: '${h.code} home',
          );
          // "≈" amounts sit on the currency's rounding step.
          for (final x in rows) {
            final conv = x.exactSide == ExactSide.home ? f : h;
            expect(
              x.approx % conv.stepFor(x.approx.toDouble()),
              0,
              reason: '${conv.code} ${x.approx}',
            );
          }
        }
      });
    }
  });

  test('COP rounds to 100s, then 500s and 1,000s', () {
    final rows = buildRows(home: cad, foreign: cop, rate: 2444.7);
    PriceRow row(int e) =>
        rows.firstWhere((r) => r.exactSide == ExactSide.home && r.exact == e);
    expect(row(1).approx, 2400); // 2,444.7
    expect(row(5).approx, 12000); // 12,223.5 -> 500s
    expect(row(50).approx, 122000); // 122,235 -> 1,000s
  });

  group('VND', () {
    final rate = rateFor('CAD', 'VND');
    final rows = buildRows(home: cad, foreign: vnd, rate: rate);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [20000, 50000, 100000, 200000, 500000]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'VND $n');
      }
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('rounds to 1,000, then 10,000 and 100,000', () {
      final rows = buildRows(home: cad, foreign: vnd, rate: 18042.49);
      PriceRow row(int e) =>
          rows.firstWhere((r) => r.exactSide == ExactSide.home && r.exact == e);
      expect(row(2).approx, 36000); // 36,085
      expect(row(5).approx, 90000); // 90,212
      expect(row(20).approx, 360000); // 360,850 -> 10,000s
      expect(row(200).approx, 3600000); // 3,608,498 -> 100,000s
    });

    test('= only when the number needs no rounding', () {
      PriceRow c2(double rate) => buildRows(
        home: cad,
        foreign: vnd,
        rate: rate,
      ).firstWhere((r) => r.exactSide == ExactSide.home && r.exact == 2);
      expect(c2(18000).isExact, isTrue); // 36,000 exactly
      expect(c2(18042.49).isExact, isFalse); // 36,085 shown as 36,000
    });

    test('VND home, CAD foreign shows VND notes and a sign', () {
      final back = buildRows(home: vnd, foreign: cad, rate: 1 / rate);
      expect(
        back.any((r) => r.isBill && r.exactSide == ExactSide.home),
        isTrue,
      );
      expect(vnd.sign, '₫');
    });
  });

  group('CNY', () {
    final rows = buildRows(home: cad, foreign: cny, rate: 4.63);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [5, 10, 20, 50, 100]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'CNY $n');
      }
      // The 1 yuan is under CA$0.25: no row for it.
      expect(
        rows.any((r) => r.exactSide == ExactSide.foreign && r.exact == 1),
        isFalse,
      );
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('rounds to 1, then 5 and 10', () {
      expect(cny.stepFor(99), 1);
      expect(cny.stepFor(100), 5);
      expect(cny.stepFor(1000), 10);
      PriceRow row(int e) =>
          rows.firstWhere((r) => r.exactSide == ExactSide.home && r.exact == e);
      expect(row(5).approx, 23); // 23.15
      expect(row(50).approx, 230); // 231.5 -> 5s
    });

    test('= only when the number needs no rounding', () {
      PriceRow c5(double rate) => buildRows(
        home: cad,
        foreign: cny,
        rate: rate,
      ).firstWhere((r) => r.exactSide == ExactSide.home && r.exact == 5);
      expect(c5(4.6).isExact, isTrue); // 23 exactly
      expect(c5(4.63).isExact, isFalse); // 23.15 shown as 23
    });

    test('CNY home, CAD foreign shows yuan notes and a sign', () {
      final back = buildRows(home: cny, foreign: cad, rate: 1 / 4.63);
      expect(
        back.any((r) => r.isBill && r.exactSide == ExactSide.home),
        isTrue,
      );
      expect(cny.signBeside(cad), '¥');
    });

    test('CN¥ only when the other side is the yen', () {
      expect(cny.signBeside(jpy), 'CN¥');
      expect(jpy.signBeside(cny), '¥');
      for (final c in currencies.values) {
        if (c.code != 'JPY') expect(cny.signBeside(c), '¥', reason: c.code);
        if (c.code != 'CNY') {
          expect(c.signBeside(cny), c.sign ?? '', reason: c.code);
        }
      }
    });
  });

  group('THB', () {
    final rows = buildRows(home: cad, foreign: thb, rate: 23.6);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [50, 100, 500, 1000]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'THB $n');
      }
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('rounds to 1, then 5 and 10', () {
      expect(thb.stepFor(99), 1);
      expect(thb.stepFor(100), 5);
      expect(thb.stepFor(1000), 10);
      PriceRow row(int e) =>
          rows.firstWhere((r) => r.exactSide == ExactSide.home && r.exact == e);
      expect(row(5).approx, 120); // 118
      expect(row(50).approx, 1180);
    });

    test('THB home, CAD foreign shows baht notes, the 20 too', () {
      final back = buildRows(home: thb, foreign: cad, rate: 1 / 23.6);
      expect(
        back.any(
          (r) => r.isBill && r.exactSide == ExactSide.home && r.exact == 20,
        ),
        isTrue,
      );
    });
  });

  group('AUD', () {
    final rows = buildRows(home: cad, foreign: aud, rate: 1.07);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [5, 10, 20, 50, 100]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'AUD $n');
      }
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('AUD home, CAD foreign shows Australian notes', () {
      final back = buildRows(home: aud, foreign: cad, rate: 1 / 1.07);
      expect(
        back.any((r) => r.isBill && r.exactSide == ExactSide.home),
        isTrue,
      );
    });
  });

  group('RUB', () {
    final rows = buildRows(home: cad, foreign: rub, rate: 57.8);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [100, 200, 500, 1000, 2000, 5000]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'RUB $n');
      }
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('rounds to 1, then 5, 10 and 100', () {
      expect(rub.stepFor(99), 1);
      expect(rub.stepFor(100), 5);
      expect(rub.stepFor(1000), 10);
      expect(rub.stepFor(10000), 100);
    });

    test('the 5 and 10 rubles never get a row, and have no image', () {
      for (final other in currencies.values.where((c) => c.code != 'RUB')) {
        for (final (h, f) in [(other, rub), (rub, other)]) {
          final rows = buildRows(
            home: h,
            foreign: f,
            rate: rateFor(h.code, f.code),
          );
          expect(
            rows.any(
              (r) =>
                  r.isBill &&
                  (r.exactSide == ExactSide.home ? h : f) == rub &&
                  r.exact < 50,
            ),
            isFalse,
            reason: '${h.code}->${f.code}',
          );
        }
      }
      expect((rub.looks[5]!.asset, rub.looks[10]!.asset), (null, null));
    });
  });

  group('GBP', () {
    final rows = buildRows(home: cad, foreign: gbp, rate: 0.545);

    test('notes in range are bill rows, with no repeated rows', () {
      for (final n in [5, 10, 20, 50]) {
        final r = rows.firstWhere(
          (r) => r.exactSide == ExactSide.foreign && r.exact == n,
        );
        expect(r.isBill, isTrue, reason: 'GBP $n');
      }
      final seen = <String>{};
      for (final r in rows) {
        expect(seen.add('${r.homeAmount}|${r.foreignAmount}'), isTrue);
      }
    });

    test('GBP home, CAD foreign shows pound notes', () {
      final back = buildRows(home: gbp, foreign: cad, rate: 1 / 0.545);
      expect(
        back.any((r) => r.isBill && r.exactSide == ExactSide.home),
        isTrue,
      );
    });
  });
}

void pairsTest() {
  test('every pair, both ways, reads cleanly at the seed rates', () {
    for (final h in currencies.values) {
      for (final f in currencies.values) {
        if (h.code == f.code) continue;
        final label = '${h.code}->${f.code}';
        final rows = buildRows(
          home: h,
          foreign: f,
          rate: rateFor(h.code, f.code),
        );
        expect(rows.length, greaterThanOrEqualTo(10), reason: label);
        final seen = <String>{};
        int? ph, pf;
        for (final r in rows) {
          expect(r.homeAmount, greaterThan(0), reason: label);
          expect(r.foreignAmount, greaterThan(0), reason: label);
          expect(
            seen.add('${r.homeAmount}|${r.foreignAmount}'),
            isTrue,
            reason: '$label duplicate ${r.homeAmount} ≈ ${r.foreignAmount}',
          );
          if (ph != null) {
            expect(r.homeAmount, greaterThanOrEqualTo(ph), reason: label);
            expect(r.foreignAmount, greaterThanOrEqualTo(pf!), reason: label);
          }
          ph = r.homeAmount;
          pf = r.foreignAmount;
        }
      }
    }
  });

  test('signs: every currency but the letter-only ones has one', () {
    expect([cad, usd, mxn, cop].map((c) => c.sign), everyElement(r'$'));
    expect((jpy.sign, eur.sign, brl.sign, vnd.sign), ('¥', '€', r'R$', '₫'));
    expect(cny.sign, '¥');
    expect(thb.sign, '฿');
    expect(aud.sign, r'$');
    expect(rub.sign, '₽');
    expect(gbp.sign, '£');
    expect((pen.sign, etb.sign), (null, null));
  });
}
