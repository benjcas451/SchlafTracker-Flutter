import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';
import 'texte/lizenzen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(schriftLizenz);

  // Erster Start: Betriebsart „Lokal“, leere Datenbank, keine Vorgaben.
  final AppSettings einstellungen = await AppSettings.laden();
  final AppState state = AppState(einstellungen);
  unawaited(state.laden());

  runApp(SchlafApp(einstellungen: einstellungen, state: state));
}
