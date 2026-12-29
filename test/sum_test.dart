import 'package:cambio/logic/sum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

/// Types [keys] one at a time; "=" solves and "<" is backspace.
Sum type(String keys, [Sum from = Sum.empty]) =>
    keys.split('').fold(from, (s, k) {
      if (k == '=') return s.solve();
      if (k == '<') return s.backspace();
      if (Sum.operators.contains(k)) return s.withOperator(k);
      return s.digit(int.parse(k));
    });

void main() {
  test('adds, subtracts, multiplies and divides', () {
    expect(type('250+120').value, 370);
    expect(type('250−120').value, 130);
    expect(type('25×4').value, 100);
    expect(type('100÷4').value, 25);
  });

  test('× and ÷ go before + and −', () {
    expect(type('250+120×2').value, 490);
    expect(type('100−20÷4−5').value, 90);
    expect(type('2×3+4×5').value, 26);
  });

  test('rounds only the final result', () {
    expect(type('10÷4').value, 3);
    expect(type('10÷3×3').value, 10);
  });

  test('empty, unfinished and too big', () {
    expect(Sum.empty.value, isNull);
    expect(type('+').isEmpty, isTrue);
    expect(type('250+').value, 250);
    expect(type('999999999999×2').value, isNull);
    expect(type('999999999999×2=').text, '999999999999×2');
  });

  test('a second operator replaces the first', () {
    expect(type('8+×2').text, '8×2');
  });

  test('zeros never lead a number, so nothing is divided by zero', () {
    expect(type('005').text, '5');
    expect(type('8÷0').text, '8÷');
    expect(type('8÷05').text, '8÷5');
  });

  test('each number stops at 12 digits', () {
    expect(type('1234567890123').text, '123456789012');
    expect(type('1234567890123+1').text, '123456789012+1');
  });

  test('after =, a digit starts over and an operator carries on', () {
    expect(type('2+3=').text, '5');
    expect(type('2+3=7').text, '7');
    expect(type('2+3=×4').value, 20);
    expect(type('5−5=').text, '0');
    expect(type('5−5=+3').value, 3);
  });

  test('negative results keep working', () {
    final s = type('100−250=');
    expect(s.value, -150);
    expect(s.withOperator('+').digit(2).value, -148);
    expect(type('<<<', s).isEmpty, isTrue);
  });

  test('backspace removes one key', () {
    expect(type('25+<').text, '25');
    expect(type('2<').isEmpty, isTrue);
    expect(type('<').isEmpty, isTrue);
  });

  test('formats with spaces and thousands', () {
    final fmt = NumberFormat.decimalPattern('en');
    expect(type('1250+120×2').format(fmt), '1,250 + 120 × 2');
    expect(type('1250+').format(fmt), '1,250 +');
    expect(Sum.empty.format(fmt), '');
  });

  test('"=" keeps the cents, "≈" rounds, and each can redo the other', () {
    const sum = Sum('10÷4');
    final exact = sum.solve(decimals: 2);
    expect(exact.text, '2.50');
    expect(exact.solve().text, '3');
    expect(exact.solve().solve(decimals: 2).text, '2.50');
    expect(exact.digit(7).text, '7');
    // Whole answers stay plain, and a yen has no cents.
    expect(const Sum('10+5').solve(decimals: 2).text, '15');
    expect(const Sum('10÷3').solve(decimals: 0).text, '3');
    // The point goes with its last digit.
    expect(exact.backspace().backspace().text, '2');
    expect(exact.backspace().digit(5).digit(5).text, '2.55');
    expect(exact.withOperator('+').digit(1).total, 3.5);
    expect(exact.format(NumberFormat('#,##0', 'en')), '2.50');
  });

  test('an exact amount carried across keeps its full value', () {
    final s = Sum.exactly(26.4735, decimals: 2);
    expect(s.text, '26.47');
    expect(s.total, 26.4735);
    expect(s.solve().text, '26');
  });
}
