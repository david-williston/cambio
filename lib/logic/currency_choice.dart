import 'package:shared_preferences/shared_preferences.dart';

import '../data/currencies.dart';

/// The saved home and foreign currency codes.
class CurrencyChoice {
  static const homeKey = 'home_currency';
  static const foreignKey = 'foreign_currency';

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
}
