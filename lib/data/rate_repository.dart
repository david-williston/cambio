import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'currencies.dart';

/// Where a [RateSnapshot] came from.
enum RateSource { live, cache, bundled }

/// A set of rates (units per 1 CAD) and when they were obtained.
class RateSnapshot {
  const RateSnapshot({
    required this.unitsPerCad,
    required this.source,
    this.apiDate,
    this.fetchedAt,
    this.previousUnitsPerCad,
    this.previousDate,
  });

  final Map<String, double> unitsPerCad;
  final RateSource source;

  /// The day the provider last updated its rates (local yyyy-MM-dd).
  final String? apiDate;

  /// When this device fetched the rates; null for the bundled fallback.
  final DateTime? fetchedAt;

  /// The rate table from the last earlier day we fetched, if we have one.
  /// Never invented: null on the first day and for the bundled fallback.
  final Map<String, double>? previousUnitsPerCad;

  /// The day [previousUnitsPerCad] is from (yyyy-MM-dd).
  final String? previousDate;

  double rate(String home, String foreign) =>
      rateFor(home, foreign, unitsPerCad);

  /// Percent change of 1 [home] in [foreign] since the previous snapshot:
  /// positive means the home currency now buys more. Null with no history.
  double? changePct(String home, String foreign) {
    final p = previousUnitsPerCad;
    if (p == null || !p.containsKey(home) || !p.containsKey(foreign)) {
      return null;
    }
    final before = rateFor(home, foreign, p);
    if (!before.isFinite || before <= 0) return null;
    return (rate(home, foreign) / before - 1) * 100;
  }

  RateSnapshot withPrevious(Map<String, double>? rates, String? date) =>
      RateSnapshot(
        unitsPerCad: unitsPerCad,
        source: source,
        apiDate: apiDate,
        fetchedAt: fetchedAt,
        previousUnitsPerCad: rates,
        previousDate: date,
      );
}

/// Fetches, caches and ages exchange rates. No UI, no global state: the
/// client and clock are injectable for tests.
class RateRepository {
  RateRepository({
    http.Client? client,
    DateTime Function()? now,
    this.timeout = const Duration(seconds: 8),
    Uri? endpoint,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now,
       _endpoint = endpoint ?? defaultEndpoint;

  /// ExchangeRate-API's open access endpoint: free, no key, updated daily,
  /// covers every currency we support. Needs attribution (see Strings).
  static final defaultEndpoint = Uri.https('open.er-api.com', '/v6/latest/CAD');
  static const cacheKey = 'rates_cache_v2';

  final http.Client _client;
  final DateTime Function() _now;
  final Duration timeout;
  final Uri _endpoint;

  /// The offline default: the bundled rates.
  RateSnapshot get bundled =>
      RateSnapshot(unitsPerCad: bundledUnitsPerCad, source: RateSource.bundled);

  /// The repository's clock (injectable for tests).
  DateTime now() => _now();

  /// True when [s] was fetched on an earlier local calendar day than today,
  /// or never fetched. The automatic fetch runs at most once a day.
  bool isFromEarlierDay(RateSnapshot s) {
    final at = s.fetchedAt;
    if (at == null) return true;
    return _day(at.toLocal()).isBefore(_day(_now().toLocal()));
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// The saved rates, or null if none (or unreadable).
  Future<RateSnapshot?> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cacheKey);
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final rates = _ratesFrom(m['rates']);
      // A cache from before a currency was added is incomplete: ignore it.
      if (!_wanted.every(rates.containsKey)) return null;
      final ms = m['fetchedAt'] as int;
      Map<String, double>? prev;
      try {
        final pr = _ratesFrom(m['prevRates']);
        if (_wanted.every(pr.containsKey)) {
          prev = {...bundledUnitsPerCad, ...pr};
        }
      } catch (_) {
        prev = null; // No (or unreadable) history: just no day change.
      }
      return RateSnapshot(
        unitsPerCad: {...bundledUnitsPerCad, ...rates},
        source: RateSource.cache,
        apiDate: m['date'] as String?,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(ms),
        previousUnitsPerCad: prev,
        previousDate: prev == null ? null : m['prevDate'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Cached rates if any, else the bundled fallback. Never throws.
  Future<RateSnapshot> loadInitial() async => await loadCached() ?? bundled;

  /// Parses an open.er-api.com body (`result`, `base_code`, `rates`,
  /// `time_last_update_unix`), keeping only the [wanted] currency codes.
  RateSnapshot parse(String body, Set<String> wanted) {
    final m = jsonDecode(body) as Map<String, dynamic>;
    if (m['result'] != 'success' || m['base_code'] != 'CAD') {
      throw const FormatException('not a CAD success response');
    }
    final all = _ratesFrom(m['rates']);
    if (!wanted.every(all.containsKey)) {
      throw const FormatException('missing rates');
    }
    final updated = m['time_last_update_unix'];
    return RateSnapshot(
      unitsPerCad: {...bundledUnitsPerCad, for (final c in wanted) c: all[c]!},
      source: RateSource.live,
      apiDate: updated is int ? _isoDay(updated) : null,
      fetchedAt: _now(),
    );
  }

  /// The provider's update time as a local yyyy-MM-dd.
  static String _isoDay(int unixSeconds) {
    final t = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}';
  }

  Set<String> get _wanted => currencies.keys.where((c) => c != 'CAD').toSet();

  /// Fetches live rates for every known currency except CAD and saves them.
  /// Throws on network, timeout or parse failure.
  Future<RateSnapshot> fetch() async {
    final wanted = _wanted;
    final uri = _endpoint;
    final res = await _client.get(uri).timeout(timeout);
    if (res.statusCode != 200) {
      throw http.ClientException('HTTP ${res.statusCode}', uri);
    }
    final fresh = parse(res.body, wanted);
    final snap = _rotate(await loadCached(), fresh);
    await _save(snap);
    return snap;
  }

  /// Tries a live fetch; on any failure returns [fallback] (never throws).
  Future<RateSnapshot> refresh(RateSnapshot fallback) async {
    try {
      return await fetch();
    } catch (_) {
      return fallback;
    }
  }

  /// Keeps yesterday's table as the baseline for the day change: when the
  /// saved rates are from an earlier local day they become the previous
  /// snapshot; on the same day the existing baseline is kept as it is.
  RateSnapshot _rotate(RateSnapshot? old, RateSnapshot fresh) {
    if (old == null) return fresh;
    final oldAt = old.fetchedAt!.toLocal();
    if (_day(oldAt).isBefore(_day(fresh.fetchedAt!.toLocal()))) {
      return fresh.withPrevious(
        old.unitsPerCad,
        old.apiDate ?? _isoDay(oldAt.millisecondsSinceEpoch ~/ 1000),
      );
    }
    return fresh.withPrevious(old.previousUnitsPerCad, old.previousDate);
  }

  Future<void> _save(RateSnapshot s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        cacheKey,
        jsonEncode({
          'rates': {
            for (final e in s.unitsPerCad.entries)
              if (e.key != 'CAD') e.key: e.value,
          },
          'date': s.apiDate,
          'fetchedAt': s.fetchedAt!.millisecondsSinceEpoch,
          if (s.previousUnitsPerCad != null) ...{
            'prevRates': {
              for (final e in s.previousUnitsPerCad!.entries)
                if (e.key != 'CAD') e.key: e.value,
            },
            'prevDate': s.previousDate,
          },
        }),
      );
    } catch (_) {
      // A failed save only costs the offline copy.
    }
  }

  static Map<String, double> _ratesFrom(Object? raw) {
    final map = raw as Map<String, dynamic>;
    return {
      for (final e in map.entries)
        if ((e.value as num) > 0) e.key: (e.value as num).toDouble(),
    };
  }
}
