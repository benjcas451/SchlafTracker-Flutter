import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  schriftLizenzAnmelden();

  // Erster Start: Betriebsart „Lokal“, leere Datenbank, keine Vorgaben.
  final AppSettings einstellungen = await AppSettings.laden();
  final AppState state = AppState(einstellungen);
  unawaited(state.laden());

  runApp(SchlafApp(einstellungen: einstellungen, state: state));
}

/// Die Lizenz der Schrift Figtree (SIL OFL) erscheint unter
/// „Einstellungen → Lizenzen“.
void schriftLizenzAnmelden([AssetBundle? bundle]) {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const <String>[
      'Figtree',
    ], await (bundle ?? rootBundle).loadString('assets/fonts/OFL.txt'));
  });
}
