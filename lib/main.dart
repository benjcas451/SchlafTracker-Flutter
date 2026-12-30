import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'settings/app_settings.dart';
import 'state/app_state.dart';
import 'texte/lizenzen.dart';
import 'uhr/uhr_bruecke.dart';
import 'uhr/uhr_kanal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(schriftLizenz);

  // Erster Start: Betriebsart „Lokal“, leere Datenbank, keine Vorgaben.
  final AppSettings einstellungen = await AppSettings.laden();
  final AppState state = AppState(einstellungen);
  unawaited(state.laden());

  // Die Uhr-Apps fragen über das Handy; was sie tippen, erscheint sofort hier.
  unawaited(UhrKanal.verbinden(UhrBruecke(state)));

  runApp(SchlafApp(einstellungen: einstellungen, state: state));
}

/// Einstieg ohne Oberfläche: Fragt eine Uhr, während die App nicht läuft,
/// startet der native Teil nur diesen Einstieg (`UhrZentrale.kt`,
/// `UhrZentrale.swift`). Er beantwortet Anfragen mit denselben Einstellungen
/// und demselben Zustand wie die App und endet, wenn niemand mehr fragt.
@pragma('vm:entry-point')
Future<void> uhrMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppSettings einstellungen = await AppSettings.laden();
  final AppState state = AppState(einstellungen);
  await UhrKanal.verbinden(UhrBruecke(state, ohneOberflaeche: true));
}
