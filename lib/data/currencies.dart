import 'dart:ui' show Color;

/// A note's look: a colour, and an image asset if we have one.
class BillLook {
  const BillLook(
    this.color, {
    this.asset,
    this.width = 0,
    this.height = 0,
    this.rotate = false,
  });
  final Color color;
  final String? asset;
  final int width;
  final int height;

  /// Turn the image a quarter turn (portrait notes shown sideways).
  final bool rotate;
}

/// Everything the row generator needs to know about one currency.
class CurrencyInfo {
  const CurrencyInfo({
    required this.code,
    required this.symbol,
    required this.steps,
    required this.extras,
    required this.bills,
    required this.looks,
    required this.roundTo,
    required this.minValue,
    required this.maxValue,
  });

  final String code;
  final String symbol;

  /// Round "price-tag" values, used when this is the foreign currency.
  final List<int> steps;

  /// Extra round values, used (with [bills]) when this is the home currency.
  final List<int> extras;

  /// Banknote denominations in circulation.
  final List<int> bills;
  final Map<int, BillLook> looks;

  /// "≈" amounts in this currency round to the nearest multiple of this.
  final int roundTo;

  /// Range of the list, in this currency, when it is the home currency.
  final double minValue;
  final double maxValue;
}

const cad = CurrencyInfo(
  code: 'CAD',
  symbol: r'$',
  steps: [1, 2, 3, 5, 10, 15, 20, 25, 30, 40, 50, 60, 75, 100, 150, 200],
  extras: [1, 2, 150, 200],
  bills: [5, 10, 20, 50, 100],
  looks: {
    5: BillLook(
      Color(0xFF3B7DC4),
      asset: 'assets/bills/cad_5.png',
      width: 151,
      height: 330,
      rotate: true,
    ),
    10: BillLook(
      Color(0xFF8E5BB5),
      asset: 'assets/bills/cad_10.png',
      width: 151,
      height: 330,
      rotate: true,
    ),
    20: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/cad_20.png',
      width: 151,
      height: 330,
      rotate: true,
    ),
    50: BillLook(
      Color(0xFFD0443E),
      asset: 'assets/bills/cad_50.png',
      width: 151,
      height: 330,
      rotate: true,
    ),
    100: BillLook(
      Color(0xFF9C7A52),
      asset: 'assets/bills/cad_100.png',
      width: 151,
      height: 330,
      rotate: true,
    ),
  },
  roundTo: 1,
  minValue: 0.9,
  maxValue: 200,
);

const jpy = CurrencyInfo(
  code: 'JPY',
  symbol: '¥',
  steps: [
    100, 200, 300, 500, 700, 1000, 1500, 2000, 2500, 3000, 4000, 5000,
    6000, 7000, 8000, 10000, 12000, 15000, 20000, //
  ],
  extras: [100, 200, 300, 500, 700, 1500, 2500, 3000, 4000, 15000, 20000],
  bills: [1000, 2000, 5000, 10000],
  looks: {
    1000: BillLook(Color(0xFF3B7DC4)),
    2000: BillLook(Color(0xFF2A9D8F)),
    5000: BillLook(Color(0xFF8E5BB5)),
    10000: BillLook(Color(0xFFA9742F)),
  },
  roundTo: 10,
  minValue: 90,
  maxValue: 22000,
);

const currencies = <String, CurrencyInfo>{'CAD': cad, 'JPY': jpy};

/// PLACEHOLDER rates: units of each currency per 1 CAD. Hard-coded for v0.1;
/// live rates come later. Change the numbers here and nothing else.
const unitsPerCad = <String, double>{'CAD': 1, 'JPY': 110};

/// How many [foreign] units one [home] unit buys.
double rateFor(String home, String foreign) =>
    unitsPerCad[foreign]! / unitsPerCad[home]!;
