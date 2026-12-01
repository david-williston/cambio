import 'package:cambio/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows both currencies and swaps', (tester) async {
    await tester.pumpWidget(const CambioApp());
    expect(find.text('CAD'), findsWidgets);
    expect(find.text('JPY'), findsWidgets);
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    expect(find.text('JPY'), findsWidgets);
  });

  testWidgets('calculator converts live', (tester) async {
    await tester.pumpWidget(const CambioApp());
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.tap(find.text('5'));
    await tester.pump();
    expect(find.text('2,750'), findsOneWidget);
  });

  testWidgets('no overflow at text scale 1.3', (tester) async {
    tester.view.physicalSize = const Size(412 * 2.625, 915 * 2.625);
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(412, 915),
          textScaler: TextScaler.linear(1.3),
        ),
        child: const CambioApp(),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.text('9'));
    }
    await tester.pump();
    expect(tester.takeException(), isNull);
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 12; i++) {
      await tester.drag(list, const Offset(0, -400));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
}
