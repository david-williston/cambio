import 'dart:convert';
import 'dart:io';

import 'package:cambio/data/currencies.dart';
import 'package:cambio/data/rate_repository.dart';
import 'package:cambio/data/update_check.dart';
import 'package:cambio/logic/currency_choice.dart';
import 'package:cambio/main.dart';
import 'package:cambio/ui/bill_chip.dart';
import 'package:cambio/ui/glint.dart';
import 'package:cambio/ui/number_pad.dart';
import 'package:cambio/ui/phone_column.dart';
import 'package:cambio/ui/rate_ticker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Always offline: the app shows the bundled 110 rate.
CambioApp offlineApp({String? siteVersion}) => CambioApp(
  repository: RateRepository(
    client: MockClient((_) async => throw http.ClientException('offline')),
  ),
  // The version the website has; none is offline here too.
  updates: UpdateCheck(
    client: MockClient(
      (_) async => siteVersion == null
          ? throw http.ClientException('offline')
          : http.Response('{"version":"$siteVersion"}', 200),
    ),
  ),
);

/// A key on the number pad (bare row numbers can read the same).
Finder pad(String d) =>
    find.descendant(of: find.byType(NumberPad), matching: find.text(d));

void main() {
  // Load the real Nunito: the default test font (Ahem) draws every glyph 1em
  // wide, which makes numbers far wider than on a phone.
  setUpAll(() async {
    final bytes = File('assets/fonts/Nunito.ttf').readAsBytesSync();
    await (FontLoader(
      'Nunito',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Cambio',
      packageName: 'com.willistontechnical.cambio',
      version: '0.1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    Glint.idleEnabled = false; // no idle timers left running in tests
  });

  /// The ticker scrolls forever, so most tests run with reduced motion (it is
  /// then a static row) and pumpAndSettle can finish.
  void reduceMotion(WidgetTester tester, {bool on = true}) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: on);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  testWidgets('shows both currencies and swaps', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    expect(find.text('CAD'), findsWidgets);
    expect(find.text('JPY'), findsWidgets);
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    expect(find.text('JPY'), findsWidgets);
  });

  testWidgets('calculator converts live', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    await tester.tap(pad('2'));
    await tester.tap(pad('5'));
    await tester.pump();
    expect(find.text('2,750'), findsOneWidget);
  });

  testWidgets('live rate rebuilds rows and the calculator', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(
      CambioApp(
        repository: RateRepository(
          client: MockClient(
            (_) async => http.Response(
              '{"result":"success","base_code":"CAD","time_last_update_unix":1796000000,'
              '"rates":{"CAD":1,"USD":0.7,"MXN":10,"COP":2500,"BRL":4,"PEN":2.5,'
              '"EUR":0.6,"ETB":110,"JPY":100,"VND":18000,"CNY":5,"THB":25,"AUD":1.1,"RUB":60,"GBP":0.5}}',
              200,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('JPY 100.0'), findsOneWidget);
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tap to enter').first);
    await tester.pump();
    await tester.tap(pad('2'));
    await tester.tap(pad('5'));
    await tester.pump();
    expect(find.text('2,500'), findsOneWidget);
  });

  testWidgets(r'picker switches to MXN and shows CA$ / MX$', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    await tester.tap(find.byKey(const Key('code-foreign')));
    await tester.pump(const Duration(seconds: 1));
    for (final c in currencies.keys) {
      expect(find.byKey(Key('pick-$c')), findsOneWidget);
    }
    await tester.ensureVisible(find.byKey(const Key('pick-MXN')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('pick-MXN')));
    await tester.pump();
    expect(find.text('MXN'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(CurrencyChoice.homeKey), 'CAD');
    expect(prefs.getString(CurrencyChoice.foreignKey), 'MXN');
  });

  testWidgets('picking the other side\'s currency swaps', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    await tester.tap(find.byKey(const Key('code-home')));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.byKey(const Key('pick-JPY')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('pick-JPY')));
    await tester.pump();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(CurrencyChoice.homeKey), 'JPY');
    expect(prefs.getString(CurrencyChoice.foreignKey), 'CAD');
    // The swap button swaps back, and is remembered too.
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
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
    ('CAD', 'VND'),
    ('VND', 'CAD'),
    ('USD', 'VND'),
    ('CAD', 'CNY'),
    ('CNY', 'CAD'),
    ('JPY', 'CNY'),
    ('CNY', 'JPY'),
    ('CAD', 'THB'),
    ('THB', 'CAD'),
    ('CAD', 'AUD'),
    ('AUD', 'CAD'),
    ('CAD', 'RUB'),
    ('RUB', 'CAD'),
    ('CAD', 'GBP'),
    ('GBP', 'CAD'),
  ]) {
    testWidgets('no overflow at text scale 1.3: ${pair.$1} to ${pair.$2}', (
      tester,
    ) async {
      reduceMotion(tester);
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
      await tester.pump();
      expect(find.text(pair.$2), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Calculator'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Tap to enter').first);
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.tap(pad('9'));
      }
      await tester.pump();
      expect(tester.takeException(), isNull);
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 12; i++) {
        await tester.drag(list, const Offset(0, -400));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      // The list is only there once the calculator is closed.
      await tester.tap(find.byTooltip('Done'));
      await tester.pump(const Duration(seconds: 1));
      await tester.dragUntilVisible(
        find.byKey(const Key('end-card')),
        find.byType(ListView),
        const Offset(0, -400),
      );
      await tester.pump();
      expect(find.byKey(const Key('end-card')), findsOneWidget);
      expect(find.text('straycats.love'), findsWidgets);
      await tester.dragUntilVisible(
        find.byKey(const Key('app-version')),
        find.byType(ListView),
        const Offset(0, -400),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  // Smallest answer size on a 412dp phone at text scale 1.0, signs included.
  for (final (pair, min) in [
    (('CAD', 'JPY'), 28.0),
    (('CAD', 'COP'), 24.0),
    (('COP', 'CAD'), 24.0),
    (('CAD', 'VND'), 24.0),
    (('USD', 'VND'), 24.0),
    (('CAD', 'CNY'), 28.0),
    (('JPY', 'CNY'), 24.0),
    (('CNY', 'JPY'), 24.0),
    (('CAD', 'THB'), 28.0),
    (('CAD', 'AUD'), 28.0),
    (('CAD', 'RUB'), 24.0),
    (('CAD', 'GBP'), 28.0),
  ]) {
    testWidgets(
      'prices and answers match, and each share an edge: ${pair.$1} to ${pair.$2}',
      (tester) async {
        reduceMotion(tester);
        SharedPreferences.setMockInitialValues({
          CurrencyChoice.homeKey: pair.$1,
          CurrencyChoice.foreignKey: pair.$2,
        });
        tester.view.physicalSize = const Size(412 * 2.625, 915 * 2.625);
        tester.view.devicePixelRatio = 2.625;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(offlineApp());
        await tester.pump();
        final styles = <(double?, FontWeight?)>{};
        final edges = <int>{};
        final signs = <int>{};
        final ends = <int>{};
        var cards = 0;
        var plain = 0;
        for (var i = 0; i < 12; i++) {
          cards += find.byKey(const Key('bill-card')).evaluate().length;
          for (final (key, left) in [
            ('number-left', true),
            ('number-right', false),
          ]) {
            for (final e in find.byKey(Key(key)).evaluate()) {
              plain++;
              final number = find.descendant(
                of: find.byWidget(e.widget),
                matching: find.byType(Text),
              );
              final style = tester.widget<Text>(number).style!;
              styles.add((style.fontSize, style.fontWeight));
              final box = tester.getRect(number);
              (left ? ends : edges).add((left ? box.right : box.left).round());
            }
          }
          // The value on a banknote keeps to its column's edge.
          for (final e in find.byKey(const Key('bill-value')).evaluate()) {
            final box = tester.getRect(find.byWidget(e.widget));
            if (box.center.dx < 206) {
              ends.add(box.right.round());
            } else {
              edges.add(box.left.round());
            }
          }
          for (final e in find.byKey(const Key('row-sign')).evaluate()) {
            signs.add(tester.getCenter(find.byWidget(e.widget)).dx.round());
          }
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -400),
          );
          await tester.pump();
        }
        // The signs run down the middle of the screen.
        expect(signs, {206});
        expect(ends, hasLength(1));
        expect((cards > 0, plain > 0), (true, true));
        expect(styles, hasLength(1));
        expect(styles.first.$1, greaterThanOrEqualTo(min));
        expect(edges, hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a tap on a rounded row shows the exact amount until the next', (
    tester,
  ) async {
    reduceMotion(tester);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'VND',
      CurrencyChoice.foreignKey: 'CAD',
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 20,000 dong is worth 1.11 dollars, and 5 dollars 90,416 dong.
    await tester.pumpWidget(
      CambioApp(
        repository: RateRepository(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'result': 'success',
                'base_code': 'CAD',
                'time_last_update_unix': 1798502400,
                'rates': {
                  for (final c in currencies.values) c.code: c.seedUnitsPerCad,
                  'VND': 18083.2,
                },
              }),
              200,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    Finder card(String note) => find.ancestor(
      of: find.byWidgetPredicate(
        (w) => w is Text && w.key == const Key('bill-value') && w.data == note,
      ),
      matching: find.byKey(const Key('rounded-row')),
    );
    Finder on(String note, String text) =>
        find.descendant(of: card(note), matching: find.text(text));

    expect(on('₫20,000', r'$1'), findsOneWidget);
    expect(on('₫20,000', '≈'), findsOneWidget);
    await tester.tap(card('₫20,000'));
    await tester.pump();
    expect(on('₫20,000', r'$1.11'), findsOneWidget);
    expect(on('₫20,000', '='), findsOneWidget);

    // Another row can be exact as well, and both stay that way.
    await tester.tap(card(r'$5'));
    await tester.pump(const Duration(minutes: 1));
    expect(on('₫20,000', r'$1.11'), findsOneWidget);
    expect(on(r'$5', '₫90,416'), findsOneWidget);

    // Also when the sides swap, there and back.
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Swap currencies'));
      await tester.pump(const Duration(seconds: 1));
      expect(on('₫20,000', r'$1.11'), findsOneWidget);
      expect(on(r'$5', '₫90,416'), findsOneWidget);
    }

    // The next tap puts back that row alone.
    await tester.tap(card(r'$5'));
    await tester.pump();
    expect(on(r'$5', '₫90,000'), findsOneWidget);
    expect(on('₫20,000', r'$1.11'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (h, f) in [
    ('MXN', 'CAD'),
    ('CAD', 'COP'),
    ('USD', 'MXN'),
    ('JPY', 'CNY'),
    ('CNY', 'JPY'),
    ('THB', 'CAD'),
    ('AUD', 'CAD'),
    ('RUB', 'CAD'),
    ('GBP', 'CAD'),
  ]) {
    testWidgets('exact amounts fit at text scale 1.3: $h to $f', (
      tester,
    ) async {
      reduceMotion(tester);
      SharedPreferences.setMockInitialValues({
        CurrencyChoice.homeKey: h,
        CurrencyChoice.foreignKey: f,
      });
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(offlineApp());
      await tester.pump();
      var tapped = 0;
      for (var i = 0; i < 12; i++) {
        final row = find.byKey(const Key('rounded-row')).hitTestable();
        if (row.evaluate().isNotEmpty) {
          await tester.tap(row.first);
          await tester.pump();
          tapped++;
          for (final e in [
            ...find.byKey(const Key('number-left')).evaluate(),
            ...find.byKey(const Key('number-right')).evaluate(),
          ]) {
            for (final p
                in find
                    .descendant(
                      of: find.byWidget(e.widget),
                      matching: find.byType(RichText),
                    )
                    .evaluate()) {
              final box = p.renderObject! as RenderParagraph;
              expect(box.didExceedMaxLines, isFalse);
              expect(
                box.getMaxIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(box.size.width + 0.5),
              );
            }
          }
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pump();
      }
      expect(tapped, greaterThan(3));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('row numbers carry their signs', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    // CAD to JPY: plain symbols.
    expect(find.text(r'$1'), findsOneWidget);
    expect(find.text('¥100'), findsOneWidget);
    // CAD to COP: both are "$", each in its own column.
    await tester.tap(find.byKey(const Key('code-foreign')));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.byKey(const Key('pick-COP')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('pick-COP')));
    await tester.pump();
    for (final key in ['number-left', 'number-right']) {
      final numbers = tester.widgetList<Text>(
        find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
      );
      expect(numbers, isNotEmpty);
      for (final t in numbers) {
        expect(t.data, startsWith(r'$'));
      }
    }
    for (final t in tester.widgetList<Text>(
      find.byKey(const Key('bill-value')),
    )) {
      expect(t.data, startsWith(r'$'));
    }
  });

  for (final (h, f) in [('JPY', 'CNY'), ('CNY', 'JPY')]) {
    testWidgets('yen is ¥ and yuan CN¥ together: $h to $f', (tester) async {
      reduceMotion(tester);
      SharedPreferences.setMockInitialValues({
        CurrencyChoice.homeKey: h,
        CurrencyChoice.foreignKey: f,
      });
      await tester.pumpWidget(offlineApp());
      await tester.pump();
      var seen = 0;
      for (var i = 0; i < 6; i++) {
        for (final (key, code) in [('number-left', h), ('number-right', f)]) {
          for (final t in tester.widgetList<Text>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(Text),
            ),
          )) {
            seen++;
            expect(t.data, startsWith(code == 'CNY' ? 'CN¥' : '¥'));
          }
        }
        for (final t in tester.widgetList<Text>(
          find.byKey(const Key('bill-value')),
        )) {
          expect(t.data, matches(r'^(CN)?¥\d'));
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await tester.pump();
      }
      expect(seen, greaterThan(0));
    });
  }

  testWidgets('beside any other currency the yuan is plain ¥', (tester) async {
    reduceMotion(tester);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'CAD',
      CurrencyChoice.foreignKey: 'CNY',
    });
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    expect(find.textContaining('CN¥'), findsNothing);
    expect(find.textContaining('¥'), findsWidgets);
  });

  testWidgets('ticker shows the four currencies used last; tap sets foreign', (
    tester,
  ) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    expect(find.byKey(const Key('ticker-static')), findsOneWidget);
    expect(find.byKey(const Key('tick-CAD')), findsNothing);
    expect(find.text('Approximate rates (offline)'), findsOneWidget);
    List<String> shown() => [
      for (final c in currencies.values)
        if (find.byKey(Key('tick-${c.code}')).evaluate().isNotEmpty) c.code,
    ];
    // Too few used yet: made up to four, with the chosen one among them.
    expect(shown(), hasLength(4));
    expect(shown(), contains('JPY'));
    // Choosing others pushes out the ones never used.
    Future<void> pick(String code) async {
      await tester.tap(find.byKey(const Key('code-foreign')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(Key('pick-$code')));
      await tester.tap(find.byKey(Key('pick-$code')));
      await tester.pumpAndSettle();
    }

    for (final code in ['EUR', 'PEN', 'ETB']) {
      await pick(code);
    }
    expect(shown().toSet(), {'JPY', 'EUR', 'PEN', 'ETB'});
    final before = shown();
    await tester.ensureVisible(find.byKey(const Key('tick-EUR')));
    await tester.tap(find.byKey(const Key('tick-EUR')));
    await tester.pump();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(CurrencyChoice.foreignKey), 'EUR');
    expect(prefs.getString(CurrencyChoice.homeKey), 'CAD');
    // A tap chooses without changing what is in the ticker.
    expect(shown(), before);
  });

  testWidgets('ticker scrolls on its own, and stops for reduced motion', (
    tester,
  ) async {
    reduceMotion(tester, on: false);
    await tester.pumpWidget(offlineApp());
    await tester.pump(const Duration(milliseconds: 100));
    final list = find.byKey(const Key('ticker-moving'));
    expect(list, findsOneWidget);
    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    final before = offset();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(offset(), greaterThan(before + 50));
    // Reduced motion: a static row, nothing moves.
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    expect(find.byKey(const Key('ticker-static')), findsOneWidget);
    expect(find.byKey(const Key('ticker-moving')), findsNothing);
  });

  testWidgets('shows the app version at the bottom of the list', (
    tester,
  ) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    await tester.dragUntilVisible(
      find.text('Cambio 0.1.0 (1)'),
      find.byType(ListView),
      const Offset(0, -400),
    );
    expect(find.text('Cambio 0.1.0 (1)'), findsOneWidget);
  });

  testWidgets('closed calculator shows only the round button', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    expect(find.text('Tap to enter'), findsNothing);
    expect(find.byTooltip('Calculator'), findsOneWidget);
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tap to enter'), findsNWidgets(2));
    expect(find.byTooltip('Calculator'), findsNothing);
    // The right-hand (foreign) box has focus: typing 1000 yen shows the
    // dollars beside it.
    await tester.tap(pad('1'));
    await tester.tap(find.text('000'));
    await tester.pump();
    expect(find.text('1,000'), findsOneWidget);
    await tester.tap(find.byTooltip('Done'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tap to enter'), findsNothing);
  });

  testWidgets('switched-to currencies move to the top of the picker', (
    tester,
  ) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();

    Future<void> open(String side) async {
      await tester.tap(find.byKey(Key('code-$side')));
      await tester.pumpAndSettle();
    }

    Future<void> pick(String code) async {
      await tester.ensureVisible(find.byKey(Key('pick-$code')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('pick-$code')));
      await tester.pumpAndSettle();
    }

    List<String> order() => [
      for (final t in tester.widgetList<ListTile>(find.byType(ListTile)))
        if (t.key case ValueKey<String>(:final value)
            when value.startsWith('pick-'))
          value.substring(5),
    ];

    await open('foreign');
    await pick('MXN');
    await open('foreign');
    await pick('ETB');

    // Both sides share the order; the rest stay in name order.
    await open('home');
    expect(order().take(4), ['ETB', 'MXN', 'JPY', 'CAD']);
    expect(order().length, currencies.length);
    expect(
      order().skip(4),
      CurrencyChoice.ordered(const [])
          .map((c) => c.code)
          .where((c) => !['ETB', 'MXN', 'JPY', 'CAD'].contains(c)),
    );

    // The divider sits between the recent ones and the rest.
    final divider = tester.getCenter(find.byType(Divider)).dy;
    expect(
      tester.getCenter(find.byKey(const Key('pick-CAD'))).dy,
      lessThan(divider),
    );
    expect(
      tester.getCenter(find.byKey(const Key('pick-BRL'))).dy,
      greaterThan(divider),
    );

    // It survives a restart.
    expect(await CurrencyChoice.loadRecent(), ['ETB', 'MXN', 'JPY', 'CAD']);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    await open('foreign');
    expect(order().take(4), ['ETB', 'MXN', 'JPY', 'CAD']);

    // A fifth one sends the oldest back to its place in name order.
    await pick('USD');
    await open('foreign');
    expect(order().take(4), ['USD', 'ETB', 'MXN', 'JPY']);
    expect(
      order().skip(4),
      CurrencyChoice.ordered(const [])
          .map((c) => c.code)
          .where((c) => !['USD', 'ETB', 'MXN', 'JPY'].contains(c)),
    );
    expect(await CurrencyChoice.loadRecent(), [
      'USD',
      'ETB',
      'MXN',
      'JPY',
      'CAD',
    ]);
  });

  testWidgets('the calculator floats up while the list fades, and back', (
    tester,
  ) async {
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    final panel = find.byKey(const Key('calculator'));
    final list = find.byType(RefreshIndicator);
    double top() => tester.getTopLeft(panel).dy;
    double listOpacity() => tester
        .widget<Opacity>(
          find.ancestor(of: list, matching: find.byType(Opacity)).first,
        )
        .opacity;
    final codes = find.byType(AppBar);
    double bodyTop() => tester.getBottomLeft(codes).dy;
    // The name, the ticker, the codes, then the prices right below.
    final brandBottom = tester.getBottomLeft(find.byKey(const Key('brand'))).dy;
    final codesTop = tester.getTopLeft(codes).dy;
    expect(tester.getBottomLeft(find.byType(RateTicker)).dy, codesTop);
    expect(tester.getTopLeft(find.byType(RateTicker)).dy, brandBottom);
    expect(tester.getTopLeft(list).dy, bodyTop());
    expect(panel, findsNothing);

    await tester.tap(find.byTooltip('Calculator'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(top(), greaterThan(bodyTop()));
    expect(tester.getTopLeft(codes).dy, inExclusiveRange(0, codesTop));
    expect(listOpacity(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 400));
    // Open: the codes are at the top, the calculator right below them, and the
    // list and ticker are gone.
    expect(tester.getTopLeft(codes).dy, brandBottom);
    expect(top(), bodyTop());
    expect(list, findsNothing);
    expect(find.byType(RateTicker), findsNothing);
    expect(find.byKey(const Key('code-home')), findsOneWidget);

    await tester.tap(find.byTooltip('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(top(), greaterThan(bodyTop()));
    expect(tester.getTopLeft(codes).dy, inExclusiveRange(0, codesTop));
    expect(listOpacity(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(panel, findsNothing);
    expect(list, findsOneWidget);
    expect(tester.getTopLeft(codes).dy, codesTop);
    expect(find.byTooltip('Calculator'), findsOneWidget);
  });

  testWidgets('the calculator does sums and converts the total', (
    tester,
  ) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amount-home')));
    await tester.pump();
    String amount(String side) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(Key('amount-$side')),
            matching: find.byType(Text),
          ),
        )
        .last
        .data!;
    for (final k in ['1', '0', '+', '5', '×', '2']) {
      await tester.tap(pad(k));
    }
    await tester.pump();
    expect(amount('home'), '10 + 5 × 2');
    expect(find.text('= 20'), findsOneWidget);
    expect(amount('foreign'), '2,200');
    await tester.tap(pad('='));
    await tester.pump();
    expect(amount('home'), '20');
    expect(find.byKey(const Key('sum-total')), findsNothing);
    // Tapping the other box carries the total across.
    await tester.tap(find.byKey(const Key('amount-foreign')));
    await tester.pump();
    expect(amount('foreign'), '2,200');
    expect(amount('home'), '20.00');
  });

  testWidgets('"=" answers to the cent and "≈" rounds', (tester) async {
    reduceMotion(tester);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'CAD',
      CurrencyChoice.foreignKey: 'JPY',
    });
    await tester.pumpWidget(offlineApp());
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();
    String sign() =>
        tester.widget<Text>(find.byKey(const Key('answer-sign'))).data!;
    String amount(String side) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(Key('amount-$side')),
            matching: find.byType(Text),
          ),
        )
        .last
        .data!;
    Future<void> press(String k) async {
      await tester.tap(pad(k));
      await tester.pump();
    }

    expect(find.byKey(const Key('answer-sign')), findsNothing);
    await press('3');
    await press('000');
    // Rounded to begin with: 3,000 yen at 110 to the dollar.
    expect((sign(), amount('home')), ('≈', '27'));
    await press('=');
    expect((sign(), amount('home')), ('=', '27.27'));
    expect(amount('foreign'), '3,000');
    // The exact amount carries across and back without losing anything.
    await tester.tap(find.byKey(const Key('amount-home')));
    await tester.pump();
    expect((amount('home'), amount('foreign')), ('27.27', '3,000'));
    await press('≈');
    expect((sign(), amount('home')), ('≈', '27'));

    // A sum follows the same two keys.
    await press('C');
    for (final k in ['1', '0', '÷', '4']) {
      await press(k);
    }
    expect(find.text('≈ 3'), findsOneWidget);
    await press('=');
    expect((amount('home'), amount('foreign')), ('2.50', '275'));
    await press('≈');
    expect((amount('home'), amount('foreign')), ('3', '330'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('back closes the calculator first; the list keeps its place', (
    tester,
  ) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    double offset() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(RefreshIndicator),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;
    await tester.drag(find.byType(RefreshIndicator), const Offset(0, -300));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(0));
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calculator')), findsNothing);
    expect(offset(), before);
  });

  testWidgets(
    'the calculator button is centred and clear of the end of the list',
    (tester) async {
      reduceMotion(tester);
      tester.view.physicalSize = const Size(1080, 2424);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(offlineApp());
      await tester.pumpAndSettle();
      final button = tester.getRect(find.byKey(const Key('calculator-button')));
      expect(button.center.dx, moreOrLessEquals(1080 / 2.625 / 2, epsilon: 1));

      // At the very end of the list, it covers nothing.
      await tester.scrollUntilVisible(
        find.byKey(const Key('app-version')),
        600,
        scrollable: find
            .descendant(
              of: find.byType(RefreshIndicator),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.drag(find.byType(RefreshIndicator), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const Key('app-version'))).bottom,
        lessThanOrEqualTo(button.top),
      );
    },
  );

  testWidgets("each banknote sits on its own currency's side", (tester) async {
    reduceMotion(tester);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'CAD',
      CurrencyChoice.foreignKey: 'MXN',
    });
    tester.view.physicalSize = const Size(1080, 2424);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    final cards = find.byKey(const Key('bill-card'));
    expect(cards, findsWidgets);
    final notes = <String>{};
    for (final e in cards.evaluate()) {
      final card = find.byWidget(e.widget);
      final bill = find.descendant(of: card, matching: find.byType(BillChip));
      final code = tester.widget<BillChip>(bill).currency.code;
      notes.add(code);
      final sign = find.descendant(
        of: card,
        matching: find.byKey(const Key('row-sign')),
      );
      // As in the app bar: home on the left, foreign on the right.
      final onLeft = tester.getCenter(bill).dx < tester.getCenter(sign).dx;
      expect(onLeft, code == 'CAD', reason: code);
    }
    expect(notes, {'CAD', 'MXN'});
  });

  testWidgets('the currency list drops down from the tapped code', (
    tester,
  ) async {
    reduceMotion(tester, on: false);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final list = find.byKey(const Key('currency-list'));

    for (final (side, onLeft) in [('home', true), ('foreign', false)]) {
      final code = find.byKey(Key('code-$side'));
      final before = tester.getRect(code);
      await tester.tap(code);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final opening = tester.getRect(list);
      await tester.pump(const Duration(seconds: 1));
      final open = tester.getRect(list);
      // Its top stays right under the code while it grows downwards.
      expect(opening.top, moreOrLessEquals(before.bottom, epsilon: 1));
      expect(open.top, opening.top);
      expect(opening.height, lessThan(open.height));
      expect(open.bottom, lessThanOrEqualTo(915));
      expect(tester.getRect(code), before);
      // On the side that was tapped.
      expect(open.center.dx < 206, onLeft);

      // A tap beside it closes it, with nothing changed.
      await tester.tapAt(Offset(onLeft ? 400 : 12, 880));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(list, findsNothing);
      expect(tester.getRect(code), before);
    }

    // A short screen scrolls to the last currency.
    tester.view.physicalSize = const Size(360, 480);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('code-home')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(480));
    await tester.drag(list, const Offset(0, -1000));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('pick-VND')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every Stray Cats card says it is from the maker', (
    tester,
  ) async {
    reduceMotion(tester);
    tester.view.physicalSize = const Size(360, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    // Two between the prices and one at the end.
    expect(find.text('straycats.love'), findsNWidgets(3));
    expect(find.text('From the maker of Cambio'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a press on the version checks for an update', (tester) async {
    reduceMotion(tester);
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url']);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final button = find.byKey(const Key('brand-version'));
    final update = find.byKey(const Key('update'));
    String label() => tester
        .widget<Text>(find.descendant(of: button, matching: find.byType(Text)))
        .data!;

    // This app is 0.1.0. The website answers with [site], or not at all.
    String? site;
    var asked = 0;
    await tester.pumpWidget(
      CambioApp(
        repository: RateRepository(
          client: MockClient((_) async => throw http.ClientException('')),
        ),
        updates: UpdateCheck(
          client: MockClient((_) async {
            asked++;
            await Future<void>.delayed(const Duration(milliseconds: 100));
            if (site == null) throw http.ClientException('offline');
            return http.Response('{"version":"$site"}', 200);
          }),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // The check at launch says nothing unless there is an update.
    expect((asked, label()), (1, '0.1.0'));

    for (final (answer, says) in [
      (null, "Can't check"),
      ('0.1.0', 'Up to date'),
    ]) {
      site = answer;
      await tester.tap(button);
      await tester.pump();
      expect(label(), 'Checking…');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(label(), says);
      await tester.pump(const Duration(seconds: 4));
      expect(label(), '0.1.0');
    }
    expect(opened, isEmpty);

    site = '0.2.0';
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Update available'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(update);
    await tester.pump();
    expect(opened, ['https://david-williston.github.io/cambio/']);
    expect(asked, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an update found at launch shows by itself', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp(siteVersion: '0.2.0'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('update')), findsOneWidget);
    expect(find.byKey(const Key('brand-version')), findsNothing);
  });

  testWidgets("a tap on the name opens Cambio's website", (tester) async {
    reduceMotion(tester);
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url']);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    final brand = find.byKey(const Key('brand'));
    await tester.tap(find.descendant(of: brand, matching: find.text('Cambio')));
    await tester.pump();
    expect(opened, ['https://david-williston.github.io/cambio/']);
    // Beside it nothing happens, so a near miss doesn't leave the app.
    await tester.tapAt(tester.getCenter(brand) + const Offset(40, 0));
    await tester.pump();
    expect(opened, hasLength(1));
  });

  testWidgets('the name is at the very top, calculator open or not', (
    tester,
  ) async {
    reduceMotion(tester);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    final brand = find.byKey(const Key('brand'));
    final name = find.descendant(of: brand, matching: find.text('Cambio'));
    expect(name, findsOneWidget);
    expect(tester.getTopLeft(brand), Offset.zero);
    // Over the left currency, and bigger than it; the version is over the right.
    final code = find.descendant(
      of: find.byKey(const Key('code-home')),
      matching: find.byType(Text),
    );
    final logo = find.descendant(of: brand, matching: find.byType(Image));
    expect(
      tester.getTopLeft(logo).dx,
      moreOrLessEquals(tester.getTopLeft(code).dx, epsilon: 1),
    );
    expect(
      tester.widget<Text>(name).style!.fontSize,
      greaterThan(tester.widget<Text>(code).style!.fontSize!),
    );
    // What it is, underneath and as wide as the name.
    final tagline = tester.getRect(find.text('currency converter'));
    expect(tagline.top, greaterThan(tester.getCenter(name).dy));
    expect(tagline.left, tester.getTopLeft(name).dx);
    expect(
      tagline.width,
      moreOrLessEquals(tester.getSize(name).width, epsilon: 3),
    );
    final version = tester.getRect(find.byKey(const Key('brand-version')));
    expect(version.right, moreOrLessEquals(340, epsilon: 1));
    expect(version.left - tester.getTopRight(name).dx, greaterThan(40));
    expect(
      tester.getBottomLeft(brand).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(RateTicker)).dy),
    );

    await tester.tap(find.byKey(const Key('calculator-button')));
    await tester.pumpAndSettle();
    expect(name.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long press turns every row exact, and back', (tester) async {
    reduceMotion(tester);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'MXN',
      CurrencyChoice.foreignKey: 'CAD',
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pump();

    final rows = find.byKey(const Key('rounded-row'));
    int rounded() => find.text('≈').evaluate().length;
    final all = rounded();
    expect(all, greaterThan(2));

    // One tapped by hand, then all of them from another.
    await tester.tap(rows.first);
    await tester.pump();
    expect(rounded(), all - 1);
    await tester.longPress(rows.at(1));
    await tester.pump();
    expect(rounded(), 0);
    // Still one size for the whole list, cents and all.
    final sizes = {
      for (final key in ['number-left', 'number-right'])
        for (final t in tester.widgetList<Text>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Text),
          ),
        ))
          t.style!.fontSize!.toStringAsFixed(3),
    };
    expect(sizes, hasLength(1));

    // It holds through a swap, and a tap still turns a single row.
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    expect(rounded(), 0);
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    await tester.tap(rows.first);
    await tester.pump();
    expect(rounded(), 1);

    // Holding an exact one brings every row back to rounded.
    await tester.longPress(rows.at(1));
    await tester.pump();
    expect(rounded(), all);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a swap glides both sides across', (tester) async {
    reduceMotion(tester, on: false);
    SharedPreferences.setMockInitialValues({
      CurrencyChoice.homeKey: 'CAD',
      CurrencyChoice.foreignKey: 'VND',
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(offlineApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Where the 5 dollar note's value is, in every list on screen.
    List<double> fives() => [
      for (final e in find.byKey(const Key('bill-value')).evaluate())
        if ((e.widget as Text).data == r'$5')
          tester.getCenter(find.byWidget(e.widget)).dx,
    ];
    double codeX(String side) =>
        tester.getCenter(find.byKey(Key('code-$side'))).dx;
    final cad = codeX('home');
    final start = fives().single;
    expect(start, lessThan(206));

    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    // CAD is now the foreign side, still where it was; so is its note, in both
    // the old list and the new.
    expect(codeX('foreign'), moreOrLessEquals(cad, epsilon: 1));
    expect(fives(), hasLength(2));
    for (final x in fives()) {
      expect(x, moreOrLessEquals(start, epsilon: 1));
    }
    await tester.pump(const Duration(milliseconds: 225));
    expect(codeX('foreign'), inExclusiveRange(cad + 20, 412 - cad - 20));
    final [one, two] = fives();
    expect(one, moreOrLessEquals(two, epsilon: 1));
    expect(one, moreOrLessEquals(206, epsilon: 3));

    // Back again halfway: it turns round without a jump.
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    for (final x in fives()) {
      expect(x, moreOrLessEquals(206, epsilon: 3));
    }
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(fives().single, moreOrLessEquals(start, epsilon: 1));
    expect(codeX('home'), moreOrLessEquals(cad, epsilon: 1));

    // And all the way across.
    await tester.tap(find.byTooltip('Swap currencies'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(fives().single, greaterThan(206));
    expect(codeX('foreign'), greaterThan(206));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a real keyboard types on the open calculator', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(offlineApp());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7, character: '7');
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();
    expect(find.text('Tap to enter'), findsNWidgets(2));
    for (final (key, c) in [
      (LogicalKeyboardKey.digit2, '2'),
      (LogicalKeyboardKey.digit5, '5'),
      (LogicalKeyboardKey.numpad0, '0'),
      (LogicalKeyboardKey.numpadMultiply, '*'),
      (LogicalKeyboardKey.digit4, '4'),
      (LogicalKeyboardKey.digit9, '9'),
    ]) {
      await tester.sendKeyEvent(key, character: c);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(find.text('250 × 4'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('1,000'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calculator')), findsNothing);
  });

  testWidgets('a wide window keeps a phone-width column in the middle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late double told;
    Widget app() => MaterialApp(
      builder: (_, child) => PhoneColumn(child: child!),
      home: Builder(
        builder: (context) {
          told = MediaQuery.sizeOf(context).width;
          return const SizedBox.expand(key: Key('inside'));
        },
      ),
    );
    await tester.pumpWidget(app());
    final box = tester.getRect(find.byKey(const Key('inside')));
    expect((box.width, box.center.dx, told), (460, 700, 460));
    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('inside'))).width, 390);
    expect(told, 390);
  });
}
