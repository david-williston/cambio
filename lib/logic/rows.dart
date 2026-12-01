import '../data/currencies.dart';

/// Which side of a row holds the exact (source) value.
enum ExactSide { home, foreign }

/// One line of the list. Home is always shown on the left.
class PriceRow {
  const PriceRow({
    required this.exactSide,
    required this.exact,
    required this.approx,
    required this.isBill,
    required this.homeValue,
    required this.isExact,
  });

  final ExactSide exactSide;

  /// The source value (a price-tag step, a note, or a round number).
  final int exact;

  /// The converted value, rounded for feel (not for accuracy).
  final int approx;

  /// True when [exact] is a real banknote of its currency.
  final bool isBill;

  /// The row's worth in the home currency; the list is sorted by this.
  final double homeValue;

  /// True when the converted side needed no rounding, so "=" reads true.
  final bool isExact;

  int get homeAmount => exactSide == ExactSide.home ? exact : approx;
  int get foreignAmount => exactSide == ExactSide.home ? approx : exact;
}

/// True when [v] already sits on a whole multiple of [step] (and [step] or more).
bool _isWhole(double v, int step) {
  final q = v / step;
  return q >= 1 && (q - q.roundToDouble()).abs() < 1e-9;
}

/// Rounds [v] (an amount in [c]) to [c]'s "≈" step for that size.
int _roundTo(double v, CurrencyInfo c) {
  final step = c.stepFor(v);
  final r = (v / step).round() * step;
  return r < step ? step : r;
}

/// A non-banknote row is dropped when its converted side, once rounded, is off
/// by more than this fraction (so CA$1 ≈ €0.65 → 1 and €1 ≈ CA$1.54 → 2 go,
/// while €2 ≈ CA$3.08 → 3 and 2.5 → 3 stay). 25% sits between 20% (still reads
/// as "about") and 29% (1.4 → 1, which misleads).
const double maxRoundingError = 0.25;

bool _meaningful(double exact, int rounded, bool isBill) {
  if (isBill) return true;
  if (rounded <= 0) return false;
  return (rounded - exact).abs() / exact <= maxRoundingError;
}

/// Builds the merged, value-ordered list for [home] against [foreign].
/// [rate] is foreign units per one home unit.
///
/// Sources: foreign price-tag steps, plus home banknotes and round values.
/// Rows within [dedupeTolerance] of each other in value collapse to one,
/// preferring a banknote row, else the foreign-exact row.
List<PriceRow> buildRows({
  required CurrencyInfo home,
  required CurrencyInfo foreign,
  required double rate,
  double dedupeTolerance = 0.15,
}) {
  final rows = <PriceRow>[];

  for (final v in foreign.steps) {
    final h = v / rate;
    if (h < home.minValue || h > home.maxValue) continue;
    final approx = _roundTo(h, home);
    final bill = foreign.bills.contains(v);
    if (!_meaningful(h, approx, bill)) continue;
    rows.add(
      PriceRow(
        exactSide: ExactSide.foreign,
        exact: v,
        approx: approx,
        isBill: bill,
        homeValue: h,
        isExact: _isWhole(h, home.stepFor(h)),
      ),
    );
  }

  final homeValues = {...home.bills, ...home.extras};
  for (final v in homeValues) {
    if (v < home.minValue || v > home.maxValue) continue;
    final approx = _roundTo(v * rate, foreign);
    final bill = home.bills.contains(v);
    if (!_meaningful(v * rate, approx, bill)) continue;
    rows.add(
      PriceRow(
        exactSide: ExactSide.home,
        exact: v,
        approx: approx,
        isBill: bill,
        homeValue: v.toDouble(),
        isExact: _isWhole(v * rate, foreign.stepFor(v * rate)),
      ),
    );
  }

  rows.sort((a, b) {
    final c = a.homeValue.compareTo(b.homeValue);
    if (c != 0) return c;
    return (b.isBill ? 1 : 0) - (a.isBill ? 1 : 0);
  });

  final kept = <PriceRow>[];
  for (final r in rows) {
    // A replacement is re-checked against the new last row, so chains merge.
    while (true) {
      if (kept.isEmpty) {
        kept.add(r);
        break;
      }
      final prev = kept.last;
      final close =
          (r.homeValue - prev.homeValue) / prev.homeValue < dedupeTolerance;
      if (!close || (r.isBill && prev.isBill)) {
        kept.add(r);
        break;
      }
      final replaces =
          (r.isBill && !prev.isBill) ||
          (!r.isBill &&
              !prev.isBill &&
              r.exactSide == ExactSide.foreign &&
              prev.exactSide == ExactSide.home);
      if (!replaces) break; // drop r
      kept.removeLast();
    }
  }

  // Rounding can make two rows read the same; keep the banknote row, else the
  // foreign-exact one.
  final out = <PriceRow>[];
  final at = <String, int>{};
  for (final r in kept) {
    final key = '${r.homeAmount}|${r.foreignAmount}';
    final i = at[key];
    if (i == null) {
      at[key] = out.length;
      out.add(r);
      continue;
    }
    final prev = out[i];
    final better =
        (r.isBill && !prev.isBill) ||
        (r.isBill == prev.isBill &&
            r.exactSide == ExactSide.foreign &&
            prev.exactSide == ExactSide.home);
    if (better) out[i] = r;
  }
  return out;
}

/// Exact whole-number conversion for the calculator.
int convertWhole(int amount, double rate) => (amount * rate).round();
