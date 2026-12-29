import 'dart:convert';

import 'package:http/http.dart' as http;

/// Asks Cambio's website which version is out. The web build there always comes
/// with a version.json, so there is nothing extra to publish.
class UpdateCheck {
  UpdateCheck({http.Client? client}) : _client = client ?? http.Client();

  static final endpoint = Uri.https(
    'david-williston.github.io',
    '/cambio/app/version.json',
  );

  final http.Client _client;

  /// Whether the website has a newer version than [current]. Null when it can't
  /// tell, such as offline.
  Future<bool?> isNewerThan(String current) async {
    try {
      final res = await _client
          .get(endpoint)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final latest = (jsonDecode(res.body) as Map)['version'] as String;
      return compare(latest, current) > 0;
    } catch (_) {
      return null;
    }
  }

  /// Compares "1.10.0" and "1.9.0" number by number.
  static int compare(String a, String b) {
    final x = a.split('.').map(int.parse).toList();
    final y = b.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      if (x[i] != y[i]) return x[i].compareTo(y[i]);
    }
    return 0;
  }
}

/// What the button beside the name says.
enum UpdateState {
  /// The version number.
  idle,
  checking,

  /// For a moment after a press.
  upToDate,
  failed,

  /// Stays until the app is updated.
  available,
}
