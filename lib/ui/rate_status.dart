import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../data/rate_repository.dart';
import '../strings.dart';

/// The ticker's note between the currencies: where the rates come from, plus
/// "saved N ago" when they are from an earlier local day.
String rateProvenance(RateSnapshot s, DateTime now) {
  final at = s.fetchedAt;
  if (s.source == RateSource.bundled || at == null) {
    return Strings.approxOffline;
  }
  final date = s.apiDate == null ? '' : _day(DateTime.parse(s.apiDate!));
  var line = Strings.rateSource(date);
  if (_startOfDay(at).isBefore(_startOfDay(now))) {
    line += ' · ${Strings.savedAgo(_ago(now.difference(at)))}';
  }
  return line;
}

/// 1 home in foreign, with sensible precision: 111.8, 13.79, 0.7100.
String formatRate(double r) {
  if (r >= 100) return NumberFormat('#,##0.0', 'en').format(r);
  if (r >= 1) return NumberFormat('#,##0.00', 'en').format(r);
  if (r <= 0 || !r.isFinite) return '0';
  // Three significant digits below 1.
  final lead = (-(math.log(r) / math.ln10)).ceil(); // 0.71 -> 1, 0.0089 -> 3
  return r.toStringAsFixed(lead + 2);
}

/// Day change as shown in the ticker: "▲0.3%", "▼0.1%", or null for "—"
/// (no history, or under 0.05%).
({String arrow, String text})? formatChange(double? pct) {
  if (pct == null || pct.abs() < 0.05) return null;
  final text = '${pct.abs().toStringAsFixed(pct.abs() >= 10 ? 0 : 1)}%';
  return (arrow: pct > 0 ? '▲' : '▼', text: text);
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
