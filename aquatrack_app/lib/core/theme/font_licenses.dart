import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registers SIL Open Font License notices for the bundled font families with
/// Flutter's [LicenseRegistry] so they appear on the app's license screen.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    final beVietnamLicense = await rootBundle.loadString(
      'assets/fonts/be_vietnam_pro/OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(
      const <String>['Be Vietnam Pro'],
      beVietnamLicense,
    );

    final bricolageLicense = await rootBundle.loadString(
      'assets/fonts/bricolage_grotesque/OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(
      const <String>['Bricolage Grotesque'],
      bricolageLicense,
    );
  });
}
