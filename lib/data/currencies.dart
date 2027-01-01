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
    required this.name,
    required this.flag,
    this.sign,
    required this.seedUnitsPerCad,
    this.roundTiers = const [],
    required this.steps,
    required this.extras,
    required this.bills,
    required this.looks,
    required this.roundTo,
    this.decimals = 2,
    required this.minValue,
    required this.maxValue,
  });

  final String code;
  final String name;
  final String flag;

  /// The currency sign shown before row numbers (\$, ¥, €, R\$), or null
  /// when the currency has only a letter abbreviation (S/, Br).
  final String? sign;

  /// The sign to write before this currency's numbers when [other] is on the
  /// other side ('' when it has none). The yen and the yuan share ¥, so where
  /// they meet the yuan is written CN¥.
  String signBeside(CurrencyInfo other) =>
      code == 'CNY' && other.code == 'JPY' ? 'CN¥' : sign ?? '';

  /// Bundled fallback rate: units of this currency per 1 CAD. Used only
  /// before any live rate has been fetched.
  final double seedUnitsPerCad;

  /// Finer/coarser "≈" rounding for bigger amounts: (from, step) pairs in
  /// ascending order, overriding [roundTo] once the amount reaches `from`.
  final List<(int, int)> roundTiers;

  /// Round "price-tag" values, used when this is the foreign currency.
  final List<int> steps;

  /// Extra round values, used (with [bills]) when this is the home currency.
  final List<int> extras;

  /// Banknote denominations in circulation.
  final List<int> bills;
  final Map<int, BillLook> looks;

  /// "≈" amounts in this currency round to the nearest multiple of this.
  final int roundTo;

  /// Digits after the point in an exact amount: none where nobody uses cents.
  final int decimals;

  /// The rounding step for an amount of about [v] in this currency.
  int stepFor(double v) {
    var step = roundTo;
    for (final (from, s) in roundTiers) {
      if (v >= from) step = s;
    }
    return step;
  }

  /// Range of the list, in this currency, when it is the home currency.
  final double minValue;
  final double maxValue;
}

const cad = CurrencyInfo(
  code: 'CAD',
  name: 'Canadian dollar',
  flag: '🇨🇦',
  sign: r'$',
  seedUnitsPerCad: 1,
  steps: [1, 2, 3, 5, 10, 15, 20, 25, 30, 40, 50, 60, 75, 100, 150, 200],
  extras: [1, 2, 150, 200],
  bills: [5, 10, 20, 50, 100],
  looks: {
    5: BillLook(
      Color(0xFF3B7DC4),
      asset: 'assets/bills/cad_5.webp',
      width: 151,
      height: 330,
      rotate: true,
    ),
    10: BillLook(
      Color(0xFF8E5BB5),
      asset: 'assets/bills/cad_10.webp',
      width: 151,
      height: 330,
      rotate: true,
    ),
    20: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/cad_20.webp',
      width: 151,
      height: 330,
      rotate: true,
    ),
    50: BillLook(
      Color(0xFFD0443E),
      asset: 'assets/bills/cad_50.webp',
      width: 151,
      height: 330,
      rotate: true,
    ),
    100: BillLook(
      Color(0xFF9C7A52),
      asset: 'assets/bills/cad_100.webp',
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
  name: 'Japanese yen',
  flag: '🇯🇵',
  sign: '¥',
  seedUnitsPerCad: 110,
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
  decimals: 0,
  minValue: 90,
  maxValue: 22000,
);

/// Vietnamese dong. Price tags say "50k" for 50,000, and the biggest note is
/// worth under CA$40, so the list runs to millions. The 1,000 to 5,000 notes
/// are cotton and are only small change, shown as plain colours; the 10,000
/// and up are polymer, with images (see docs/BILL_SOURCES.md). "≈"
/// amounts round to 1,000 dong, then 10,000 from 100,000, 50,000 from
/// 500,000 and 100,000 from 2 million.
const vnd = CurrencyInfo(
  code: 'VND',
  name: 'Vietnamese dong',
  flag: '🇻🇳',
  sign: '₫',
  seedUnitsPerCad: 18000,
  steps: [
    5000, 10000, 15000, 20000, 30000, 50000, 70000, 100000, 150000, 200000,
    300000, 400000, 500000, 700000, 1000000, 1500000, 2000000, 3000000,
    5000000, //
  ],
  extras: [15000, 150000, 300000, 1000000, 2000000, 3000000],
  bills: [1000, 2000, 5000, 10000, 20000, 50000, 100000, 200000, 500000],
  looks: {
    1000: BillLook(Color(0xFF8E7BA8)),
    2000: BillLook(Color(0xFF7C9A8E)),
    5000: BillLook(Color(0xFF3B7DC4)),
    10000: BillLook(
      Color(0xFF8A9A3F),
      asset: 'assets/bills/vnd_10000.webp',
      width: 356,
      height: 154,
    ),
    20000: BillLook(
      Color(0xFF3E6FB0),
      asset: 'assets/bills/vnd_20000.webp',
      width: 356,
      height: 152,
    ),
    50000: BillLook(
      Color(0xFFD66A8E),
      asset: 'assets/bills/vnd_50000.webp',
      width: 356,
      height: 150,
    ),
    100000: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/vnd_100000.webp',
      width: 356,
      height: 152,
    ),
    200000: BillLook(
      Color(0xFFB5603E),
      asset: 'assets/bills/vnd_200000.webp',
      width: 356,
      height: 152,
    ),
    500000: BillLook(
      Color(0xFF2A8FA8),
      asset: 'assets/bills/vnd_500000.webp',
      width: 356,
      height: 152,
    ),
  },
  roundTo: 1000,
  decimals: 0,
  roundTiers: [(100000, 10000), (500000, 50000), (2000000, 100000)],
  minValue: 15000,
  maxValue: 4000000,
);

/// Chinese yuan (renminbi). The note images are an earlier printing of the
/// fifth series (see docs/BILL_SOURCES.md). The 1 yuan note is worth too
/// little to get a row, so it has only a plain colour.
/// "≈" amounts round like the peso's: 1 yuan under 100, 5 from 100 and 10
/// from 1,000.
const cny = CurrencyInfo(
  code: 'CNY',
  name: 'Chinese yuan',
  flag: '🇨🇳',
  sign: '¥',
  seedUnitsPerCad: 4.6,
  steps: [5, 10, 15, 20, 30, 40, 50, 70, 100, 150, 200, 300, 500, 700, 1000],
  extras: [15, 30, 70, 150, 200, 300, 500, 700, 1000],
  bills: [1, 5, 10, 20, 50, 100],
  looks: {
    1: BillLook(Color(0xFF7A8438)),
    5: BillLook(
      Color(0xFF7E4E9E),
      asset: 'assets/bills/cny_5.webp',
      width: 480,
      height: 207,
    ),
    10: BillLook(
      Color(0xFF2F66A8),
      asset: 'assets/bills/cny_10.webp',
      width: 480,
      height: 233,
    ),
    20: BillLook(
      Color(0xFF8D6440),
      asset: 'assets/bills/cny_20.webp',
      width: 480,
      height: 214,
    ),
    50: BillLook(
      Color(0xFF2E8B57),
      asset: 'assets/bills/cny_50.webp',
      width: 480,
      height: 224,
    ),
    100: BillLook(
      Color(0xFFC62F2F),
      asset: 'assets/bills/cny_100.webp',
      width: 480,
      height: 236,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5), (1000, 10)],
  minValue: 5,
  maxValue: 1000,
);

/// Thai baht. The 500 and 1,000 note images are a little smaller than the
/// others (see docs/BILL_SOURCES.md). "≈" amounts round like the peso's:
/// 1 baht under 100, 5 from 100 and 10 from 1,000.
const thb = CurrencyInfo(
  code: 'THB',
  name: 'Thai baht',
  flag: '🇹🇭',
  sign: '฿',
  seedUnitsPerCad: 23.6,
  steps: [
    20, 30, 50, 70, 100, 150, 200, 300, 400, 500, 700, 1000, 1500, 2000,
    3000, 4000, 5000, //
  ],
  extras: [30, 70, 150, 200, 300, 700, 1500, 2000, 3000, 5000],
  bills: [20, 50, 100, 500, 1000],
  looks: {
    20: BillLook(
      Color(0xFF5E9455),
      asset: 'assets/bills/thb_20.webp',
      width: 480,
      height: 250,
    ),
    50: BillLook(
      Color(0xFF3E74B8),
      asset: 'assets/bills/thb_50.webp',
      width: 480,
      height: 240,
    ),
    100: BillLook(
      Color(0xFFC4484E),
      asset: 'assets/bills/thb_100.webp',
      width: 480,
      height: 230,
    ),
    500: BillLook(
      Color(0xFF8E5A93),
      asset: 'assets/bills/thb_500.webp',
      width: 367,
      height: 169,
    ),
    1000: BillLook(
      Color(0xFFA9743F),
      asset: 'assets/bills/thb_1000.webp',
      width: 382,
      height: 170,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5), (1000, 10)],
  minValue: 20,
  maxValue: 5000,
);

/// Australian dollar, with the Canadian dollar's price tags and range.
const aud = CurrencyInfo(
  code: 'AUD',
  name: 'Australian dollar',
  flag: '🇦🇺',
  sign: r'$',
  seedUnitsPerCad: 1.07,
  steps: [1, 2, 3, 5, 10, 15, 20, 25, 30, 40, 50, 60, 75, 100, 150, 200],
  extras: [1, 2, 150, 200],
  bills: [5, 10, 20, 50, 100],
  looks: {
    5: BillLook(
      Color(0xFF9A62A8),
      asset: 'assets/bills/aud_5.webp',
      width: 480,
      height: 240,
    ),
    10: BillLook(
      Color(0xFF3585B8),
      asset: 'assets/bills/aud_10.webp',
      width: 480,
      height: 227,
    ),
    20: BillLook(
      Color(0xFFD2533F),
      asset: 'assets/bills/aud_20.webp',
      width: 480,
      height: 217,
    ),
    50: BillLook(
      Color(0xFFB8912C),
      asset: 'assets/bills/aud_50.webp',
      width: 480,
      height: 207,
    ),
    100: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/aud_100.webp',
      width: 480,
      height: 198,
    ),
  },
  roundTo: 1,
  minValue: 0.9,
  maxValue: 200,
);

/// Russian ruble. The 5 and 10 ruble notes are worth too little to get a
/// row, so they have only a plain colour. "≈" amounts round to 1 ruble under
/// 100, 5 from 100, 10 from 1,000 and 100 from 10,000.
const rub = CurrencyInfo(
  code: 'RUB',
  name: 'Russian ruble',
  flag: '🇷🇺',
  sign: '₽',
  seedUnitsPerCad: 57.8,
  steps: [
    50, 100, 150, 200, 300, 500, 700, 1000, 1500, 2000, 3000, 4000, 5000,
    7000, 10000, //
  ],
  extras: [150, 300, 700, 1500, 3000, 4000, 7000, 10000],
  bills: [5, 10, 50, 100, 200, 500, 1000, 2000, 5000],
  looks: {
    5: BillLook(Color(0xFF6E8A72)),
    10: BillLook(Color(0xFF7D7466)),
    50: BillLook(
      Color(0xFF5F7890),
      asset: 'assets/bills/rub_50.webp',
      width: 480,
      height: 205,
    ),
    100: BillLook(
      Color(0xFF8C7048),
      asset: 'assets/bills/rub_100.webp',
      width: 480,
      height: 207,
    ),
    200: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/rub_200.webp',
      width: 480,
      height: 207,
    ),
    500: BillLook(
      Color(0xFF85639A),
      asset: 'assets/bills/rub_500.webp',
      width: 480,
      height: 207,
    ),
    1000: BillLook(
      Color(0xFF4F8587),
      asset: 'assets/bills/rub_1000.webp',
      width: 480,
      height: 211,
    ),
    2000: BillLook(
      Color(0xFF2F74B5),
      asset: 'assets/bills/rub_2000.webp',
      width: 480,
      height: 211,
    ),
    5000: BillLook(
      Color(0xFFC4663C),
      asset: 'assets/bills/rub_5000.webp',
      width: 480,
      height: 211,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5), (1000, 10), (10000, 100)],
  minValue: 50,
  maxValue: 12000,
);

/// British pound. Price tags like the euro's, but the list stops a little
/// sooner, as a pound is worth more. The note images are of the backs (see
/// docs/BILL_SOURCES.md).
const gbp = CurrencyInfo(
  code: 'GBP',
  name: 'British pound',
  flag: '🇬🇧',
  sign: '£',
  seedUnitsPerCad: 0.545,
  steps: [1, 2, 3, 5, 7, 10, 15, 20, 25, 30, 40, 50, 70, 100],
  extras: [1, 2, 3, 30],
  bills: [5, 10, 20, 50],
  looks: {
    5: BillLook(
      Color(0xFF2E87A8),
      asset: 'assets/bills/gbp_5.webp',
      width: 480,
      height: 249,
    ),
    10: BillLook(
      Color(0xFFB8693A),
      asset: 'assets/bills/gbp_10.webp',
      width: 480,
      height: 253,
    ),
    20: BillLook(
      Color(0xFF75579E),
      asset: 'assets/bills/gbp_20.webp',
      width: 480,
      height: 252,
    ),
    50: BillLook(
      Color(0xFFB0445A),
      asset: 'assets/bills/gbp_50.webp',
      width: 480,
      height: 257,
    ),
  },
  roundTo: 1,
  minValue: 0.9,
  maxValue: 120,
);

/// Mexican peso. "≈" amounts round to 1 peso under 100, 5 pesos from 100 and
/// 10 pesos from 1,000, so the figure stays honest but never looks fussy.
const mxn = CurrencyInfo(
  code: 'MXN',
  name: 'Mexican peso',
  flag: '🇲🇽',
  sign: r'$',
  seedUnitsPerCad: 13,
  steps: [
    10, 20, 30, 50, 70, 100, 150, 200, 300, 400, 500, 700, 1000, 1500, 2000,
    3000, 4000, //
  ],
  extras: [30, 70, 150, 300, 700, 1500, 2000, 3000],
  bills: [20, 50, 100, 200, 500, 1000],
  looks: {
    20: BillLook(
      Color(0xFF2E8B57),
      asset: 'assets/bills/mxn_20.webp',
      width: 159,
      height: 86,
    ),
    50: BillLook(
      Color(0xFF7B3FA0),
      asset: 'assets/bills/mxn_50.webp',
      width: 86,
      height: 165,
      rotate: true,
    ),
    100: BillLook(
      Color(0xFFD32F2F),
      asset: 'assets/bills/mxn_100.webp',
      width: 80,
      height: 162,
      rotate: true,
    ),
    200: BillLook(
      Color(0xFF388E3C),
      asset: 'assets/bills/mxn_200.webp',
      width: 171,
      height: 80,
    ),
    500: BillLook(
      Color(0xFF1565C0),
      asset: 'assets/bills/mxn_500.webp',
      width: 180,
      height: 80,
    ),
    1000: BillLook(
      Color(0xFF78909C),
      asset: 'assets/bills/mxn_1000.webp',
      width: 202,
      height: 86,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5), (1000, 10)],
  minValue: 15,
  maxValue: 3000,
);

/// Euro. Whole-euro price tags; "≈" amounts round to 1 euro.
const eur = CurrencyInfo(
  code: 'EUR',
  name: 'Euro',
  flag: '🇪🇺',
  sign: '€',
  seedUnitsPerCad: 0.65,
  steps: [1, 2, 3, 5, 7, 10, 15, 20, 25, 30, 40, 50, 70, 100, 150],
  extras: [1, 2, 3, 30, 150],
  bills: [5, 10, 20, 50, 100, 200],
  looks: {
    5: BillLook(
      Color(0xFF8E9AA0),
      asset: 'assets/bills/eur_5.webp',
      width: 320,
      height: 163,
    ),
    10: BillLook(
      Color(0xFFD0443E),
      asset: 'assets/bills/eur_10.webp',
      width: 320,
      height: 168,
    ),
    20: BillLook(
      Color(0xFF3E7FC4),
      asset: 'assets/bills/eur_20.webp',
      width: 320,
      height: 172,
    ),
    50: BillLook(
      Color(0xFFE98A2B),
      asset: 'assets/bills/eur_50.webp',
      width: 320,
      height: 174,
    ),
    100: BillLook(
      Color(0xFF4C9A52),
      asset: 'assets/bills/eur_100.webp',
      width: 320,
      height: 167,
    ),
    200: BillLook(
      Color(0xFFC8A04A),
      asset: 'assets/bills/eur_200.webp',
      width: 320,
      height: 158,
    ),
  },
  roundTo: 1,
  minValue: 0.9,
  maxValue: 150,
);

/// US dollar. The \$1 is left out (no image); the \$2 is real but rare.
const usd = CurrencyInfo(
  code: 'USD',
  name: 'US dollar',
  flag: '🇺🇸',
  sign: r'$',
  seedUnitsPerCad: 0.71,
  steps: [1, 2, 3, 5, 7, 10, 15, 20, 25, 30, 40, 50, 60, 75, 100, 150],
  extras: [1, 3, 150],
  bills: [2, 5, 10, 20, 50, 100],
  looks: {
    2: BillLook(
      Color(0xFF8A8F5A),
      asset: 'assets/bills/usd_2.webp',
      width: 320,
      height: 137,
    ),
    5: BillLook(
      Color(0xFF8E6BBF),
      asset: 'assets/bills/usd_5.webp',
      width: 320,
      height: 136,
    ),
    10: BillLook(
      Color(0xFFE58F2A),
      asset: 'assets/bills/usd_10.webp',
      width: 320,
      height: 137,
    ),
    20: BillLook(
      Color(0xFF6BAA75),
      asset: 'assets/bills/usd_20.webp',
      width: 320,
      height: 137,
    ),
    50: BillLook(
      Color(0xFFD66A8E),
      asset: 'assets/bills/usd_50.webp',
      width: 320,
      height: 137,
    ),
    100: BillLook(
      Color(0xFF4A7FC1),
      asset: 'assets/bills/usd_100.webp',
      width: 320,
      height: 135,
    ),
  },
  roundTo: 1,
  minValue: 0.9,
  maxValue: 150,
);

/// Colombian peso. "≈" amounts round to 100 pesos, 500 from 10,000 and
/// 1,000 from 100,000.
const cop = CurrencyInfo(
  code: 'COP',
  name: 'Colombian peso',
  flag: '🇨🇴',
  sign: r'$',
  seedUnitsPerCad: 2450,
  steps: [
    2000,
    3000,
    5000,
    7000,
    10000,
    15000,
    20000,
    25000,
    30000,
    40000,
    50000,
    70000,
    100000,
    150000,
    200000,
    300000,
    400000,
    500000,
  ],
  extras: [3000, 15000, 30000, 150000, 200000, 300000, 500000],
  bills: [2000, 5000, 10000, 20000, 50000, 100000],
  looks: {
    2000: BillLook(
      Color(0xFF3F7FBF),
      asset: 'assets/bills/cop_2000.webp',
      width: 320,
      height: 164,
    ),
    5000: BillLook(
      Color(0xFF8D6E4A),
      asset: 'assets/bills/cop_5000.webp',
      width: 320,
      height: 156,
    ),
    10000: BillLook(
      Color(0xFFC62828),
      asset: 'assets/bills/cop_10000.webp',
      width: 320,
      height: 152,
    ),
    20000: BillLook(
      Color(0xFFEF8A1F),
      asset: 'assets/bills/cop_20000.webp',
      width: 320,
      height: 146,
    ),
    50000: BillLook(
      Color(0xFF7B4DA8),
      asset: 'assets/bills/cop_50000.webp',
      width: 320,
      height: 142,
    ),
    100000: BillLook(
      Color(0xFF3F9142),
      asset: 'assets/bills/cop_100000.webp',
      width: 320,
      height: 138,
    ),
  },
  roundTo: 100,
  decimals: 0,
  roundTiers: [(10000, 500), (100000, 1000)],
  minValue: 2000,
  maxValue: 500000,
);

/// Brazilian real.
const brl = CurrencyInfo(
  code: 'BRL',
  name: 'Brazilian real',
  flag: '🇧🇷',
  sign: r'R$',
  seedUnitsPerCad: 3.9,
  steps: [
    1,
    2,
    3,
    5,
    7,
    10,
    15,
    20,
    25,
    30,
    40,
    50,
    70,
    100,
    150,
    200,
    300,
    500,
    700,
  ],
  extras: [3, 30, 300, 500, 700],
  bills: [2, 5, 10, 20, 50, 100, 200],
  looks: {
    2: BillLook(
      Color(0xFF6C8CA8),
      asset: 'assets/bills/brl_2.webp',
      width: 320,
      height: 171,
    ),
    5: BillLook(
      Color(0xFF8E4DB0),
      asset: 'assets/bills/brl_5.webp',
      width: 320,
      height: 161,
    ),
    10: BillLook(
      Color(0xFFB71C3C),
      asset: 'assets/bills/brl_10.webp',
      width: 320,
      height: 154,
    ),
    20: BillLook(
      Color(0xFFE3B21A),
      asset: 'assets/bills/brl_20.webp',
      width: 320,
      height: 146,
    ),
    50: BillLook(
      Color(0xFFC9A87A),
      asset: 'assets/bills/brl_50.webp',
      width: 320,
      height: 149,
    ),
    100: BillLook(
      Color(0xFF2F6FB5),
      asset: 'assets/bills/brl_100.webp',
      width: 320,
      height: 143,
    ),
    200: BillLook(
      Color(0xFF8A8A86),
      asset: 'assets/bills/brl_200.webp',
      width: 320,
      height: 146,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5)],
  minValue: 2,
  maxValue: 800,
);

/// Peruvian sol.
const pen = CurrencyInfo(
  code: 'PEN',
  name: 'Peruvian sol',
  flag: '🇵🇪',
  seedUnitsPerCad: 2.45,
  steps: [1, 2, 3, 5, 7, 10, 15, 20, 30, 40, 50, 70, 100, 150, 200, 300, 500],
  extras: [3, 5, 30, 300, 500],
  bills: [10, 20, 50, 100, 200],
  looks: {
    10: BillLook(
      Color(0xFF3F9A5B),
      asset: 'assets/bills/pen_10.webp',
      width: 320,
      height: 148,
    ),
    20: BillLook(
      Color(0xFFC9A227),
      asset: 'assets/bills/pen_20.webp',
      width: 320,
      height: 146,
    ),
    50: BillLook(
      Color(0xFFC62F2F),
      asset: 'assets/bills/pen_50.webp',
      width: 320,
      height: 151,
    ),
    100: BillLook(
      Color(0xFF2F6FB5),
      asset: 'assets/bills/pen_100.webp',
      width: 320,
      height: 140,
    ),
    200: BillLook(
      Color(0xFF9D8FD0),
      asset: 'assets/bills/pen_200.webp',
      width: 320,
      height: 135,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5)],
  minValue: 2,
  maxValue: 500,
);

/// Ethiopian birr. The notes are small next to prices (the 200 is the
/// largest), so the list runs well past them.
const etb = CurrencyInfo(
  code: 'ETB',
  name: 'Ethiopian birr',
  flag: '🇪🇹',
  seedUnitsPerCad: 113,
  steps: [
    10,
    20,
    30,
    50,
    70,
    100,
    150,
    200,
    300,
    500,
    700,
    1000,
    1500,
    2000,
    3000,
    5000,
    7000,
    10000,
    15000,
    20000,
  ],
  extras: [300, 500, 1000, 2000, 5000, 10000, 20000],
  bills: [1, 5, 10, 50, 100, 200],
  looks: {
    1: BillLook(
      Color(0xFF9A8A80),
      asset: 'assets/bills/etb_1.webp',
      width: 320,
      height: 142,
    ),
    5: BillLook(
      Color(0xFF6F8F86),
      asset: 'assets/bills/etb_5.webp',
      width: 320,
      height: 142,
    ),
    10: BillLook(
      Color(0xFF4CAF68),
      asset: 'assets/bills/etb_10.webp',
      width: 320,
      height: 151,
    ),
    50: BillLook(
      Color(0xFFD0443E),
      asset: 'assets/bills/etb_50.webp',
      width: 320,
      height: 154,
    ),
    100: BillLook(
      Color(0xFF3B7DC4),
      asset: 'assets/bills/etb_100.webp',
      width: 320,
      height: 148,
    ),
    200: BillLook(
      Color(0xFF9B8FD0),
      asset: 'assets/bills/etb_200.webp',
      width: 320,
      height: 155,
    ),
  },
  roundTo: 1,
  roundTiers: [(100, 5), (1000, 10), (10000, 100)],
  minValue: 100,
  maxValue: 22000,
);

/// Every supported currency (the picker sorts them by name). Adding one is a data entry
/// here (plus its note images in assets/bills/).
final currencies = <String, CurrencyInfo>{
  for (final c in const [
    cad,
    usd,
    mxn,
    cop,
    brl,
    pen,
    eur,
    etb,
    jpy,
    vnd,
    cny,
    thb,
    aud,
    rub,
    gbp,
  ])
    c.code: c,
};

/// Bundled fallback rates: units of each currency per 1 CAD. Used only when
/// there is no cached or live rate. Live rates come from RateRepository.
Map<String, double> get bundledUnitsPerCad => {
  for (final c in currencies.values) c.code: c.seedUnitsPerCad,
};

/// How many [foreign] units one [home] unit buys. [table] is units per 1 CAD
/// (defaults to the bundled fallback).
double rateFor(String home, String foreign, [Map<String, double>? table]) {
  final t = table ?? bundledUnitsPerCad;
  return t[foreign]! / t[home]!;
}
