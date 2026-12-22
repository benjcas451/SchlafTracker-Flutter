/// Bausteine der Erklärtexte „Aufbau API“ und „Aufbau Datenbank“.
library;

/// Ein Absatz eines Erklärtexts.
class ErklaerAbsatz {
  const ErklaerAbsatz(this.text, {required this.istCode});

  final String text;

  /// Beispiel (JSON) oder Befehl (SQL): Die Ansicht setzt ihn in einer
  /// Schrift fester Breite.
  final bool istCode;
}

/// Ein Abschnitt eines Erklärtexts: Überschrift und Text. Absätze sind durch
/// Leerzeilen getrennt.
class ErklaerAbschnitt {
  const ErklaerAbschnitt(this.titel, this.text);

  /// `null`: einleitender Text ohne Überschrift.
  final String? titel;
  final String text;

  static final RegExp _code = RegExp(r'^(\{|CREATE TABLE |ALTER TABLE )');

  List<ErklaerAbsatz> get absaetze => <ErklaerAbsatz>[
    for (final String absatz in text.split('\n\n'))
      ErklaerAbsatz(absatz, istCode: _code.hasMatch(absatz)),
  ];
}

/// Der ganze Text am Stück, zum Lesen, Kopieren und Prüfen.
String erklaerText(List<ErklaerAbschnitt> abschnitte) => <String>[
  for (final ErklaerAbschnitt a in abschnitte) ...<String>[?a.titel, a.text],
].join('\n\n');
