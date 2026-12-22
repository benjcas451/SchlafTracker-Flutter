import 'package:material_ui/material_ui.dart';

import '../models/eintrag.dart';
import '../widgets/mh.dart';
import 'bearbeiten_screen.dart';
import 'einstellungen_screen.dart';
import 'erklaerung_screen.dart';
import '../texte/erklaerung.dart';

/// Öffnet die Einstellungen. Sie sind von überall erreichbar, auch ohne
/// Verbindung und ohne geladenen Stand.
Future<void> oeffneEinstellungen(BuildContext context) => Navigator.of(context)
    .push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => const EinstellungenScreen(),
      ),
    );

/// Öffnet „Schlaf nachtragen“ (ohne [eintrag]) oder „Schlaf bearbeiten“ und
/// zeigt danach die Meldung des Dialogs („Gespeichert“, „Gelöscht“).
Future<void> oeffneBearbeiten(BuildContext context, {Eintrag? eintrag}) async {
  final String? meldung = await Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (BuildContext _) => BearbeitenScreen(eintrag: eintrag),
    ),
  );
  if (meldung != null && context.mounted) mhToast(context, meldung);
}

/// Öffnet einen Erklärtext („Aufbau API“, „Aufbau Datenbank“).
Future<void> oeffneErklaerung(
  BuildContext context, {
  required String titel,
  required List<ErklaerAbschnitt> abschnitte,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (BuildContext _) =>
        ErklaerungScreen(titel: titel, abschnitte: abschnitte),
  ),
);
