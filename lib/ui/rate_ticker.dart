import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/currencies.dart';
import '../data/rate_repository.dart';
import '../strings.dart';
import 'rate_status.dart';

/// A stock-ticker strip: every currency but [home], priced against 1 [home],
/// with the day change. Scrolls slowly and forever (one Ticker, no rebuilds
/// of anything outside this widget); a static scrollable row when the system
/// asks for reduced motion. Tapping an item calls [onSelect].
class RateTicker extends StatefulWidget {
  const RateTicker({
    super.key,
    required this.snapshot,
    required this.home,
    required this.foreign,
    required this.onSelect,
  });

  final RateSnapshot snapshot;
  final String home;
  final String foreign;
  final ValueChanged<CurrencyInfo> onSelect;

  /// Logical pixels per second.
  static const speed = 35.0;

  @override
  State<RateTicker> createState() => _RateTickerState();
}

class _RateTickerState extends State<RateTicker>
    with SingleTickerProviderStateMixin {
  final _controller = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  int _fingers = 0;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_fingers > 0 || !_controller.hasClients) return;
    final pos = _controller.position;
    // Not laid out yet (the first frame), or the user is dragging/flinging.
    if (!pos.hasContentDimensions || pos.isScrollingNotifier.value) return;
    _controller.jumpTo(pos.pixels + dt * RateTicker.speed);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _controller.dispose();
    super.dispose();
  }

  List<_Item> _items() {
    final s = widget.snapshot;
    final known = s.source != RateSource.bundled;
    return [
      for (final c in currencies.values)
        if (c.code != widget.home)
          _Item(
            c,
            formatRate(s.rate(widget.home, c.code)),
            known ? formatChange(s.changePct(widget.home, c.code)) : null,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _items();
    final scheme = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final height = scaler.scale(15) * 1.5 + 18 < 44
        ? 44.0
        : scaler.scale(15) * 1.5 + 18;
    final summary = Strings.tickerSummary(
      widget.home,
      items.map((i) => i.spoken).join('; '),
    );

    Widget tile(_Item i) => _TickerTile(
      item: i,
      selected: i.currency.code == widget.foreign,
      onTap: () => widget.onSelect(i.currency),
    );

    final Widget strip = _reduced
        ? SingleChildScrollView(
            key: const Key('ticker-static'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [for (final i in items) tile(i)]),
          )
        : ListView.builder(
            key: const Key('ticker-moving'),
            controller: _controller,
            scrollDirection: Axis.horizontal,
            itemBuilder: (_, n) => tile(items[n % items.length]),
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: summary,
          child: RepaintBoundary(
            child: Listener(
              onPointerDown: (_) => _fingers++,
              onPointerUp: (_) => _fingers = (_fingers - 1).clamp(0, 99),
              onPointerCancel: (_) => _fingers = (_fingers - 1).clamp(0, 99),
              child: SizedBox(height: height, child: strip),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            rateProvenance(widget.snapshot, DateTime.now()),
            key: const Key('ticker-source'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _Item {
  const _Item(this.currency, this.rate, this.change);
  final CurrencyInfo currency;
  final String rate;
  final ({String arrow, String text})? change;

  String get spoken => Strings.tickerItem(
    currency.code,
    rate,
    change == null
        ? Strings.unchanged
        : change!.arrow == '▲'
        ? Strings.up(change!.text)
        : Strings.down(change!.text),
  );
}

class _TickerTile extends StatelessWidget {
  const _TickerTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _Item item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final up = dark ? const Color(0xFF6FD39A) : const Color(0xFF1B7F4B);
    final down = dark ? const Color(0xFFD99A95) : const Color(0xFFA85A55);
    final c = item.change;
    final weight = selected ? FontWeight.w900 : FontWeight.w600;
    final base = TextStyle(
      fontSize: 15,
      fontWeight: weight,
      color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
    );
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: item.spoken,
      onTap: onTap,
      child: GestureDetector(
        key: Key('tick-${item.currency.code}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text.rich(
              TextSpan(
                style: base,
                children: [
                  TextSpan(
                    text: '${item.currency.flag} ${item.currency.code} ',
                  ),
                  TextSpan(text: item.rate),
                  const TextSpan(text: ' '),
                  if (c == null)
                    TextSpan(
                      text: '—',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    )
                  else
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: _Pulse(
                        child: Text(
                          '${c.arrow}${c.text}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: weight,
                            color: c.arrow == '▲' ? up : down,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ),
      ),
    );
  }
}

/// One gentle swell when it first appears (a tile is built as it scrolls
/// on screen); never repeats, and not at all under reduced motion.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final Animation<double> _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 1),
  ]).chain(CurveTween(curve: Curves.easeInOut)).animate(_c);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && !_c.isCompleted) {
      if (_c.status == AnimationStatus.dismissed) _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}
