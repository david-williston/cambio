import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

/// Makes the bundled fonts' licences show up on the app's licences page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Nunito',
    ], await rootBundle.loadString('assets/fonts/OFL-Nunito.txt'));
    yield LicenseEntryWithLineBreaks([
      'Noto Color Emoji',
    ], await rootBundle.loadString('assets/fonts/OFL-NotoColorEmoji.txt'));
  });
}
