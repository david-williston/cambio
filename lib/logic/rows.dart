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
    rows.add(
      PriceRow(
        exactSide: ExactSide.foreign,
        exact: v,
        approx: _roundTo(h, home),
        isBill: foreign.bills.contains(v),
        homeValue: h,
        isExact: _isWhole(h, home.stepFor(h)),
      ),
    );
  }

  final homeValues = {...home.bills, ...home.extras};
  for (final v in homeValues) {
    if (v < home.minValue || v > home.maxValue) continue;
    rows.add(
      PriceRow(
        exactSide: ExactSide.home,
        exact: v,
        approx: _roundTo(v * rate, foreign),
        isBill: home.bills.contains(v),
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
  return kept;
}

/// Exact whole-number conversion for the calculator.
int convertWhole(int amount, double rate) => (amount * rate).round();
