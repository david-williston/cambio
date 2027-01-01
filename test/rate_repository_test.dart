import 'dart:async';

import 'package:cambio/data/currencies.dart';
import 'package:cambio/data/rate_repository.dart';
import 'package:cambio/logic/rate_controller.dart';
import 'package:cambio/ui/rate_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The open.er-api.com shape (trimmed). 1796000000 is 2026-11-29 22:13 UTC.
const _body = '''
{"result":"success","provider":"https://www.exchangerate-api.com",
 "time_last_update_unix":1796000000,"base_code":"CAD",
 "rates":{"CAD":1,"USD":0.7,"MXN":12.9,"COP":2444.7,"BRL":3.89,"PEN":2.44,
          "EUR":0.62,"ETB":113.6,"JPY":108.4,"VND":18100,"CNY":4.6,"GBP":0.53,
          "THB":23.6,"AUD":1.07,"RUB":57.8}}''';

void main() {
  late DateTime clock;
  DateTime now() => clock;

  setUp(() {
    clock = DateTime(2026, 11, 28, 12);
    SharedPreferences.setMockInitialValues({});
  });

  RateRepository repo(http.Client c, {Duration? timeout}) => RateRepository(
    client: c,
    now: now,
    timeout: timeout ?? const Duration(seconds: 8),
  );

  /// A client that counts its calls and answers [ok] ? 200 : throws.
  (MockClient, List<int>) counting({bool ok = true}) {
    final calls = <int>[0];
    return (
      MockClient((_) async {
        calls[0]++;
        if (!ok) throw http.ClientException('offline');
        return http.Response(_body, 200);
      }),
      calls,
    );
  }

  test('parses a response from the one CAD endpoint', () async {
    late Uri seen;
    final r = repo(
      MockClient((req) async {
        seen = req.url;
        return http.Response(_body, 200);
      }),
    );
    final s = await r.fetch();
    expect(seen.toString(), 'https://open.er-api.com/v6/latest/CAD');
    expect(s.rate('CAD', 'JPY'), 108.4);
    expect(s.rate('CAD', 'COP'), 2444.7);
    // Only supported currencies are kept.
    expect(s.unitsPerCad.keys.toSet(), currencies.keys.toSet());
    final updated = DateTime.fromMillisecondsSinceEpoch(1796000000 * 1000);
    expect(DateTime.parse(s.apiDate!).day, updated.day);
    expect(s.source, RateSource.live);
  });

  test('rejects an error result and a missing currency', () async {
    expect(
      () => repo(
        MockClient(
          (_) async => http.Response(
            '{"result":"error","error-type":"unsupported-code"}',
            200,
          ),
        ),
      ).fetch(),
      throwsFormatException,
    );
    expect(
      () => repo(
        MockClient(
          (_) async => http.Response(
            '{"result":"success","base_code":"CAD","rates":{"JPY":108.4}}',
            200,
          ),
        ),
      ).fetch(),
      throwsFormatException,
    );
  });

  test('cross rates come from the one CAD-based fetch', () async {
    final s = await repo(MockClient((_) async => http.Response(_body, 200)))
        .fetch();
    expect(s.rate('MXN', 'JPY'), closeTo(108.4 / 12.9, 1e-9));
    expect(s.rate('JPY', 'MXN'), closeTo(12.9 / 108.4, 1e-9));
    expect(s.rate('EUR', 'JPY'), closeTo(108.4 / 0.62, 1e-9));
    expect(s.rate('EUR', 'CAD'), closeTo(1 / 0.62, 1e-9));
    expect(s.rate('USD', 'COP'), closeTo(2444.7 / 0.7, 1e-9));
  });

  test('rejects bad bodies and HTTP errors', () async {
    expect(
      () =>
          repo(MockClient((_) async => http.Response('{"rates":{}}', 200)))
              .fetch(),
      throwsFormatException,
    );
    expect(
      () => repo(MockClient((_) async => http.Response('no', 500))).fetch(),
      throwsA(isA<http.ClientException>()),
    );
  });

  test('success is cached and reloaded', () async {
    final r = repo(MockClient((_) async => http.Response(_body, 200)));
    await r.fetch();
    final c = await r.loadCached();
    expect(c!.source, RateSource.cache);
    expect(c.rate('CAD', 'JPY'), 108.4);
    expect(c.fetchedAt, clock);
  });

  test('a cache without every currency is ignored', () async {
    SharedPreferences.setMockInitialValues({
      RateRepository.cacheKey:
          '{"rates":{"JPY":111.8,"MXN":13},"date":"2026-11-30","fetchedAt":1}',
    });
    final r = repo(MockClient((_) async => throw http.ClientException('x')));
    expect((await r.loadInitial()).source, RateSource.bundled);
  });

  test('failure falls back to the cache', () async {
    final ok = repo(MockClient((_) async => http.Response(_body, 200)));
    final cached = await ok.fetch();
    final bad = repo(MockClient((_) async => throw http.ClientException('x')));
    final s = await bad.refresh((await bad.loadCached())!);
    expect(s.rate('CAD', 'JPY'), cached.rate('CAD', 'JPY'));
    expect(s.source, RateSource.cache);
  });

  test('timeout falls back', () async {
    final r = repo(
      MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 20),
    );
    final s = await r.refresh(r.bundled);
    expect(s.source, RateSource.bundled);
  });

  test('no cache and no network gives the bundled default', () async {
    final r = repo(MockClient((_) async => throw http.ClientException('x')));
    final s = await r.loadInitial();
    expect(s.source, RateSource.bundled);
    expect(s.rate('CAD', 'JPY'), 110);
    expect(s.rate('CAD', 'MXN'), 13);
    expect(s.rate('CAD', 'EUR'), 0.65);
    expect(s.fetchedAt, isNull);
    expect(r.isFromEarlierDay(s), isTrue);
    expect(rateProvenance(s, clock), 'Approximate rates (offline)');
  });

  test('calendar day: same day is fresh, from midnight it is not', () async {
    final r = repo(MockClient((_) async => http.Response(_body, 200)));
    clock = DateTime(2026, 11, 28, 0, 5);
    final s = await r.fetch();
    clock = DateTime(2026, 11, 28, 23, 59);
    expect(r.isFromEarlierDay(s), isFalse);
    clock = DateTime(2026, 11, 29, 0, 1);
    expect(r.isFromEarlierDay(s), isTrue);
  });

  group('controller fetch rule', () {
    Future<void> seedCache(DateTime at) async {
      clock = at;
      await repo(MockClient((_) async => http.Response(_body, 200))).fetch();
    }

    test('cache from today: no network call on launch or resume', () async {
      await seedCache(DateTime(2026, 11, 28, 7));
      clock = DateTime(2026, 11, 28, 22);
      final (client, calls) = counting();
      final c = RateController(repo(client));
      await c.start();
      await c.refresh();
      expect(calls[0], 0);
      expect(c.snapshot.source, RateSource.cache);
    });

    test('cache from yesterday: fetches once, then not again', () async {
      await seedCache(DateTime(2026, 11, 27, 23));
      clock = DateTime(2026, 11, 28, 6);
      final (client, calls) = counting();
      final c = RateController(repo(client));
      await c.start();
      expect(calls[0], 1);
      expect(c.snapshot.source, RateSource.live);
      await c.refresh(); // resume later the same day
      expect(calls[0], 1);
    });

    test('failure keeps the cache and retries only on resume', () async {
      await seedCache(DateTime(2026, 11, 27, 9));
      clock = DateTime(2026, 11, 28, 9);
      final (client, calls) = counting(ok: false);
      final c = RateController(repo(client));
      await c.start();
      expect(calls[0], 1); // one try, no loop
      expect(c.snapshot.source, RateSource.cache);
      expect(c.snapshot.rate('CAD', 'JPY'), 108.4);
      await c.refresh(); // next resume
      expect(calls[0], 2);
    });

    test('pull-to-refresh always fetches', () async {
      await seedCache(DateTime(2026, 11, 28, 7));
      final (client, calls) = counting();
      final c = RateController(repo(client));
      await c.start();
      expect(calls[0], 0);
      await c.refresh(force: true);
      expect(calls[0], 1);
    });
  });

  test('provenance line: today, earlier day', () async {
    final r = repo(MockClient((_) async => http.Response(_body, 200)));
    final s = await r.fetch();
    final day = DateTime.parse(s.apiDate!).day;
    expect(day, inInclusiveRange(29, 30)); // depends on the test machine's zone
    final date = '$day Nov';
    expect(
      rateProvenance(s, clock.add(const Duration(hours: 11))),
      'Rates from ExchangeRate-API · $date',
    );
    expect(
      rateProvenance(s, DateTime(2026, 11, 29, 1)),
      'Rates from ExchangeRate-API · $date · saved 13 hours ago',
    );
    expect(
      rateProvenance(s, clock.add(const Duration(days: 3))),
      'Rates from ExchangeRate-API · $date · saved 3 days ago',
    );
  });

  group('day change', () {
    String body(double jpy, double mxn) =>
        '{"result":"success","base_code":"CAD","time_last_update_unix":1796000000,'
        '"rates":{"CAD":1,"USD":0.7,"MXN":$mxn,"COP":2444.7,"BRL":3.89,'
        '"PEN":2.44,"EUR":0.62,"ETB":113.6,"JPY":$jpy,"VND":18100,"CNY":4.6,'
        '"THB":23.6,"AUD":1.07,"RUB":57.8,"GBP":0.545}}';

    Future<RateSnapshot> fetchAt(DateTime at, String b) async {
      clock = at;
      return repo(MockClient((_) async => http.Response(b, 200))).fetch();
    }

    test('first ever day has no previous snapshot', () async {
      final s = await fetchAt(DateTime(2026, 11, 28, 9), body(100, 10));
      expect(s.previousUnitsPerCad, isNull);
      expect(s.changePct('CAD', 'JPY'), isNull);
      expect(formatChange(s.changePct('CAD', 'JPY')), isNull);
    });

    test('a new day rotates the old table into previous', () async {
      await fetchAt(DateTime(2026, 11, 27, 9), body(100, 10));
      final s = await fetchAt(DateTime(2026, 11, 28, 9), body(101, 9.9));
      expect(s.previousUnitsPerCad!['JPY'], 100);
      expect(s.changePct('CAD', 'JPY'), closeTo(1.0, 1e-9));
      expect(s.changePct('CAD', 'MXN'), closeTo(-1.0, 1e-9));
      // From JPY's side the move is the other way round.
      expect(s.changePct('JPY', 'CAD'), closeTo((100 / 101 - 1) * 100, 1e-9));
      // And it survives a reload from the cache.
      final c = await repo(MockClient((_) async => http.Response('x', 500)))
          .loadCached();
      expect(c!.changePct('CAD', 'JPY'), closeTo(1.0, 1e-9));
      expect(c.previousDate, isNotNull);
    });

    test('a second fetch on the same day keeps the baseline', () async {
      await fetchAt(DateTime(2026, 11, 27, 9), body(100, 10));
      await fetchAt(DateTime(2026, 11, 28, 9), body(101, 10));
      final s = await fetchAt(DateTime(2026, 11, 28, 18), body(102, 10));
      expect(s.previousUnitsPerCad!['JPY'], 100); // not 101
      expect(s.rate('CAD', 'JPY'), 102);
    });

    test('same day as the very first fetch: still no previous', () async {
      await fetchAt(DateTime(2026, 11, 28, 9), body(100, 10));
      final s = await fetchAt(DateTime(2026, 11, 28, 18), body(102, 10));
      expect(s.previousUnitsPerCad, isNull);
    });

    test('formatting: arrows, threshold, decimals', () {
      expect(formatChange(0.3)!.arrow, '▲');
      expect(formatChange(-0.34)!.arrow, '▼');
      expect(formatChange(-0.34)!.text, '0.3%');
      expect(formatChange(0.049), isNull);
      expect(formatChange(-0.04), isNull);
      expect(formatChange(null), isNull);
      expect(formatRate(111.84), '111.8');
      expect(formatRate(2444.7), '2,444.7');
      expect(formatRate(13.789), '13.79');
      expect(formatRate(1.61), '1.61');
      expect(formatRate(0.71), '0.710');
      expect(formatRate(0.0089), '0.00890');
    });
  });
}
