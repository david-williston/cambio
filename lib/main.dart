import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/rate_repository.dart';
import 'data/update_check.dart';
import 'fonts.dart';
import 'logic/rate_controller.dart';
import 'strings.dart';
import 'ui/home_screen.dart';
import 'ui/phone_column.dart';

void main() {
  registerFontLicenses();
  runApp(const CambioApp());
}

class CambioApp extends StatefulWidget {
  const CambioApp({super.key, this.repository, this.updates});

  /// Injectable for tests; defaults to the live ExchangeRate-API source.
  final RateRepository? repository;

  /// Injectable for tests; defaults to asking Cambio's website.
  final UpdateCheck? updates;

  @override
  State<CambioApp> createState() => _CambioAppState();
}

class _CambioAppState extends State<CambioApp> {
  late final RateController _rates = RateController(
    widget.repository ?? RateRepository(),
  );

  @override
  void dispose() {
    _rates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: Strings.appName,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en')],
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF2E7D5B),
      useMaterial3: true,
      fontFamily: 'Nunito',
      // Phones have flag emoji; in a browser they come from our own font, so
      // nothing is fetched from Google.
      fontFamilyFallback: kIsWeb ? const ['Cambio Flags'] : null,
    ),
    builder: kIsWeb ? (_, child) => PhoneColumn(child: child!) : null,
    home: HomeScreen(rates: _rates, updates: widget.updates ?? UpdateCheck()),
  );
}
