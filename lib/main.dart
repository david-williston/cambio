import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'fonts.dart';
import 'strings.dart';
import 'ui/home_screen.dart';

void main() {
  registerFontLicenses();
  runApp(const CambioApp());
}

class CambioApp extends StatelessWidget {
  const CambioApp({super.key});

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
    ),
    home: const HomeScreen(),
  );
}
