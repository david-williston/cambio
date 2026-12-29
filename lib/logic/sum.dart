import 'package:intl/intl.dart';

/// A sum typed on the calculator, such as 250+120×2: whole amounts joined by
/// [operators]. Immutable; every key press returns a new one.
class Sum {
  const Sum([this.text = '']) : _source = null;

  const Sum._solved(this.text, Sum this._source);

  /// A finished amount, as if it had been typed. Zero is an empty sum.
  factory Sum.of(int amount) => amount == 0 ? empty : Sum('$amount');

  /// An exact amount carried over from the other currency, shown with
  /// [decimals] but kept in full.
  factory Sum.exactly(double amount, {required int decimals}) =>
      Sum(amount.toStringAsFixed(10)).solve(decimals: decimals);

  static const empty = Sum();

  /// "−" here is the minus key (U+2212); a plain "-" only ever starts the
  /// text, as the sign of a negative result.
  static const operators = '+−×÷';

  static const maxDigits = 12;
  static const maxValue = 999999999999;

  /// Longest text that still takes another operator, so a sum stays readable.
  static const _maxLength = 28;

  final String text;

  /// What was worked out to get here, right after "≈" or "=": the next digit
  /// starts a new amount, and the other key can work it out again its own way.
  final Sum? _source;

  bool get isEmpty => text.isEmpty;

  /// True when there is something to work out.
  bool get hasOperator => text.split('').any(operators.contains);

  bool get _endsInOperator =>
      text.isNotEmpty && operators.contains(text[text.length - 1]);

  /// The number being typed: what follows the last operator.
  String get _last => text.split(RegExp('[$operators]')).last;

  /// Leading zeros are ignored, so nothing is ever divided by zero.
  Sum digit(int d) {
    if (_source != null) return empty.digit(d);
    final last = _last;
    if (last.isEmpty && d == 0) return this;
    if (last == '0') {
      return Sum(text.substring(0, text.length - 1)).digit(d);
    }
    if (last.length >= maxDigits) return this;
    if (last.contains('.') && last.split('.').last.length >= 2) return this;
    return Sum('$text$d');
  }

  /// Adds an operator, or replaces the one just typed.
  Sum withOperator(String op) {
    if (isEmpty) return this;
    if (_endsInOperator) return Sum(text.substring(0, text.length - 1) + op);
    if (text.length >= _maxLength) return this;
    return Sum(text + op);
  }

  Sum backspace() {
    if (text.length < 2) return empty;
    var cut = text.substring(0, text.length - 1);
    if (cut.endsWith('.')) cut = cut.substring(0, cut.length - 1);
    return cut == '-' ? empty : Sum(cut);
  }

  /// The "≈" and "=" keys: the sum becomes its result, rounded to a whole
  /// amount or to [decimals].
  Sum solve({int decimals = 0}) {
    final from = _source ?? this;
    final v = from.total;
    if (v == null || !(from.hasOperator || from.text.contains('.'))) {
      return this;
    }
    var result = v.toStringAsFixed(decimals);
    // 20 and not 20.00, and never -0.
    final whole = v.round();
    if (double.parse(result) == whole) result = '$whole';
    return Sum._solved(result, from);
  }

  /// The [total] as a whole amount.
  int? get value => total?.round();

  /// The result, × and ÷ before + and −. Null when empty or too big to show. A
  /// trailing operator is ignored.
  double? get total {
    if (_source case final source?) return source.total;
    final t = _endsInOperator ? text.substring(0, text.length - 1) : text;
    if (t.isEmpty) return null;
    final numbers = [
      for (final n in t.split(RegExp('[$operators]'))) double.parse(n),
    ];
    final ops = t.split('').where(operators.contains).toList();
    var total = 0.0;
    var term = numbers.first;
    for (var i = 0; i < ops.length; i++) {
      final n = numbers[i + 1];
      switch (ops[i]) {
        case '×':
          term *= n;
        case '÷':
          term /= n;
        case '+':
          total += term;
          term = n;
        case '−':
          total += term;
          term = -n;
      }
    }
    total += term;
    return total.abs() > maxValue ? null : total;
  }

  /// "1,250 + 120 × 2"
  String format(NumberFormat fmt) => text
      .splitMapJoin(
        RegExp('[$operators]'),
        onMatch: (m) => ' ${m[0]} ',
        onNonMatch: (n) => n.isEmpty ? '' : _formatOne(n, fmt),
      )
      .trimRight();

  static String _formatOne(String n, NumberFormat fmt) {
    final point = n.indexOf('.');
    if (point < 0) return fmt.format(int.parse(n));
    return NumberFormat.decimalPatternDigits(
      locale: fmt.locale,
      decimalDigits: n.length - point - 1,
    ).format(double.parse(n));
  }
}
