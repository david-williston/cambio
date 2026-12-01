import 'package:intl/intl.dart';

import '../data/rate_repository.dart';
import '../strings.dart';

/// The one-line, quiet description of where the rate comes from. "saved N
/// ago" is added only when the rates are from an earlier local day.
String rateStatus(RateSnapshot s, String home, String foreign, DateTime now) {
  final at = s.fetchedAt;
  if (s.source == RateSource.bundled || at == null) {
    return Strings.approxOffline;
  }
  var from = home, to = foreign, r = s.rate(home, foreign);
  if (r < 1) {
    // Read it the friendly way round: 1 CAD = 111.8 JPY, not 1 JPY = 0.0089.
    from = foreign;
    to = home;
    r = s.rate(foreign, home);
  }
  final date = s.apiDate == null ? '' : _day(DateTime.parse(s.apiDate!));
  var line = Strings.rateLine(
    from,
    NumberFormat(r < 10 ? '#,##0.00' : '#,##0.0', 'en').format(r),
    to,
    date,
  );
  if (_startOfDay(at).isBefore(_startOfDay(now))) {
    line += ' · ${Strings.savedAgo(_ago(now.difference(at)))}';
  }
  return line;
}

DateTime _startOfDay(DateTime t) {
  final l = t.toLocal();
  return DateTime(l.year, l.month, l.day);
}

String _ago(Duration d) {
  if (d.inDays >= 1) return Strings.days(d.inDays);
  if (d.inHours >= 1) return Strings.hours(d.inHours);
  return Strings.minutes(d.inMinutes < 1 ? 1 : d.inMinutes);
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

String _day(DateTime d) => '${d.day} ${_months[d.month - 1]}';
