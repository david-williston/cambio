import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/currencies.dart';
import '../logic/currency_choice.dart';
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

  /// Calculator: which currency the typed digits are in, and the digits.
  bool activeHome = true;
  String digits = '';
  bool padOpen = false;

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
    CurrencyChoice.load().then((pair) {
      if (!mounted) return;
      setState(() {
        home = pair.$1;
        foreign = pair.$2;
      });
    });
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
    );
    if (!mounted || c == null || c.code == current.code) return;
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
    return Scaffold(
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
                itemCount: rows.length + 3,
                itemBuilder: (_, i) {
                  final mid = rows.length ~/ 2;
                  if (i == 0 || i == mid + 1) {
                    return const _StrayCatsCard(compact: true);
                  }
                  if (i == rows.length + 2) return const _StrayCatsCard();
                  final n = i <= mid ? i - 1 : i - 2;
                  return ColoredBox(
                    // Ledger bands: every other row (bill and numbers
                    // together) gets a faint full-width tint.
                    color: n.isOdd
                        ? Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.05)
                        : Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _RowTile(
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
          _calculator(fmt),
        ],
      ),
    );
  }

  static const _centreWidth = 72.0;

  /// Row numbers: as big as the widest everyday row (CAD to JPY) allows on a
  /// 412dp phone; wider ones (COP) shrink a little, per row.
  static const _rowSize = 44.0;

  static const _head = TextStyle(fontSize: 30, fontWeight: FontWeight.w900);

  Widget _calculator(NumberFormat fmt) {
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
      return Expanded(
        child: GestureDetector(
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isActive && padOpen
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive && padOpen
                    ? scheme.primary
                    : Colors.transparent,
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
                            style: const TextStyle(
                              fontSize: 32,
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
              Row(
                children: [
                  field(home),
                  const SizedBox(width: 8),
                  field(foreign),
                  if (padOpen)
                    IconButton(
                      tooltip: Strings.hidePad,
                      onPressed: () => setState(() => padOpen = false),
                      icon: const Icon(Icons.keyboard_arrow_down),
                    ),
                ],
              ),
              if (padOpen) ...[
                const SizedBox(height: 6),
                NumberPad(
                  onDigit: _digit,
                  onBackspace: _backspace,
                  onNext: () => setState(() => padOpen = false),
                  nextLabel: Strings.done,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
  });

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

    TextStyle styleFor(bool exact) => exact
        ? TextStyle(
            fontSize: _HomeScreenState._rowSize,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: scheme.onSurface,
          )
        : TextStyle(
            fontSize: _HomeScreenState._rowSize,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: dim,
          );

    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 18),
      child: LayoutBuilder(
        builder: (context, box) {
          // Numbers keep a gap from the centre symbol, accounting-style.
          const gap = 20.0;
          final sideWidth =
              (box.maxWidth - _HomeScreenState._centreWidth) / 2 - gap;
          final textDir = Directionality.of(context);
          final scaler = MediaQuery.textScalerOf(context);

          // Shrink the font (not a FittedBox) so baselines stay aligned; one
          // factor for both sides keeps the two numbers the same size.
          double widthOf(String text, TextStyle style) {
            final tp = TextPainter(
              text: TextSpan(
                text: text,
                // Measure in the real font (Nunito), not the fallback.
                style: DefaultTextStyle.of(context).style.merge(style),
              ),
              textDirection: textDir,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final w = tp.width;
            tp.dispose();
            return w;
          }

          final homeText = fmt.format(row.homeAmount);
          final foreignText = fmt.format(row.foreignAmount);
          final homeStyle = styleFor(homeExact);
          final foreignStyle = styleFor(!homeExact);
          final widest = [
            widthOf(homeText, homeStyle),
            widthOf(foreignText, foreignStyle),
          ].reduce((a, b) => a > b ? a : b);
          final scale = widest > sideWidth ? sideWidth / widest * 0.98 : 1.0;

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
                style: base.copyWith(fontSize: base.fontSize! * scale),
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: gap),
                      child: number(homeText, homeStyle, TextAlign.right),
                    ),
                  ),
                  SizedBox(
                    width: _HomeScreenState._centreWidth,
                    child: Glint(
                      trigger: glintKey,
                      onAppear: false,
                      strength: 0.7,
                      child: Text(
                        row.isExact ? '=' : '≈',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: _HomeScreenState._rowSize,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: gap),
                      child: number(
                        foreignText,
                        foreignStyle,
                        TextAlign.right,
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
