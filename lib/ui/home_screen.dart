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
import '../data/update_check.dart';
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
  const HomeScreen({super.key, required this.rates, required this.updates});

  final UpdateCheck updates;

  final RateController rates;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  /// Left side (your money) and right side (the money you are looking at).
  CurrencyInfo home = cad;
  CurrencyInfo foreign = jpy;

  /// Codes used last, newest first: the top of the currency picker, and the
  /// ticker.
  List<String> _recent = const [];

  /// Calculator: which currency the typed sum is in, and the sum.
  bool activeHome = true;
  Sum sum = Sum.empty;

  /// Whether the calculator answers to the cent ("=") or rounded ("≈").
  bool _padExact = false;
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
    _checkVersion();
  }

  /// This app's version, and what is known about a newer one.
  String _version = '';
  UpdateState _update = UpdateState.idle;
  DateTime? _checked;
  Timer? _checkNote;

  Future<void> _checkVersion() async {
    final version = (await PackageInfo.fromPlatform()).version;
    if (!mounted) return;
    setState(() => _version = version);
    // In a browser, opening the page already gets the newest one.
    if (!kIsWeb) await _checkForUpdate();
  }

  /// Quietly on launch and once a day after that, or with [asked] by a press on
  /// the version, which always gets an answer.
  Future<void> _checkForUpdate({bool asked = false}) async {
    if (_version.isEmpty || _update == UpdateState.checking) return;
    _checkNote?.cancel();
    if (asked) setState(() => _update = UpdateState.checking);
    final newer = await widget.updates.isNewerThan(_version);
    if (!mounted) return;
    if (newer != null) _checked = DateTime.now();
    if (newer ?? false) {
      setState(() => _update = UpdateState.available);
    } else if (asked) {
      setState(
        () =>
            _update = newer == null ? UpdateState.failed : UpdateState.upToDate,
      );
      _checkNote = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _update = UpdateState.idle);
      });
    }
  }

  void _checkDaily() {
    if (kIsWeb || _update == UpdateState.available) return;
    final last = _checked;
    if (last == null || !DateUtils.isSameDay(last, DateTime.now())) {
      _checkForUpdate();
    }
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
    _checkNote?.cancel();
    _swapMotion.dispose();
    _scroll.dispose();
    _leaving?.scroll.dispose();
    super.dispose();
  }

  void _onRates() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _rates.refresh();
      _checkDaily();
    }
  }

  /// Whether rows show their exact amount, and the rows tapped to differ from
  /// that. Each is known by its pair and its source value, so it stays as it is
  /// through a swap or a new rate.
  bool _allExact = false;
  final _tapped = <Object>{};

  bool _showsExact(PriceRow r, CurrencyInfo home, CurrencyInfo foreign) =>
      _allExact != _tapped.contains(_rowId(r, home, foreign));

  Object _rowId(PriceRow r, CurrencyInfo home, CurrencyInfo foreign) {
    final (c, other) = r.exactSide == ExactSide.home
        ? (home, foreign)
        : (foreign, home);
    return (c.code, other.code, r.exact);
  }

  /// A tap on a "≈" row shows its exact amount until the next tap.
  void _toggleExact(PriceRow row) => setState(() {
    final id = _rowId(row, home, foreign);
    if (!_tapped.remove(id)) _tapped.add(id);
  });

  /// A long press on any row turns the whole list exact, or back to rounded:
  /// the opposite of what that row shows.
  void _toggleAllExact(PriceRow row) {
    HapticFeedback.mediumImpact();
    setState(() {
      // A row that is exact by nature goes by the rest of the list.
      _allExact = row.isExact ? !_allExact : !_showsExact(row, home, foreign);
      _tapped.clear();
    });
  }

  double _swapTurns = 0;

  /// Runs 0 to 1 on a swap: the codes, prices and banknotes start where they
  /// were and glide across to their new side.
  late final _swapMotion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 450),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(_forgetLeaving);
      });
  late final _swapCurve = CurvedAnimation(
    parent: _swapMotion,
    curve: Curves.easeInOutCubic,
  );

  /// How far each side still is towards the other one: 1 to 0.
  late final _arriving = ReverseAnimation(_swapCurve);

  /// The list as it was before the swap. It makes the same journey while it
  /// fades into the new one, as the prices in between can differ.
  ({
    CurrencyInfo home,
    CurrencyInfo foreign,
    double size,
    ScrollController scroll,
  })?
  _leaving;
  final _scroll = ScrollController();
  int _swaps = 0;

  void _forgetLeaving() {
    _leaving?.scroll.dispose();
    _leaving = null;
  }

  void _swap() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _swapMotion.value = 1;
    } else {
      final old = _leaving?.scroll;
      _leaving = (
        home: home,
        foreign: foreign,
        size: _sizeCache ?? _numberSize,
        scroll: ScrollController(
          initialScrollOffset: _scroll.hasClients ? _scroll.offset : 0,
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
      // Swapped again halfway: turn round from where everything is.
      _swapMotion.forward(from: 1 - _swapMotion.value);
    }
    setState(() {
      _swaps++;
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
  /// The side whose currency list is open: left, right or neither.
  bool? _picking;

  Future<void> _pick(BuildContext code, {required bool left}) async {
    final current = left ? home : foreign;
    final other = left ? foreign : home;
    setState(() => _picking = left);
    final c = await pickCurrency(
      context,
      anchor: code,
      left: left,
      title: left ? Strings.pickHome : Strings.pickForeign,
      current: current,
      other: other,
      recent: _recent.take(CurrencyChoice.maxRecent).toList(),
    );
    if (!mounted) return;
    setState(() => _picking = null);
    if (c == null || c.code == current.code) return;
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

  Widget _codeLabel(CurrencyInfo c, {required bool left}) => Builder(
    builder: (code) => InkWell(
      key: Key(left ? 'code-home' : 'code-foreign'),
      onTap: () => _pick(code, left: left),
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
                // Points up while its list is open below.
                AnimatedRotation(
                  turns: _picking == left ? 0.5 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more, size: 26),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// Makes [toHome]'s side the one being typed in. The amount carries across
  /// converted, so switching feels natural.
  void _activate({required bool toHome}) {
    if (activeHome == toHome) return;
    final from = active;
    final total = sum.total;
    activeHome = toHome;
    final rate = _rateFor(from, active);
    if (total == null) {
      sum = Sum.empty;
    } else if (_padExact) {
      sum = Sum.exactly(
        (total * rate).clamp(-Sum.maxValue, Sum.maxValue).toDouble(),
        decimals: _activeCurrency.decimals,
      );
    } else {
      sum = Sum.of(
        convertWhole(total.round(), rate).clamp(-Sum.maxValue, Sum.maxValue),
      );
    }
  }

  CurrencyInfo get _activeCurrency => activeHome ? home : foreign;

  /// The "=" and "≈" keys: finish the sum, and answer that way from now on.
  void _solve({required bool exact}) => setState(() {
    _padExact = exact;
    sum = sum.solve(decimals: exact ? _activeCurrency.decimals : 0);
  });

  void _closePad() => setState(() => padOpen = false);

  static const _typedOperators = {
    '+': '+',
    '-': '−',
    '*': '×',
    'x': '×',
    '/': '÷',
  };

  /// A real keyboard types on the open calculator: digits, + - * /, Enter,
  /// "=" or "~" (for "≈"), Backspace, Delete to clear and Escape to close.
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
    } else if (typed == '=') {
      _solve(exact: true);
    } else if (typed == '~') {
      _solve(exact: false);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _solve(exact: _padExact);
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
    // The two codes head the two columns, so nothing comes between them.
    final header = AppBar(
      primary: false,
      toolbarHeight: _headerHeight,
      // A thin line under the column heads, rather than a tint on scrolling.
      scrolledUnderElevation: 0,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: Border(
        bottom: BorderSide(
          color: padOpen
              ? Colors.transparent
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      centerTitle: true,
      // The codes pass behind the button when they change places.
      title: LayoutBuilder(
        builder: (_, box) => AnimatedBuilder(
          animation: _arriving,
          builder: (_, button) {
            Widget code(CurrencyInfo c, {required bool left}) => Align(
              alignment: Alignment(
                (left ? -1 : 1) * (1 - 2 * _arriving.value),
                0,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (box.maxWidth - _centreWidth) / 2,
                ),
                child: _codeLabel(c, left: left),
              ),
            );
            return Stack(
              alignment: Alignment.center,
              children: [
                code(home, left: true),
                code(foreign, left: false),
                button!,
              ],
            );
          },
          child: IconButton.filledTonal(
            tooltip: Strings.swap,
            onPressed: _swap,
            iconSize: 36,
            constraints: const BoxConstraints.tightFor(width: 64, height: 64),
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
    );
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
      body: _body(
        padSlide,
        ticker: RateTicker(
          snapshot: _rates.snapshot,
          shown: CurrencyChoice.forTicker(
            _recent,
            home: home.code,
            foreign: foreign.code,
          ),
          home: home.code,
          foreign: foreign.code,
          onSelect: _selectForeign,
        ),
        header: header,
        list: RefreshIndicator(
          onRefresh: () => _rates.refresh(force: true),
          child: Stack(
            fit: StackFit.expand,
            children: [
              FadeTransition(
                opacity: _swapCurve,
                child: _cheatSheet(
                  rows,
                  home,
                  foreign,
                  fmt,
                  size: numberSize,
                  cross: _arriving,
                  scroll: _scroll,
                ),
              ),
              if (_leaving case final old?)
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: FadeTransition(
                      opacity: _arriving,
                      child: _cheatSheet(
                        buildRows(
                          home: old.home,
                          foreign: old.foreign,
                          rate: _rateFor(old.home.code, old.foreign.code),
                        ),
                        old.home,
                        old.foreign,
                        fmt,
                        size: old.size,
                        cross: _swapCurve,
                        scroll: old.scroll,
                      ),
                    ),
                  ),
                ),
            ],
          ),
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

  /// The scrolling list of prices. [cross] is how far its two sides are
  /// towards each other's place.
  Widget _cheatSheet(
    List<PriceRow> rows,
    CurrencyInfo home,
    CurrencyInfo foreign,
    NumberFormat fmt, {
    required double size,
    required Animation<double> cross,
    required ScrollController scroll,
  }) {
    final rate = _rateFor(home.code, foreign.code);
    // The same either way round: a swap is motion enough without a shine.
    final [a, b] = [home.code, foreign.code]..sort();
    final glintKey = (a, b, _rateFor(a, b));
    return ListView.builder(
      key: ObjectKey(scroll),
      controller: scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      // Stray Cats cards: compact after the first prices and halfway
      // down the rest, full at the end. Rows keep their own count.
      itemCount: rows.length + 4,
      itemBuilder: (_, i) {
        final early = math.min(4, rows.length);
        final mid = (early + rows.length) ~/ 2;
        if (i == early || i == mid + 1) {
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
        final row = rows[i < early ? i : (i <= mid ? i - 1 : i - 2)];
        return _RowTile(
          // New after a swap, so its numbers glide and don't also fade.
          key: ValueKey((_swaps, i)),
          size: size,
          cross: cross,
          exactRate: !row.isExact && _showsExact(row, home, foreign)
              ? rate
              : null,
          onTap: row.isExact ? null : () => _toggleExact(row),
          onLongPress: () => _toggleAllExact(row),
          glintKey: glintKey,
          row: row,
          home: home,
          foreign: foreign,
          fmt: fmt,
        );
      },
    );
  }

  /// The app's name, the ticker, the codes, then the list with the calculator
  /// over it. Opening
  /// floats the calculator up from the bottom while the list fades away and the
  /// ticker folds up, so the codes slide to the top; closing runs the same
  /// motion backwards. The list keeps its place meanwhile.
  Widget _body(
    Duration duration, {
    required Widget ticker,
    required Widget header,
    required Widget list,
    required Widget calculator,
  }) {
    Widget fading(double t, Widget child) => Visibility(
      visible: t < 1,
      maintainState: true,
      child: IgnorePointer(
        ignoring: padOpen,
        child: Opacity(opacity: 1 - t, child: child),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Dark status bar icons on the pale screen, and the reverse.
      value:
          (Theme.of(context).brightness == Brightness.light
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: Colors.transparent),
      child: SafeArea(
        bottom: false,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: padOpen ? 1 : 0),
          duration: duration,
          curve: Curves.easeInOutCubic,
          builder: (_, t, _) => Column(
            children: [
              // Always there, the calculator included, so the name sticks.
              _Brand(
                version: _version,
                update: _update,
                onCheck: () => _checkForUpdate(asked: true),
              ),
              ClipRect(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  heightFactor: 1 - t,
                  child: fading(t, ticker),
                ),
              ),
              SizedBox(height: _headerHeight, child: header),
              Expanded(
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      fading(t, list),
                      if (t > 0)
                        FractionalTranslation(
                          translation: Offset(0, 1 - t),
                          child: calculator,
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

  static const _headerHeight = 76.0;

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
    final key = (
      home.code,
      foreign.code,
      rate,
      scaler,
      width,
      locale,
      base,
      _allExact,
    );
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
      _Columns.number(width),
      (s) => [
        for (final r in rows) ...[
          widthOf(rowLabel(home, foreign, r.homeAmount, fmt), s),
          widthOf(rowLabel(foreign, home, r.foreignAmount, fmt), s),
          // All exact: one size that fits the cents too.
          if (_allExact && !r.isExact)
            widthOf(_RowTile.exactLabel(r, home, foreign, rate, fmt), s),
        ],
      ].fold(0.0, math.max),
    );
    _sizeKey = key;
    return _sizeCache = size;
  }

  /// A row number with its sign ("¥1,000", "\$5", or bare "27"). The sign is
  /// part of the text, so it shares the number's size and weight and is
  /// measured with it. It can depend on [other], the currency across the row.
  static String rowLabel(
    CurrencyInfo c,
    CurrencyInfo other,
    int amount,
    NumberFormat fmt,
  ) => '${c.signBeside(other)}${fmt.format(amount)}';

  /// Every price and answer in the list.
  static TextStyle numberStyle(double size) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    height: 1.1,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static const _head = TextStyle(fontSize: 30, fontWeight: FontWeight.w900);

  /// An amount box on its way to the other's place, up or down.
  Widget _changing(Widget field, int way) => AnimatedBuilder(
    animation: _arriving,
    builder: (_, child) => Transform.translate(
      offset: Offset(0, way * _arriving.value * (88 + 8)),
      child: child,
    ),
    child: field,
  );

  /// Fills the screen below the app bar: two amount boxes, then the keys.
  Widget _calculator(NumberFormat fmt) {
    final scheme = Theme.of(context).colorScheme;
    final total = sum.total;

    /// To the cent with "=", whole with "≈".
    String answer(double v, CurrencyInfo c) => _padExact
        ? NumberFormat.decimalPatternDigits(
            locale: fmt.locale,
            decimalDigits: c.decimals,
          ).format(v)
        : fmt.format(v.round());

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
        text = answer(
          (_padExact ? total : total.roundToDouble()) *
              _rateFor(active, c.code),
          c,
        );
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
                            : '${_padExact || total == total.round() ? '=' : '≈'} '
                                  '${total == total.round() ? fmt.format(total) : answer(total, c)}',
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
                      : Row(
                          children: [
                            // The answer says whether it is exact.
                            if (!isActive && total != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text(
                                  _padExact ? '=' : '≈',
                                  key: const Key('answer-sign'),
                                  semanticsLabel: _padExact
                                      ? Strings.equals
                                      : Strings.roughly,
                                  style: TextStyle(
                                    fontSize: _calculatorSize,
                                    fontWeight: FontWeight.w900,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                            Text(
                              text,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: _calculatorSize,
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
                  _changing(field(home), 1),
                  const SizedBox(height: 8),
                  _changing(field(foreign), -1),
                  const SizedBox(height: 8),
                  Expanded(
                    child: NumberPad(
                      onDigit: (d) => setState(() => sum = sum.digit(d)),
                      onOperator: (op) =>
                          setState(() => sum = sum.withOperator(op)),
                      exact: _padExact,
                      onEquals: (exact) => _solve(exact: exact),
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

/// The three columns every line shares, card or not: home on the left and
/// foreign on the right, as in the app bar, with the sign down the middle.
abstract final class _Columns {
  /// From the screen's edge to a card, and from there to what is on it.
  static const margin = 12.0;
  static const padding = 12.0;
  static const border = 1.0;
  static const sign = 60.0;

  /// The width of a banknote.
  static double side(double screen) =>
      (screen - 2 * (margin + padding + border) - sign) / 2;

  /// The room for a number, on a banknote or not.
  static double number(double screen) => side(screen) - 2 * BillChip.inset;
}

/// One line of the cheat sheet: a price in between, or a banknote on a card, on
/// its own currency's side.
class _RowTile extends StatelessWidget {
  const _RowTile({
    super.key,
    required this.size,
    required this.cross,
    required this.exactRate,
    required this.glintKey,
    required this.row,
    required this.home,
    required this.foreign,
    required this.fmt,
    required this.onTap,
    required this.onLongPress,
  });

  final double size;

  /// 0 in place, 1 on the other side: moves during a swap.
  final Animation<double> cross;

  /// Today's rate while the row shows its exact amount, else null.
  final double? exactRate;

  /// Changes when the pair or the rate does: the converted side shines.
  final Object glintKey;
  final PriceRow row;
  final CurrencyInfo home;
  final CurrencyInfo foreign;
  final NumberFormat fmt;

  /// Null when the row is exact as it is.
  final VoidCallback? onTap;
  final VoidCallback onLongPress;

  /// The side that stays put when the exact amount shows: the banknote, or home
  /// in a plain row.
  static ExactSide _fixedSide(PriceRow row) =>
      row.isBill ? row.exactSide : ExactSide.home;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      onTapHint: onTap == null ? null : Strings.showExact,
      onLongPressHint: Strings.flipAll,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          key: Key(onTap == null ? 'exact-row' : 'rounded-row'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPress: onLongPress,
          child: _line(context),
        ),
      ),
    );
  }

  Widget _line(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final line = Row(
      children: [
        _side(context, ExactSide.home),
        _Sign(rounded: !row.isExact && exactRate == null, size: size),
        _side(context, ExactSide.foreign),
      ],
    );
    if (!row.isBill) {
      return Padding(
        // Lines up with what is on the cards.
        padding: const EdgeInsets.symmetric(
          horizontal: _Columns.margin + _Columns.padding + _Columns.border,
          vertical: 6,
        ),
        child: line,
      );
    }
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
      child: line,
    );
  }

  Widget _side(BuildContext context, ExactSide side) => AnimatedBuilder(
    animation: cross,
    builder: (context, _) {
      final way = side == ExactSide.home ? 1 : -1;
      final width = _Columns.side(MediaQuery.sizeOf(context).width);
      return Transform.translate(
        offset: Offset(way * cross.value * (width + _Columns.sign), 0),
        child: _content(context, side),
      );
    },
  );

  Widget _content(BuildContext context, ExactSide side) {
    final left = side == ExactSide.home;
    final c = left ? home : foreign;
    final width = _Columns.side(MediaQuery.sizeOf(context).width);
    // Every number sits by the sign, so each column has one straight edge.
    // It changes ends on the way across.
    final edge = Alignment((left ? 1 : -1) * (1 - 2 * cross.value), 0);
    final converted = side != _fixedSide(row);
    final label = _HomeScreenState.rowLabel(
      c,
      left ? foreign : home,
      left ? row.homeAmount : row.foreignAmount,
      fmt,
    );

    if (row.isBill && !converted) {
      return Glint(
        idleEvery: const Duration(seconds: 7),
        child: BillChip(
          currency: c,
          value: row.exact,
          width: width,
          label: label,
          labelStyle: _HomeScreenState.numberStyle(size),
          labelSide: edge,
        ),
      );
    }

    final rate = exactRate;
    final exact = converted && rate != null
        ? exactLabel(row, home, foreign, rate, fmt)
        : null;
    final number = _FadingNumber(
      exact ?? label,
      style: _HomeScreenState.numberStyle(
        exact == null ? size : _fitted(context, exact),
      ).copyWith(color: Theme.of(context).colorScheme.onSurface),
      align: left ? TextAlign.right : TextAlign.left,
    );
    return Container(
      key: Key(left ? 'number-left' : 'number-right'),
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: BillChip.inset),
      alignment: edge,
      child: converted
          ? Glint(
              trigger: glintKey,
              onAppear: false,
              strength: 0.7,
              child: number,
            )
          : number,
    );
  }

  /// What the fixed side comes to at today's [rate], to the cent.
  static String exactLabel(
    PriceRow row,
    CurrencyInfo home,
    CurrencyInfo foreign,
    double rate,
    NumberFormat fmt,
  ) {
    final toForeign = _fixedSide(row) == ExactSide.home;
    final c = toForeign ? foreign : home;
    final other = toForeign ? home : foreign;
    final amount = NumberFormat.decimalPatternDigits(
      locale: fmt.locale,
      decimalDigits: c.decimals,
    ).format(toForeign ? row.homeAmount * rate : row.foreignAmount / rate);
    return '${c.signBeside(other)}$amount';
  }

  /// [size], or less if an exact amount, with its cents, needs more room.
  double _fitted(BuildContext context, String amount) {
    final tp = TextPainter(
      text: TextSpan(
        text: amount,
        style: DefaultTextStyle.of(context).style
            .merge(_HomeScreenState.numberStyle(size)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final room = _Columns.number(MediaQuery.sizeOf(context).width);
    final fitted = size * math.min(1, room / tp.width * 0.98);
    tp.dispose();
    return fitted;
  }
}

/// "=", or "≈" in a circle for a rounded amount: tap for the exact one.
class _Sign extends StatelessWidget {
  const _Sign({required this.rounded, required this.size});

  final bool rounded;

  /// The size of the numbers beside it.
  final double size;

  static const _signSize = 46.0;
  static const _circle = 44.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: const Key('row-sign'),
      width: _Columns.sign,
      child: Transform.translate(
        // Digits sit a little above the middle of their line: level with them.
        offset: Offset(0, 1 - 0.085 * size),
        child: Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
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
                style: _HomeScreenState.numberStyle(
                  _signSize,
                ).copyWith(fontWeight: FontWeight.w900, color: scheme.primary),
              ),
            ),
          ],
        ),
      ),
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
    // Says why the card is there, between the prices or at the end.
    final maker = Text(
      Strings.adMaker,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface.withValues(alpha: 0.7),
      ),
    );
    return Padding(
      key: compact ? null : const Key('end-card'),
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
                            maker,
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
                      maker,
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

/// The logo and the name, with what it is underneath, over the left currency, and the version on its own over
/// the right one, on a button that checks for a newer one. A tap on the
/// name, or on "Update available", opens Cambio's website.
class _Brand extends StatelessWidget {
  const _Brand({
    required this.version,
    required this.update,
    required this.onCheck,
  });

  final String version;
  final UpdateState update;
  final VoidCallback onCheck;

  static const _height = 64.0;

  /// In line with the codes below.
  static const _edge = 20.0;

  /// Around the name, inside its tap area.
  static const _inset = 8.0;

  static void _openSite() => launchUrl(
    Uri.parse(Strings.siteUrl),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const Key('brand'),
    height: _height,
    child: Row(
      children: [
        const SizedBox(width: _edge - _inset),
        Semantics(
          link: true,
          header: true,
          onTapHint: Strings.openSite,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _openSite,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _inset,
                vertical: 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      'assets/brand/cambio-icon.png',
                      width: 44,
                      height: 44,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          Strings.appName,
                          style: _HomeScreenState._head.copyWith(
                            fontSize: 32,
                            height: 0.95,
                          ),
                        ),
                        // Sized to be as wide as the name.
                        Text(
                          Strings.tagline,
                          style: TextStyle(
                            fontSize: 13.4,
                            height: 1.1,
                            letterSpacing: -0.13,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: _edge),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: version.isEmpty ? null : _button(context),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _button(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final available = update == UpdateState.available;
    final text = switch (update) {
      UpdateState.idle => version,
      UpdateState.checking => Strings.checking,
      UpdateState.upToDate => Strings.upToDate,
      UpdateState.failed => Strings.checkFailed,
      UpdateState.available => Strings.updateAvailable,
    };
    return Semantics(
      liveRegion: update != UpdateState.idle,
      child: OutlinedButton(
        key: Key(available ? 'update' : 'brand-version'),
        onPressed: switch (update) {
          UpdateState.available => _openSite,
          // Still a button to the eye; a second press changes nothing.
          UpdateState.checking => () {},
          _ => onCheck,
        },
        style: OutlinedButton.styleFrom(
          foregroundColor: available
              ? scheme.onPrimary
              : scheme.onSurfaceVariant,
          backgroundColor: available ? scheme.primary : null,
          side: BorderSide(
            color: available ? scheme.primary : scheme.outlineVariant,
          ),
          padding: EdgeInsets.symmetric(horizontal: available ? 14 : 11),
          minimumSize: Size(0, available ? 40 : 32),
          textStyle: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 14,
            height: 1.1,
            fontWeight: available ? FontWeight.w800 : FontWeight.w700,
          ),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          semanticsLabel: switch (update) {
            UpdateState.idle => '$version. ${Strings.checkForUpdate}',
            _ => null,
          },
        ),
      ),
    );
  }
}
