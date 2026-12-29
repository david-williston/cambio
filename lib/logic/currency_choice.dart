import 'package:shared_preferences/shared_preferences.dart';

import '../data/currencies.dart';

/// The saved home and foreign currency codes, and the recently used ones.
class CurrencyChoice {
  static const homeKey = 'home_currency';
  static const foreignKey = 'foreign_currency';
  static const recentKey = 'recent_currencies';

  /// How many recently used currencies the picker keeps on top.
  static const maxRecent = 4;

  /// The saved pair, or CAD and JPY. Unknown or equal codes are ignored.
  static Future<(CurrencyInfo, CurrencyInfo)> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final h = currencies[prefs.getString(homeKey)];
      final f = currencies[prefs.getString(foreignKey)];
      if (h != null && f != null && h.code != f.code) return (h, f);
    } catch (_) {
      // Fall through to the default.
    }
    return (cad, jpy);
  }

  static Future<void> save(CurrencyInfo home, CurrencyInfo foreign) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(homeKey, home.code);
      await prefs.setString(foreignKey, foreign.code);
    } catch (_) {
      // A failed save only costs the remembered choice.
    }
  }

  /// The codes used last, newest first. Unknown codes are dropped.
  static Future<List<String>> loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return [
        for (final code in prefs.getStringList(recentKey) ?? const <String>[])
          if (currencies.containsKey(code)) code,
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveRecent(List<String> recent) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(recentKey, recent);
    } catch (_) {
      // A failed save only costs the remembered order.
    }
  }

  /// [codes] without repeats, cut to the newest [maxRecent].
  static List<String> newest(Iterable<String> codes) =>
      codes.toSet().take(maxRecent).toList();

  /// Every currency for the picker: [recent] codes first, in that order, then
  /// the rest by name.
  static List<CurrencyInfo> ordered(List<String> recent) => [
    for (final code in recent) ?currencies[code],
    ...currencies.values.where((c) => !recent.contains(c.code)).toList()
      ..sort((a, b) => a.name.compareTo(b.name)),
  ];
}
