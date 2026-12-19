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
            onNext: () {},
            nextLabel: 'Done',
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
            onNext: () {},
            nextLabel: 'Done',
          ),
        ),
      ),
    );
    await tester.tap(find.text('000'));
    expect(digits, [0, 0, 0]);
    await tester.tap(find.text('00'));
    expect(digits, [0, 0, 0, 0, 0]);
  });
}
