import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/currencies.dart';
import '../logic/currency_choice.dart';
import '../logic/feedback.dart';
import '../logic/rate_controller.dart';
import '../logic/rows.dart';
import '../strings.dart';
import 'bill_chip.dart';
import 'currency_picker.dart';
import 'glint.dart';
import 'number_pad.dart';
import 'rate_ticker.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.rates});

  final RateController rates;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Left side (your money) and right side (the money you are looking at).
  CurrencyInfo home = cad;
  CurrencyInfo foreign = jpy;

  /// Codes used last, newest first: the top of the currency picker.
  List<String> _recent = const [];

  /// Calculator: which currency the typed digits are in, and the digits.
  bool activeHome = true;
  String digits = '';
  bool padOpen = false;

  /// How long the calculator takes to slide up or down.
  static const _padSlide = Duration(milliseconds: 260);

  static const _maxDigits = 12;
  static const _maxValue = 999999999999;

  String get active => activeHome ? home.code : foreign.code;

  RateController get _rates => widget.rates;

  double _rateFor(String h, String f) => _rates.snapshot.rate(h, f);

  double get rate => _rateFor(home.code, foreign.code);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rates.addListener(_onRates);
    _rates.start();
    _loadChoice();
  }

  Future<void> _loadChoice() async {
    final (h, f) = await CurrencyChoice.load();
    final recent = await CurrencyChoice.loadRecent();
    if (!mounted) return;
    setState(() {
      home = h;
      foreign = f;
      // The pair on screen counts as used, even before the first switch.
      _recent = CurrencyChoice.newest([...recent, f.code, h.code]);
    });
  }

  /// Moves a currency just switched to to the top of the picker.
  void _remember(CurrencyInfo c) {
    _recent = CurrencyChoice.newest([c.code, ..._recent]);
    CurrencyChoice.saveRecent(_recent);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rates.removeListener(_onRates);
    super.dispose();
  }

  void _onRates() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _rates.refresh();
  }

  double _swapTurns = 0;

  void _swap() {
    setState(() {
      _swapTurns += 0.5;
      final h = home;
      home = foreign;
      foreign = h;
      // The typed digits stay with their currency, which changed sides.
      activeHome = !activeHome;
    });
    CurrencyChoice.save(home, foreign);
  }

  /// Opens the currency sheet for one side. Picking the other side's
  /// currency swaps the sides. Never fetches: one fetch covers every pair.
  Future<void> _pick({required bool left}) async {
    final current = left ? home : foreign;
    final other = left ? foreign : home;
    final c = await pickCurrency(
      context,
      title: left ? Strings.pickHome : Strings.pickForeign,
      current: current,
      other: other,
      recent: _recent,
    );
    if (!mounted || c == null || c.code == current.code) return;
    _remember(c);
    if (c.code == other.code) return _swap();
    setState(() {
      if (left) {
        home = c;
      } else {
        foreign = c;
      }
      // Digits typed in the old currency would mislead: start clean.
      digits = '';
    });
    CurrencyChoice.save(home, foreign);
  }

  /// A ticker tap: same as choosing it in the foreign picker.
  void _selectForeign(CurrencyInfo c) {
    if (c.code == foreign.code || c.code == home.code) return;
    _remember(c);
    setState(() {
      foreign = c;
      digits = '';
    });
    CurrencyChoice.save(home, foreign);
  }

  Widget _codeLabel(CurrencyInfo c, {required bool left}) => InkWell(
    key: Key(left ? 'code-home' : 'code-foreign'),
    onTap: () => _pick(left: left),
    borderRadius: BorderRadius.circular(8),
    child: Tooltip(
      message: Strings.changeCurrency,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(c.code, style: _head),
              const Icon(Icons.expand_more, size: 26),
            ],
          ),
        ),
      ),
    ),
  );

  void _digit(int d) => setState(() {
    if (digits.length >= _maxDigits) return;
    if (digits.isEmpty && d == 0) return;
    digits += '$d';
  });

  void _backspace() => setState(() {
    if (digits.isNotEmpty) digits = digits.substring(0, digits.length - 1);
  });

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final fmt = NumberFormat.decimalPattern(locale);
    final rows = buildRows(home: home, foreign: foreign, rate: rate);
    final listLayout = _layoutFor(context, rows, fmt, locale);
    final padSlide = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _padSlide;
    return Scaffold(
      // Centred, it covers only the "=" / "≈" column, never a number.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AnimatedSwitcher(
        duration: padSlide,
        child: padOpen
            ? const SizedBox.shrink()
            : SizedBox.square(
                // Without a key the two boxes count as one, and nothing fades.
                key: const Key('open-calculator'),
                dimension: 80,
                child: FloatingActionButton(
                  heroTag: null,
                  tooltip: Strings.openCalculator,
                  // Solid and dark: it has to stand out over the pale list.
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  // Opens on the right-hand (foreign) amount, the one you read
                  // off price tags; a home amount carries across converted.
                  onPressed: () => setState(() {
                    if (activeHome && digits.isNotEmpty) {
                      final v = convertWhole(
                        int.parse(digits),
                        _rateFor(home.code, foreign.code),
                      );
                      digits = v <= 0 ? '' : '${v < _maxValue ? v : _maxValue}';
                    }
                    activeHome = false;
                    padOpen = true;
                  }),
                  child: const Icon(Icons.calculate_outlined, size: 44),
                ),
              ),
      ),
      appBar: AppBar(
        toolbarHeight: 76,
        centerTitle: true,
        title: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _codeLabel(home, left: true),
              ),
            ),
            SizedBox(
              width: _centreWidth,
              child: Center(
                child: IconButton.filledTonal(
                  tooltip: Strings.swap,
                  onPressed: _swap,
                  iconSize: 36,
                  constraints: const BoxConstraints.tightFor(
                    width: 64,
                    height: 64,
                  ),
                  icon: AnimatedRotation(
                    turns: _swapTurns,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    child: const Icon(Icons.swap_horiz),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: _codeLabel(foreign, left: false),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          RateTicker(
            snapshot: _rates.snapshot,
            home: home.code,
            foreign: foreign.code,
            onSelect: _selectForeign,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _rates.refresh(force: true),
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                // Stray Cats cards: compact at the start and middle, full at the
                // end. Rows keep their own count for the ledger bands.
                itemCount: rows.length + 4,
                itemBuilder: (_, i) {
                  final mid = rows.length ~/ 2;
                  if (i == 0 || i == mid + 1) {
                    return const _StrayCatsCard(compact: true);
                  }
                  if (i == rows.length + 2) return const _StrayCatsCard();
                  if (i == rows.length + 3) {
                    return _VersionLabel(
                      home: home.code,
                      foreign: foreign.code,
                      rateDate: _rates.snapshot.apiDate,
                    );
                  }
                  final n = i <= mid ? i - 1 : i - 2;
                  return ColoredBox(
                    // Ledger bands: every other row (bill and numbers
                    // together) gets a faint full-width tint.
                    color: n.isOdd
                        ? Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.05)
                        : Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _rowEdge),
                      child: _RowTile(
                        layout: listLayout,
                        glintKey: (home.code, foreign.code, rate),
                        row: rows[n],
                        home: home,
                        foreign: foreign,
                        fmt: fmt,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // Closed, the calculator is just the round button; the list gets
          // the whole screen.
          // Opening slides the panel up from the bottom edge: its top part
          // takes up space first, the rest is still below the screen.
          TweenAnimationBuilder<double>(
            tween: Tween(end: padOpen ? 1 : 0),
            duration: padSlide,
            curve: Curves.easeOutCubic,
            builder: (_, t, panel) => t == 0
                ? const SizedBox.shrink()
                : Align(
                    key: const Key('calculator'),
                    alignment: Alignment.topCenter,
                    heightFactor: t,
                    child: panel,
                  ),
            child: _calculator(fmt, listLayout.size),
          ),
        ],
      ),
    );
  }

  static const _centreWidth = 72.0;

  /// Horizontal edge padding of a row; also the space above and below a bill
  /// and below the number line, so the rhythm is even.
  static const _rowEdge = 16.0;

  /// Gap between each number column and the centre symbol column.
  static const _colGap = 16.0;

  /// Largest row number size; the list shrinks it only when the widest left or
  /// right number would not fit its half.
  static const _rowSize = 44.0;

  Object? _layoutKey;
  _ListLayout? _layoutCache;

  /// One font size and two column widths for the whole list, measured once per
  /// pair / rate / text scale / width change (not per row, not per frame).
  _ListLayout _layoutFor(
    BuildContext context,
    List<PriceRow> rows,
    NumberFormat fmt,
    String locale,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final width = MediaQuery.sizeOf(context).width;
    // The rows inherit the Scaffold's Material text style (Nunito). This
    // context sits above the Scaffold, where DefaultTextStyle is still
    // MaterialApp's monospace fallback, so take the theme's style instead.
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final key = (home.code, foreign.code, rate, scaler, width, locale, base);
    if (_layoutKey == key && _layoutCache != null) return _layoutCache!;

    final textDir = Directionality.of(context);
    double widthOf(String text, double size, bool exact) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          // Measure in the real font (Nunito), not the fallback.
          style: base.merge(numberStyle(size, exact)),
        ),
        textDirection: textDir,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    final lefts = [
      for (final r in rows)
        (
          rowLabel(home, foreign, r.homeAmount, fmt),
          r.exactSide == ExactSide.home,
        ),
    ];
    final rights = [
      for (final r in rows)
        (
          rowLabel(foreign, home, r.foreignAmount, fmt),
          r.exactSide != ExactSide.home,
        ),
    ];
    double widest(List<(String, bool)> col, double size) => col.fold(
      0.0,
      (m, e) => widthOf(e.$1, size, e.$2) > m ? widthOf(e.$1, size, e.$2) : m,
    );

    // Each column must fit its half: half the row, less half the symbol column
    // and a gap. The symbol stays at the exact centre.
    final avail = (width - 2 * _rowEdge - _centreWidth) / 2 - _colGap;
    var size = _rowSize;
    for (var i = 0; i < 8; i++) {
      final w = [
        widest(lefts, size),
        widest(rights, size),
      ].reduce((a, b) => a > b ? a : b);
      if (w <= avail) break;
      size = size * avail / w * 0.995;
    }
    final layout = _ListLayout(
      size: size,
      leftWidth: widest(lefts, size).ceilToDouble(),
      rightWidth: widest(rights, size).ceilToDouble(),
    );
    _layoutKey = key;
    return _layoutCache = layout;
  }

  /// A row number with its sign ("¥1,000", "\$5", or bare "27"). The sign is
  /// part of the text, so it shares the number's size and weight and is
  /// measured with it.
  static String rowLabel(
    CurrencyInfo c,
    CurrencyInfo other,
    int amount,
    NumberFormat fmt,
  ) => '${signFor(c, other) ?? ''}${fmt.format(amount)}';

  /// Row number style: exact side heavier and bright, converted side dimmer.
  static TextStyle numberStyle(double size, bool exact) => TextStyle(
    fontSize: size,
    fontWeight: exact ? FontWeight.w800 : FontWeight.w700,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static const _head = TextStyle(fontSize: 30, fontWeight: FontWeight.w900);

  /// [numberSize] is the list's number size, so typed amounts match the rows.
  Widget _calculator(NumberFormat fmt, double numberSize) {
    final scheme = Theme.of(context).colorScheme;
    final amount = digits.isEmpty ? null : int.parse(digits);
    Widget field(CurrencyInfo c) {
      final other = c.code == home.code ? foreign : home;
      final isActive = active == c.code;
      final text = isActive
          ? (amount == null ? '' : fmt.format(amount))
          : (amount == null
                ? ''
                : fmt.format(
                    convertWhole(amount, _rateFor(other.code, c.code)),
                  ));
      return GestureDetector(
        onTap: () => setState(() {
          if (active != c.code) {
            // Carry the shown value across so switching fields feels natural.
            if (amount != null) {
              final v = convertWhole(amount, _rateFor(active, c.code));
              digits = v <= 0 ? '' : '${v < _maxValue ? v : _maxValue}';
            }
            activeHome = c.code == home.code;
          }
          padOpen = true;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            color: isActive
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              // Code and amount shrink together, so a wide amount never
              // pushes the field past its width.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        c.code,
                        style: TextStyle(
                          fontSize: 16,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (text.isEmpty)
                        Text(
                          Strings.enterAmount,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 18,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        )
                      else
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: numberSize,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      elevation: 8,
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // One field per line, so big amounts (millions of dong) keep
              // their full size instead of shrinking to fit half the width.
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        field(home),
                        const SizedBox(height: 6),
                        field(foreign),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: Strings.hidePad,
                    onPressed: () => setState(() => padOpen = false),
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              NumberPad(
                onDigit: _digit,
                onBackspace: _backspace,
                onClear: () => setState(() => digits = ''),
                onNext: () => setState(() => padOpen = false),
                nextLabel: Strings.done,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The list-wide number size and column widths.
class _ListLayout {
  const _ListLayout({
    required this.size,
    required this.leftWidth,
    required this.rightWidth,
  });

  final double size;
  final double leftWidth;
  final double rightWidth;
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.layout,
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
  });

  final _ListLayout layout;

  /// Changes when the pair or the rate does: the "=" / "≈" shines.
  final Object glintKey;
  final PriceRow row;
  final CurrencyInfo home;
  final CurrencyInfo foreign;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final homeExact = row.exactSide == ExactSide.home;
    final dim = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.35),
      scheme.onSurfaceVariant,
    );

    TextStyle styleFor(bool exact) => _HomeScreenState.numberStyle(
      layout.size,
      exact,
    ).copyWith(color: exact ? scheme.onSurface : dim);

    const edge = _HomeScreenState._rowEdge;
    return Padding(
      padding: const EdgeInsets.only(top: edge, bottom: edge),
      child: LayoutBuilder(
        builder: (context, box) {
          final homeText = _HomeScreenState.rowLabel(
            home,
            foreign,
            row.homeAmount,
            fmt,
          );
          final foreignText = _HomeScreenState.rowLabel(
            foreign,
            home,
            row.foreignAmount,
            fmt,
          );
          final homeStyle = styleFor(homeExact);
          final foreignStyle = styleFor(!homeExact);

          final reduced = MediaQuery.disableAnimationsOf(context);
          Widget number(String text, TextStyle base, TextAlign align) {
            final at = align == TextAlign.left
                ? Alignment.centerLeft
                : Alignment.centerRight;
            return AnimatedSwitcher(
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              layoutBuilder: (current, previous) =>
                  Stack(alignment: at, children: [...previous, ?current]),
              child: Text(
                text,
                key: ValueKey(text),
                maxLines: 1,
                softWrap: false,
                textAlign: align,
                style: base,
              ),
            );
          }

          final hasBill = row.isBill;
          // A bill sits on its own line, anchored to its side, so it may use
          // up to 70% of the row. With bills on both sides, each takes a half.
          final homeBill = hasBill && homeExact;
          final foreignBill = hasBill && !homeExact;
          final bothBills = homeBill && foreignBill;
          final billW = bothBills
              ? ((box.maxWidth - 8) / 2).clamp(60.0, 400.0)
              : (box.maxWidth * 0.7).clamp(60.0, 400.0);
          Widget chip(CurrencyInfo c, int amount) => Glint(
            idleEvery: const Duration(seconds: 7),
            child: BillChip(currency: c, value: amount, width: billW),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bothBills)
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: chip(home, row.homeAmount),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: chip(foreign, row.foreignAmount),
                      ),
                    ),
                  ],
                )
              else if (homeBill)
                Align(
                  alignment: Alignment.centerLeft,
                  child: chip(home, row.homeAmount),
                )
              else if (foreignBill)
                Align(
                  alignment: Alignment.centerRight,
                  child: chip(foreign, row.foreignAmount),
                ),
              if (hasBill) const SizedBox(height: edge),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          right: _HomeScreenState._colGap,
                        ),
                        child: SizedBox(
                          key: const Key('num-left'),
                          width: layout.leftWidth,
                          child: number(homeText, homeStyle, TextAlign.right),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    key: const Key('row-symbol'),
                    width: _HomeScreenState._centreWidth,
                    child: Glint(
                      trigger: glintKey,
                      onAppear: false,
                      strength: 0.7,
                      child: Text(
                        row.isExact ? '=' : '≈',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: layout.size,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: _HomeScreenState._colGap,
                        ),
                        child: SizedBox(
                          key: const Key('num-right'),
                          width: layout.rightWidth,
                          child: number(
                            foreignText,
                            foreignStyle,
                            TextAlign.right,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A small note about the maker's other project: compact (one line) near the
/// top and middle of the list, a full card at the very end.
class _StrayCatsCard extends StatelessWidget {
  const _StrayCatsCard({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final logo = Image.asset(
      'assets/brand/straycats-logo.png',
      height: compact ? 48 : 108,
      semanticLabel: 'Stray Cats logo',
    );
    const name = Text(
      Strings.adName,
      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    );
    return Padding(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 6)
          : const EdgeInsets.fromLTRB(16, 24, 16, 24),
      child: Material(
        color: scheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => launchUrl(
            Uri.parse(Strings.adUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Padding(
            padding: compact
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                : const EdgeInsets.all(16),
            child: compact
                ? Row(
                    children: [
                      logo,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            name,
                            Text(
                              Strings.adTagline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Text(
                        Strings.adMaker,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                      const SizedBox(height: 8),
                      logo,
                      const SizedBox(height: 8),
                      name,
                      const SizedBox(height: 4),
                      const Text(
                        Strings.adTagline,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Two small feedback buttons over "Cambio 0.1.0 (1)": the app version, small
/// and muted at the very bottom. The buttons open a prefilled GitHub issue form
/// in the browser.
class _VersionLabel extends StatelessWidget {
  const _VersionLabel({
    required this.home,
    required this.foreign,
    required this.rateDate,
  });

  final String home;
  final String foreign;
  final String? rateDate;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snap) {
        final info = snap.data;
        if (info == null) return const SizedBox(height: 40);
        String environmentFor(PackageInfo info) => feedbackEnvironment(
          version: info.version,
          build: info.buildNumber,
          platform: Platform.operatingSystem,
          osVersion: Platform.operatingSystemVersion,
          home: home,
          foreign: foreign,
          rateDate: rateDate,
        );
        void open(FeedbackKind kind) => launchUrl(
          feedbackUri(kind, environmentFor(info)),
          mode: LaunchMode.externalApplication,
        );
        Future<void> email() async {
          final messenger = ScaffoldMessenger.of(context);
          final uri = feedbackMailto(
            Strings.feedbackEmail,
            Strings.feedbackSubject,
            environmentFor(info),
          );
          var ok = false;
          try {
            ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
          } catch (_) {}
          if (ok) return;
          messenger.showSnackBar(
            SnackBar(
              content: const Text(Strings.noMailApp),
              action: SnackBarAction(
                label: Strings.copy,
                onPressed: () => Clipboard.setData(
                  const ClipboardData(text: Strings.feedbackEmail),
                ),
              ),
            ),
          );
        }

        final scheme = Theme.of(context).colorScheme;
        final small = Theme.of(context).textTheme.bodySmall;
        return Padding(
          // Room below for the calculator button, so it covers nothing here.
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    key: const Key('report-problem'),
                    onPressed: () => open(FeedbackKind.bug),
                    child: const Text(Strings.reportProblem),
                  ),
                  TextButton(
                    key: const Key('suggest-idea'),
                    onPressed: () => open(FeedbackKind.idea),
                    child: const Text(Strings.suggestIdea),
                  ),
                  TextButton(
                    key: const Key('email-developer'),
                    onPressed: email,
                    child: const Text(Strings.emailDeveloper),
                  ),
                ],
              ),
              Text(
                'Cambio ${info.version} (${info.buildNumber})',
                key: const Key('app-version'),
                textAlign: TextAlign.center,
                style: small?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }
}
