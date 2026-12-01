import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/currencies.dart';
import '../logic/rows.dart';
import '../strings.dart';
import 'bill_chip.dart';
import 'number_pad.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  CurrencyInfo home = cad;
  CurrencyInfo foreign = jpy;

  /// Calculator: which currency the typed digits are in, and the digits.
  String active = 'CAD';
  String digits = '';
  bool padOpen = false;

  static const _maxDigits = 12;
  static const _maxValue = 999999999999;

  double get rate => rateFor(home.code, foreign.code);

  void _swap() => setState(() {
    final t = home;
    home = foreign;
    foreign = t;
  });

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
            Expanded(child: Text(home.code, style: _head)),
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
                  icon: const Icon(Icons.swap_horiz),
                ),
              ),
            ),
            Expanded(
              child: Text(foreign.code, style: _head, textAlign: TextAlign.end),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (_, i) => _RowTile(
                row: rows[i],
                home: home,
                foreign: foreign,
                fmt: fmt,
              ),
            ),
          ),
          _calculator(fmt),
        ],
      ),
    );
  }

  static const _centreWidth = 72.0;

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
                    convertWhole(amount, rateFor(other.code, c.code)),
                  ));
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() {
            if (active != c.code) {
              // Carry the shown value across so switching fields feels natural.
              if (amount != null) {
                final v = convertWhole(amount, rateFor(active, c.code));
                digits = v <= 0 ? '' : '${v < _maxValue ? v : _maxValue}';
              }
              active = c.code;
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
                Text(
                  c.symbol,
                  style: TextStyle(
                    fontSize: 26,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: text.isEmpty
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            Strings.enterAmount,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 18,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            text,
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                ),
                if (text.isNotEmpty)
                  Text(
                    c.code,
                    style: TextStyle(
                      fontSize: 16,
                      color: scheme.onSurfaceVariant,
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
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
  });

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
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          )
        : TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: dim);

    String label(CurrencyInfo c, int amount) =>
        '${c.symbol}${fmt.format(amount)}';

    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 18),
      child: LayoutBuilder(
        builder: (context, box) {
          final sideWidth = (box.maxWidth - _HomeScreenState._centreWidth) / 2;
          final textDir = Directionality.of(context);
          final scaler = MediaQuery.textScalerOf(context);

          // Shrink the font (not a FittedBox) so baselines stay aligned; one
          // factor for both sides keeps the two numbers the same size.
          double widthOf(String text, TextStyle style) {
            final tp = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: textDir,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final w = tp.width;
            tp.dispose();
            return w;
          }

          final homeText = label(home, row.homeAmount);
          final foreignText = label(foreign, row.foreignAmount);
          final homeStyle = styleFor(homeExact);
          final foreignStyle = styleFor(!homeExact);
          final widest = [
            widthOf(homeText, homeStyle),
            widthOf(foreignText, foreignStyle),
          ].reduce((a, b) => a > b ? a : b);
          final scale = widest > sideWidth ? sideWidth / widest * 0.98 : 1.0;

          Text number(String text, TextStyle base, TextAlign align) => Text(
            text,
            maxLines: 1,
            softWrap: false,
            textAlign: align,
            style: base.copyWith(fontSize: base.fontSize! * scale),
          );

          final hasBill = row.isBill;
          // A bill sits on its own line, anchored to its side, so it may use
          // up to 70% of the row. With bills on both sides, each takes a half.
          final homeBill = hasBill && homeExact;
          final foreignBill = hasBill && !homeExact;
          final bothBills = homeBill && foreignBill;
          final billW = bothBills
              ? ((box.maxWidth - 8) / 2).clamp(60.0, 400.0)
              : (box.maxWidth * 0.7).clamp(60.0, 400.0);
          Widget chip(CurrencyInfo c, int amount) =>
              BillChip(currency: c, value: amount, width: billW);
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
                  Expanded(child: number(homeText, homeStyle, TextAlign.left)),
                  SizedBox(
                    width: _HomeScreenState._centreWidth,
                    child: Text(
                      row.isExact ? '=' : '≈',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: number(foreignText, foreignStyle, TextAlign.right),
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
