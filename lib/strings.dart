/// All user-facing text in one place (English only for v0.1).
class Strings {
  static const showExact = 'show the exact amount';
  static const flipAll = 'show every amount exact or rounded';
  static const appName = 'Cambio';
  static const siteUrl = 'https://david-williston.github.io/cambio/';
  static const tagline = 'currency converter';
  static const openSite = 'open the Cambio website';
  static const updateAvailable = 'Update available';
  static const checkForUpdate = 'Check for an update';
  static const checking = 'Checking…';
  static const upToDate = 'Up to date';
  static const checkFailed = "Can't check";
  static const swap = 'Swap currencies';
  static const swapsSides = 'swaps sides';
  static const pickHome = 'Your currency';
  static const pickForeign = 'Travel currency';
  static const changeCurrency = 'Change currency';
  static const openCalculator = 'Calculator';
  static const done = 'Done';
  static const enterAmount = 'Tap to enter';
  static const tooBig = 'Too big';
  static const clear = 'Clear';
  static const backspace = 'Delete';
  static const plus = 'plus';
  static const minus = 'minus';
  static const times = 'times';
  static const divide = 'divided by';
  static const equals = 'equals';
  static const roughly = 'approximately equals';

  static const adMaker = 'From the maker of Cambio';
  static const adName = 'straycats.love';
  static const adTagline =
      'An open-source, non-profit project to make caring for cats easier.';
  static const adUrl = 'https://straycats.love/?ref=cambio';

  static const reportProblem = 'Report a problem';
  static const suggestIdea = 'Suggest an idea';

  static const emailDeveloper = 'Email the developer';
  static const feedbackEmail = 'davidjdwilliston@gmail.com';
  static const feedbackSubject = 'Cambio feedback';
  static const copy = 'Copy';
  static const noMailApp = 'No email app found: $feedbackEmail';

  static const approxOffline = 'Approximate rates (offline)';

  /// "Rates from ExchangeRate-API · 30 Nov" (the attribution its terms require: "Rates
  /// by Exchange Rate API", exchangerate-api.com).
  static String rateSource(String date) => date.isEmpty
      ? 'Rates from ExchangeRate-API'
      : 'Rates from ExchangeRate-API · $date';

  /// Spoken summary of the ticker: "Rates against CAD: JPY 111.8, up 0.3%".
  static String tickerSummary(String home, String items) =>
      'Rates against 1 $home: $items';
  static String tickerItem(String code, String rate, String change) =>
      change.isEmpty ? '$code $rate' : '$code $rate, $change';
  static String up(String pct) => 'up $pct';
  static String down(String pct) => 'down $pct';
  static const unchanged = 'unchanged';

  /// Added to the rate line when the saved rate is old.
  static String savedAgo(String ago) => 'saved $ago ago';

  static String minutes(int n) => n == 1 ? '1 minute' : '$n minutes';
  static String hours(int n) => n == 1 ? '1 hour' : '$n hours';
  static String days(int n) => n == 1 ? '1 day' : '$n days';
}
