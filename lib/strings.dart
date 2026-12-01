/// All user-facing text in one place (English only for v0.1).
class Strings {
  static const appName = 'Cambio';
  static const swap = 'Swap currencies';
  static const swapsSides = 'swaps sides';
  static const pickHome = 'Your currency';
  static const pickForeign = 'Travel currency';
  static const changeCurrency = 'Change currency';
  static const hidePad = 'Hide keypad';
  static const done = 'Done';
  static const enterAmount = 'Tap to enter';

  static const approxOffline = 'Approximate rate (offline)';

  /// "1 CAD = 111.8 JPY · ExchangeRate-API, 30 Nov" (the attribution its
  /// terms require: "Rates by Exchange Rate API", exchangerate-api.com).
  static String rateLine(
    String home,
    String rate,
    String foreign,
    String date,
  ) => '1 $home = $rate $foreign · ExchangeRate-API, $date';

  /// Added to the rate line when the saved rate is old.
  static String savedAgo(String ago) => 'saved $ago ago';

  static String minutes(int n) => n == 1 ? '1 minute' : '$n minutes';
  static String hours(int n) => n == 1 ? '1 hour' : '$n hours';
  static String days(int n) => n == 1 ? '1 day' : '$n days';
}
