import 'package:cambio/ui/number_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tap on back deletes one digit, long press clears', (
    tester,
  ) async {
    var backs = 0;
    var clears = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumberPad(
            onDigit: (_) {},
            onBackspace: () => backs++,
            onClear: () => clears++,
            onOperator: (_) {},
            exact: false,
            onEquals: (_) {},
          ),
        ),
      ),
    );
    final back = find.byIcon(Icons.backspace_outlined);
    await tester.tap(back);
    expect((backs, clears), (1, 0));
    await tester.longPress(back);
    expect((backs, clears), (1, 1));
  });

  testWidgets('000 enters three zeros, 00 two', (tester) async {
    final digits = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumberPad(
            onDigit: digits.add,
            onBackspace: () {},
            onClear: () {},
            onOperator: (_) {},
            exact: false,
            onEquals: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('000'));
    expect(digits, [0, 0, 0]);
    await tester.tap(find.text('00'));
    expect(digits, [0, 0, 0, 0, 0]);
  });

  testWidgets('C clears, and the math keys report themselves', (tester) async {
    final keys = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NumberPad(
            onDigit: (d) => keys.add('$d'),
            onBackspace: () {},
            onClear: () => keys.add('C'),
            onOperator: keys.add,
            exact: false,
            onEquals: (exact) => keys.add(exact ? '=' : '≈'),
          ),
        ),
      ),
    );
    // Back is right of 000, with C above it, then "≈", then "=".
    Offset at(Finder f) => tester.getCenter(f);
    final back = at(find.byIcon(Icons.backspace_outlined));
    expect(back.dy, moreOrLessEquals(at(find.text('000')).dy, epsilon: 1));
    expect(back.dx, greaterThan(at(find.text('000')).dx));
    expect(at(find.text('C')).dy, moreOrLessEquals(at(find.text('3')).dy));
    expect(at(find.text('≈')).dy, moreOrLessEquals(at(find.text('4')).dy));
    expect(at(find.text('=')).dy, moreOrLessEquals(at(find.text('7')).dy));
    expect(at(find.text('÷')).dy, at(find.text('+')).dy);

    for (final k in ['7', '÷', '×', '−', '+', '=', '≈', 'C']) {
      await tester.tap(find.text(k));
    }
    expect(keys, ['7', '÷', '×', '−', '+', '=', '≈', 'C']);
  });
}
