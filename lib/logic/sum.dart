import 'package:intl/intl.dart';

/// A sum typed on the calculator, such as 250+120×2: whole amounts joined by
/// [operators]. Immutable; every key press returns a new one.
class Sum {
  const Sum([this.text = '', this._solved = false]);

  /// A finished amount, as if it had been typed. Zero is an empty sum.
  factory Sum.of(int amount) => amount == 0 ? empty : Sum('$amount');

  static const empty = Sum();

  /// "−" here is the minus key (U+2212); a plain "-" only ever starts the
  /// text, as the sign of a negative result.
  static const operators = '+−×÷';

  static const maxDigits = 12;
  static const maxValue = 999999999999;

  /// Longest text that still takes another operator, so a sum stays readable.
  static const _maxLength = 28;

  final String text;

  /// True right after "=": the next digit starts a new amount.
  final bool _solved;

  bool get isEmpty => text.isEmpty;

  /// True when there is something to work out.
  bool get hasOperator => text.split('').any(operators.contains);

  bool get _endsInOperator =>
      text.isNotEmpty && operators.contains(text[text.length - 1]);

  /// The number being typed: what follows the last operator.
  String get _last => text.split(RegExp('[$operators]')).last;

  /// Leading zeros are ignored, so nothing is ever divided by zero.
  Sum digit(int d) {
    if (_solved) return empty.digit(d);
    final last = _last;
    if (last.isEmpty && d == 0) return this;
    if (last == '0') {
      return Sum(text.substring(0, text.length - 1)).digit(d);
    }
    if (last.length >= maxDigits) return this;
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
    final cut = text.substring(0, text.length - 1);
    return cut == '-' ? empty : Sum(cut);
  }

  /// The "=" key: the sum becomes its result.
  Sum solve() {
    final v = value;
    if (v == null || !hasOperator) return this;
    return Sum('$v', true);
  }

  /// The result, × and ÷ before + and −, rounded to a whole amount at the end.
  /// Null when empty or too big to show. A trailing operator is ignored.
  int? get value {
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
    return total.abs() > maxValue ? null : total.round();
  }

  /// "1,250 + 120 × 2"
  String format(NumberFormat fmt) => text
      .splitMapJoin(
        RegExp('[$operators]'),
        onMatch: (m) => ' ${m[0]} ',
        onNonMatch: (n) => n.isEmpty ? '' : fmt.format(int.parse(n)),
      )
      .trimRight();
}
