import 'package:flutter/services.dart';

/// Liefert zu einem Zeitraum (`7t`, `30t`, `6m`, `1j`) das rohe JSON einer
/// Antwort nach dem Verlauf-Vertrag.
typedef VerlaufLader = Future<String> Function(String zeitraum);

/// Ablage der fest mitgelieferten, erfundenen Beispielantworten für den
/// lokalen Modus. Die Dateien gehören in `pubspec.yaml` unter `assets`.
String verlaufBeispielPfad(String zeitraum) =>
    'assets/verlauf/schlaf-$zeitraum.json';

/// Lädt die Beispielantwort aus den Assets der App.
VerlaufLader verlaufAusAssets([AssetBundle? bundle]) =>
    (String zeitraum) =>
        (bundle ?? rootBundle).loadString(verlaufBeispielPfad(zeitraum));
