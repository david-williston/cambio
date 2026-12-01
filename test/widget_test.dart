import 'package:cambio/data/currencies.dart';
import 'package:cambio/data/rate_repository.dart';
import 'package:cambio/logic/currency_choice.dart';
import 'package:cambio/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Always offline: the app shows the bundled 110 rate.
CambioApp offlineApp() => CambioApp(
  repository: RateRepository(
    client: MockClient((_) async => throw http.ClientException('offline')),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows both currencies and swaps', (tester) async {
    await tester.pumpWidget(offlineApp());
    expect(find.text('CAD'), findsWidgets);
    expect(find.text('JPY'), findsWidgets);
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    expect(find.text('JPY'), findsWidgets);
  });

  testWidgets('calculator converts live', (tester) async {
    await tester.pumpWidget(offlineApp());
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.tap(find.text('5'));
    await tester.pump();
    expect(find.text('2,750'), findsOneWidget);
  });

  testWidgets('live rate rebuilds rows and the calculator', (tester) async {
    await tester.pumpWidget(
      CambioApp(
        repository: RateRepository(
          client: MockClient(
            (_) async => http.Response(
              '{"result":"success","base_code":"CAD","time_last_update_unix":1796000000,'
              '"rates":{"CAD":1,"USD":0.7,"MXN":10,"COP":2500,"BRL":4,"PEN":2.5,'
              '"EUR":0.6,"ETB":110,"JPY":100}}',
              200,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 CAD = 100.0 JPY'), findsOneWidget);
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.tap(find.text('5'));
    await tester.pump();
    expect(find.text('2,500'), findsOneWidget);
  });

  testWidgets(r'picker switches to MXN and shows CA$ / MX$', (tester) async {
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('code-foreign')));
    await tester.pumpAndSettle();
    for (final c in currencies.keys) {
      expect(find.byKey(Key('pick-$c')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('pick-MXN')));
    await tester.pumpAndSettle();
    expect(find.text('MXN'), findsWidgets);
    expect(find.textContaining(r'MX$'), findsWidgets);
    expect(find.textContaining(r'CA$'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(CurrencyChoice.homeKey), 'CAD');
    expect(prefs.getString(CurrencyChoice.foreignKey), 'MXN');
  });

  testWidgets('picking the other side\'s currency swaps', (tester) async {
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('code-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-JPY')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(CurrencyChoice.homeKey), 'JPY');
    expect(prefs.getString(CurrencyChoice.foreignKey), 'CAD');
    // The swap button swaps back, and is remembered too.
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pumpAndSettle();
    expect(prefs.getString(CurrencyChoice.homeKey), 'CAD');
    expect(prefs.getString(CurrencyChoice.foreignKey), 'JPY');
  });

  test('saved pair is loaded; bad or equal pairs fall back', () async {
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'EUR',
      CurrencyChoice.foreignKey: 'MXN',
    });
    final (h, f) = await CurrencyChoice.load();
    expect((h.code, f.code), ('EUR', 'MXN'));
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'JPY',
      CurrencyChoice.foreignKey: 'JPY',
    });
    final (h2, f2) = await CurrencyChoice.load();
    expect((h2.code, f2.code), ('CAD', 'JPY'));
  });

  for (final pair in [
    ('CAD', 'JPY'),
    ('CAD', 'MXN'),
    ('MXN', 'CAD'),
    ('CAD', 'EUR'),
    ('EUR', 'JPY'),
    ('CAD', 'COP'),
    ('COP', 'CAD'),
    ('COP', 'JPY'),
    ('ETB', 'COP'),
    ('USD', 'BRL'),
    ('PEN', 'CAD'),
  ]) {
    testWidgets('no overflow at text scale 1.3: ${pair.$1} to ${pair.$2}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        CurrencyChoice.homeKey: pair.$1,
        CurrencyChoice.foreignKey: pair.$2,
      });
      tester.view.physicalSize = const Size(412 * 2.625, 915 * 2.625);
      tester.view.devicePixelRatio = 2.625;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(offlineApp());
      await tester.pumpAndSettle();
      expect(find.text(pair.$2), findsWidgets);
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
}
