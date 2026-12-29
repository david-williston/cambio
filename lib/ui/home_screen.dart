import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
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
import '../logic/sum.dart';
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

  /// Calculator: which currency the typed sum is in, and the sum.
  bool activeHome = true;
  Sum sum = Sum.empty;
  bool padOpen = false;

  /// How long the calculator takes to float up while the list fades away.
  static const _padSlide = Duration(milliseconds: 320);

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
    _exactTimer?.cancel();
    super.dispose();
  }

  void _onRates() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _rates.refresh();
  }

  /// The row showing its exact amount, if any. The pair and rate are part of
  /// it, so a change of either puts the row back.
  Object? _exactRow;
  Timer? _exactTimer;
  static const _exactFor = Duration(seconds: 5);

  Object _rowId(PriceRow r) =>
      (home.code, foreign.code, rate, r.homeAmount, r.foreignAmount);

  /// A tap on a "≈" row shows the exact amount for a moment; another tap puts
  /// it back at once.
  void _toggleExact(PriceRow row) {
    _exactTimer?.cancel();
    final id = _rowId(row);
    setState(() => _exactRow = _exactRow == id ? null : id);
    // With a screen reader, it stays until the next tap.
    if (_exactRow == null || MediaQuery.accessibleNavigationOf(context)) return;
    _exactTimer = Timer(_exactFor, () => setState(() => _exactRow = null));
  }

  double _swapTurns = 0;

  void _swap() {
    setState(() {
      _swapTurns += 0.5;
      final h = home;
      home = foreign;
      foreign = h;
      // The typed sum stays with their currency, which changed sides.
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
      // A sum typed in the old currency would mislead: start clean.
      sum = Sum.empty;
    });
    CurrencyChoice.save(home, foreign);
  }

  /// A ticker tap: same as choosing it in the foreign picker.
  void _selectForeign(CurrencyInfo c) {
    if (c.code == foreign.code || c.code == home.code) return;
    _remember(c);
    setState(() {
      foreign = c;
      sum = Sum.empty;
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

  /// Makes [toHome]'s side the one being typed in. The amount carries across
  /// converted, so switching feels natural.
  void _activate({required bool toHome}) {
    if (activeHome == toHome) return;
    final v = sum.value;
    final from = active;
    activeHome = toHome;
    sum = v == null
        ? Sum.empty
        : Sum.of(
            convertWhole(
              v,
              _rateFor(from, active),
            ).clamp(-Sum.maxValue, Sum.maxValue),
          );
  }

  void _closePad() => setState(() => padOpen = false);

  static const _typedOperators = {
    '+': '+',
    '-': '−',
    '*': '×',
    'x': '×',
    '/': '÷',
  };

  /// A real keyboard types on the open calculator: digits, + - * /, Enter or
  /// "=", Backspace, Delete to clear and Escape to close.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (!padOpen ||
        event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final typed = event.character?.toLowerCase();
    final digit = typed == null || typed.length != 1
        ? null
        : int.tryParse(typed);
    final op = _typedOperators[typed];
    final key = event.logicalKey;
    if (digit != null) {
      setState(() => sum = sum.digit(digit));
    } else if (op != null) {
      setState(() => sum = sum.withOperator(op));
    } else if (typed == '=' ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      setState(() => sum = sum.solve());
    } else if (key == LogicalKeyboardKey.backspace) {
      setState(() => sum = sum.backspace());
    } else if (key == LogicalKeyboardKey.delete) {
      setState(() => sum = Sum.empty);
    } else if (key == LogicalKeyboardKey.escape) {
      _closePad();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final fmt = NumberFormat.decimalPattern(locale);
    final rows = buildRows(home: home, foreign: foreign, rate: rate);
    final numberSize = _sizeFor(context, rows, fmt, locale);
    final padSlide = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _padSlide;
    final scaffold = Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      // One button opens and closes the calculator, in the same spot.
      floatingActionButton: SizedBox.square(
        key: const Key('calculator-button'),
        dimension: _buttonSize,
        child: FloatingActionButton(
          heroTag: null,
          tooltip: padOpen ? Strings.done : Strings.openCalculator,
          // Solid and dark: it has to stand out over the pale list.
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          onPressed: padOpen
              ? _closePad
              // Opens on the right-hand (foreign) amount, the one you read
              // off price tags.
              : () => setState(() {
                  _activate(toHome: false);
                  padOpen = true;
                }),
          child: AnimatedSwitcher(
            duration: padSlide,
            transitionBuilder: (child, t) => ScaleTransition(
              scale: t,
              child: FadeTransition(opacity: t, child: child),
            ),
            child: Icon(
              padOpen ? Icons.check_rounded : Icons.calculate_outlined,
              key: ValueKey(padOpen),
              size: 44,
            ),
          ),
        ),
      ),
      appBar: AppBar(
        toolbarHeight: 76,
        // The list is out of sight: no scrolled tint above the calculator.
        scrolledUnderElevation: padOpen ? 0 : null,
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
      body: _body(
        padSlide,
        list: Column(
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
                  // end. Rows keep their own count.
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
                    final row = rows[n];
                    return _RowTile(
                      size: numberSize,
                      exactRate: _exactRow == _rowId(row) ? rate : null,
                      onTap: row.isExact ? null : () => _toggleExact(row),
                      glintKey: (home.code, foreign.code, rate),
                      row: row,
                      home: home,
                      foreign: foreign,
                      fmt: fmt,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        calculator: _calculator(fmt),
      ),
    );
    // The back gesture closes the calculator before it leaves the app.
    return PopScope(
      canPop: !padOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closePad();
      },
      child: Focus(autofocus: true, onKeyEvent: _onKey, child: scaffold),
    );
  }

  /// The ticker and list, with the calculator over them. Opening floats the
  /// calculator up from the bottom while the list fades away; closing runs the
  /// same motion backwards. The list keeps its place meanwhile.
  Widget _body(
    Duration duration, {
    required Widget list,
    required Widget calculator,
  }) => TweenAnimationBuilder<double>(
    tween: Tween(end: padOpen ? 1 : 0),
    duration: duration,
    curve: Curves.easeInOutCubic,
    builder: (_, t, _) => Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: t < 1,
          maintainState: true,
          child: IgnorePointer(
            ignoring: padOpen,
            child: Opacity(opacity: 1 - t, child: list),
          ),
        ),
        if (t > 0)
          FractionalTranslation(
            translation: Offset(0, 1 - t),
            child: calculator,
          ),
      ],
    ),
  );

  /// The calculator button's size, and its gap to the screen's bottom edge.
  static const _buttonSize = 80.0;
  static const _buttonGap = 16.0;

  static const _centreWidth = 72.0;

  /// Largest number size in the list. Prices and answers share it, and it
  /// shrinks for the whole list only when the widest number would not fit.
  static const _numberSize = 40.0;

  /// Largest amount size in the calculator's boxes.
  static const _calculatorSize = 40.0;

  Object? _sizeKey;
  double? _sizeCache;

  /// The number size for the whole list, measured once per
  /// pair / rate / text scale / width change (not per row, not per frame).
  double _sizeFor(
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
    if (_sizeKey == key && _sizeCache != null) return _sizeCache!;

    final textDir = Directionality.of(context);
    double widthOf(String text, double size) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          // Measure in the real font (Nunito), not the fallback.
          style: base.merge(numberStyle(size)),
        ),
        textDirection: textDir,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    // The largest size, up to [from], at which [widthAt] fits [room].
    double fit(double from, double room, double Function(double) widthAt) {
      var size = from;
      for (var i = 0; i < 8; i++) {
        final w = widthAt(size);
        if (w <= room) break;
        size = size * room / w * 0.995;
      }
      return size;
    }

    final size = fit(
      _numberSize,
      _Columns.side(width),
      (s) => [
        for (final r in rows) ...[
          // The price, or the value on the banknote, inside the note's edges.
          widthOf(
                r.isBill && r.exactSide == ExactSide.foreign
                    ? rowLabel(foreign, home, r.exact, fmt)
                    : rowLabel(home, foreign, r.homeAmount, fmt),
                s,
              ) +
              2 * BillChip.inset,
          if (_Answer.of(r, home, foreign, fmt) case (
            :final amount,
            :final code,
          ))
            widthOf(amount, s) +
                (code == null ? 0 : widthOf(' $code', s * _Answer.codeScale)),
        ],
      ].fold(0.0, math.max),
    );
    _sizeKey = key;
    return _sizeCache = size;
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

  /// Every price and answer in the list.
  static TextStyle numberStyle(double size) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    height: 1.1,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static const _head = TextStyle(fontSize: 30, fontWeight: FontWeight.w900);

  /// Fills the screen below the app bar: two amount boxes, then the keys.
  Widget _calculator(NumberFormat fmt) {
    final scheme = Theme.of(context).colorScheme;
    final total = sum.value;

    Widget field(CurrencyInfo c) {
      final isActive = active == c.code;
      final String text;
      if (sum.isEmpty) {
        text = '';
      } else if (isActive) {
        text = sum.format(fmt);
      } else if (total == null) {
        text = Strings.tooBig;
      } else {
        text = fmt.format(convertWhole(total, _rateFor(active, c.code)));
      }
      final small = TextStyle(
        fontSize: 16,
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      );
      return GestureDetector(
        key: Key(c.code == home.code ? 'amount-home' : 'amount-foreign'),
        onTap: () => setState(() => _activate(toHome: c.code == home.code)),
        child: Container(
          height: 88,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: isActive
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(c.code, style: small),
                  const SizedBox(width: 12),
                  // What the sum comes to so far, before "=" is pressed.
                  if (isActive && sum.hasOperator)
                    Expanded(
                      child: Text(
                        total == null
                            ? Strings.tooBig
                            : '= ${fmt.format(total)}',
                        key: const Key('sum-total'),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ),
                ],
              ),
              // A long amount or sum shrinks to stay inside its box.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: text.isEmpty
                      ? Text(
                          Strings.enterAmount,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 20,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        )
                      : Text(
                          text,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: _calculatorSize,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Room for the round button below the keys.
    final below =
        _buttonSize + 2 * _buttonGap + MediaQuery.paddingOf(context).bottom;
    return Material(
      key: const Key('calculator'),
      elevation: 8,
      color: scheme.surface,
      child: LayoutBuilder(
        // On a very short screen the keys keep a usable height and scroll.
        builder: (_, box) => SingleChildScrollView(
          child: SizedBox(
            height: box.maxHeight < 400 + below ? 400 + below : box.maxHeight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, below),
              child: Column(
                children: [
                  // One box per line, so big amounts (millions of dong) keep
                  // their full size.
                  field(home),
                  const SizedBox(height: 8),
                  field(foreign),
                  const SizedBox(height: 8),
                  Expanded(
                    child: NumberPad(
                      onDigit: (d) => setState(() => sum = sum.digit(d)),
                      onOperator: (op) =>
                          setState(() => sum = sum.withOperator(op)),
                      onEquals: () => setState(() => sum = sum.solve()),
                      onBackspace: () => setState(() => sum = sum.backspace()),
                      onClear: () => setState(() => sum = Sum.empty),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The three columns every line shares, card or not: the banknote or price, the
/// sign down the middle of the screen, and the answer.
abstract final class _Columns {
  /// From the screen's edge to a card, and from there to what is on it.
  static const margin = 12.0;
  static const padding = 12.0;
  static const border = 1.0;
  static const sign = 68.0;

  static double side(double screen) =>
      (screen - 2 * (margin + padding + border) - sign) / 2;
}

/// One line of the cheat sheet: a banknote on its own card, or a plain row for
/// a price in between.
class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.size,
    required this.exactRate,
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
    required this.onTap,
  });

  final double size;

  /// Today's rate while the row shows its exact amount, else null.
  final double? exactRate;
  final Object glintKey;
  final PriceRow row;
  final CurrencyInfo home;
  final CurrencyInfo foreign;
  final NumberFormat fmt;

  /// Null when the row is exact as it is.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final line = _line(context);
    if (onTap == null) return line;
    return Semantics(
      button: true,
      onTapHint: Strings.showExact,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const Key('rounded-row'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: line,
        ),
      ),
    );
  }

  Widget _line(BuildContext context) {
    if (row.isBill) {
      return _BillCard(
        size: size,
        exactRate: exactRate,
        glintKey: glintKey,
        row: row,
        home: home,
        foreign: foreign,
        fmt: fmt,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      // Lines up with what is on the cards.
      padding: const EdgeInsets.symmetric(
        horizontal: _Columns.margin + _Columns.padding + _Columns.border,
        vertical: 6,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Container(
            key: const Key('row-price'),
            width: _Columns.side(MediaQuery.sizeOf(context).width),
            // Ends where the values on the banknotes do.
            padding: const EdgeInsets.only(right: BillChip.inset),
            child: Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: _FadingNumber(
                _HomeScreenState.rowLabel(home, foreign, row.homeAmount, fmt),
                style: _HomeScreenState.numberStyle(size)
                    .copyWith(color: scheme.onSurface),
                align: TextAlign.right,
              ),
            ),
          ),
          Expanded(
            child: _Answer(
              size: size,
              exactRate: exactRate,
              glintKey: glintKey,
              row: row,
              home: home,
              foreign: foreign,
              fmt: fmt,
            ),
          ),
        ],
      ),
    );
  }
}

/// The sign and what a line's banknote or price is worth: the same size, weight
/// and left edge all the way down the list.
class _Answer extends StatelessWidget {
  const _Answer({
    required this.size,
    required this.exactRate,
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
  });

  final double size;
  final double? exactRate;

  /// Changes when the pair or the rate does: the answer shines.
  final Object glintKey;
  final PriceRow row;
  final CurrencyInfo home;
  final CurrencyInfo foreign;
  final NumberFormat fmt;

  static const _signSize = 46.0;
  static const _circle = 44.0;

  /// The size of the currency code beside a bare amount.
  static const codeScale = 0.45;

  /// A home banknote is worth so much foreign money, and a foreign one so much
  /// at home. Plain rows follow the header: home on the left, so the answer is
  /// foreign. It is rounded for feel, or to the cent given an [exactRate]. The code comes along only when both currencies use the same
  /// sign, and the amount is therefore bare.
  static ({String amount, String? code}) of(
    PriceRow row,
    CurrencyInfo home,
    CurrencyInfo foreign,
    NumberFormat fmt, {
    double? exactRate,
  }) {
    final inHome = row.isBill && row.exactSide == ExactSide.foreign;
    final c = inHome ? home : foreign;
    final other = inHome ? foreign : home;
    return (
      amount: exactRate == null
          ? _HomeScreenState.rowLabel(
              c,
              other,
              inHome ? row.homeAmount : row.foreignAmount,
              fmt,
            )
          // What the left side, as shown, comes to at today's rate.
          : (signFor(c, other) ?? '') +
                NumberFormat.decimalPatternDigits(
                  locale: fmt.locale,
                  decimalDigits: c.decimals,
                ).format(
                  inHome
                      ? row.foreignAmount / exactRate
                      : row.homeAmount * exactRate,
                ),
      code: signFor(c, other) == null ? c.code : null,
    );
  }

  /// [size], or less if an exact amount, with its cents, needs more room.
  double _fitted(BuildContext context, String amount, String? code) {
    final style = _HomeScreenState.numberStyle(size);
    final tp = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style.merge(style),
        children: [
          TextSpan(text: amount),
          if (code != null)
            TextSpan(
              text: ' $code',
              style: TextStyle(fontSize: size * codeScale),
            ),
        ],
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final room = _Columns.side(MediaQuery.sizeOf(context).width);
    final fitted = size * math.min(1, room / tp.width * 0.98);
    tp.dispose();
    return fitted;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (:amount, :code) = of(row, home, foreign, fmt, exactRate: exactRate);
    final rounded = !row.isExact && exactRate == null;
    final size = exactRate == null ? this.size : _fitted(context, amount, code);
    final style = _HomeScreenState.numberStyle(size)
        .copyWith(color: scheme.onSurface);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        SizedBox(
          key: const Key('row-sign'),
          width: _Columns.sign,
          // On the shared baseline a bigger sign rides high: bring it down to
          // the middle of the numbers.
          child: Transform.translate(
            offset: Offset(0, (_signSize - this.size) * 0.35),
            child: Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                // The circle marks a rounded amount: tap for the exact one.
                Positioned(
                  top: _signSize * 0.56 - _circle / 2,
                  child: AnimatedOpacity(
                    opacity: rounded ? 1 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 250),
                    child: Container(
                      width: _circle,
                      height: _circle,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                // Never scaled up past its column.
                MediaQuery.withNoTextScaling(
                  child: _FadingNumber(
                    rounded ? '≈' : '=',
                    align: TextAlign.center,
                    style: style.copyWith(
                      fontSize: _signSize,
                      fontWeight: FontWeight.w900,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: Glint(
              trigger: glintKey,
              onAppear: false,
              strength: 0.7,
              child: Row(
                key: const Key('answer'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: _FadingNumber(
                      amount,
                      style: style,
                      align: TextAlign.left,
                    ),
                  ),
                  if (code != null)
                    Text(
                      ' $code',
                      maxLines: 1,
                      style: style.copyWith(
                        fontSize: size * codeScale,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A number that cross-fades when it changes.
class _FadingNumber extends StatelessWidget {
  const _FadingNumber(this.text, {required this.style, required this.align});

  final String text;
  final TextStyle style;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 250),
    layoutBuilder: (current, previous) => Stack(
      alignment: switch (align) {
        TextAlign.right => Alignment.centerRight,
        TextAlign.center => Alignment.center,
        _ => Alignment.centerLeft,
      },
      children: [...previous, ?current],
    ),
    child: Text(
      text,
      key: ValueKey(text),
      maxLines: 1,
      softWrap: false,
      textAlign: align,
      style: style,
    ),
  );
}

/// A banknote on a white card: the note always on the left, what it is worth
/// always on the right, whichever currency it is.
class _BillCard extends StatelessWidget {
  const _BillCard({
    required this.size,
    required this.exactRate,
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
  });

  final double size;
  final double? exactRate;
  final Object glintKey;
  final PriceRow row;
  final CurrencyInfo home;
  final CurrencyInfo foreign;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final screen = MediaQuery.sizeOf(context).width;
    final (note, other) = row.exactSide == ExactSide.home
        ? (home, foreign)
        : (foreign, home);
    final captioned = signFor(note, other) == null;
    return Container(
      key: const Key('bill-card'),
      margin: const EdgeInsets.symmetric(
        horizontal: _Columns.margin,
        vertical: 8,
      ),
      padding: const EdgeInsets.all(_Columns.padding),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Glint(
            idleEvery: const Duration(seconds: 7),
            child: BillChip(
              currency: note,
              value: row.exact,
              width: _Columns.side(screen),
              label: _HomeScreenState.rowLabel(note, other, row.exact, fmt),
              labelStyle: _HomeScreenState.numberStyle(size),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  // The big sign makes the line sit low: without a caption
                  // below, lift it level with the value on the note.
                  offset: Offset(0, captioned ? 0 : size * 0.265 - 12.2),
                  child: _Answer(
                    size: size,
                    exactRate: exactRate,
                    glintKey: glintKey,
                    row: row,
                    home: home,
                    foreign: foreign,
                    fmt: fmt,
                  ),
                ),
                // The note says its own value, unless its sign can't tell
                // the two currencies apart.
                if (captioned)
                  Padding(
                    padding: const EdgeInsets.only(left: _Columns.sign),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${fmt.format(row.exact)} ${note.code}',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
          // A browser has no Platform; it only knows the kind of device.
          platform: kIsWeb ? 'web' : Platform.operatingSystem,
          osVersion: kIsWeb
              ? defaultTargetPlatform.name
              : Platform.operatingSystemVersion,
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
