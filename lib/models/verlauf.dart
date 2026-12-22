/// Verlauf-Vertrag, Version 1 (`action=verlauf`): Der Server rechnet alle
/// Zahlen aus, die App zeichnet nur. Beschreibung: `docs/verlauf-vertrag.md`
/// im DesignGuide. Der Vertrag wächst nur additiv; Unbekanntes wird überlesen.
library;

import 'dart:convert';

String _text(Object? roh) => roh is String ? roh : '';

/// Zahl oder Zahl als Text; alles andere (auch „unendlich“) ist kein Wert.
double? _kommazahl(Object? roh) {
  final double? zahl = switch (roh) {
    final num n => n.toDouble(),
    final String s => double.tryParse(s.trim().replaceAll(',', '.')),
    _ => null,
  };
  return zahl != null && zahl.isFinite ? zahl : null;
}

List<Map<String, dynamic>> _objekte(Object? roh) => <Map<String, dynamic>>[
  if (roh is List)
    for (final Object? e in roh)
      if (e is Map) e.cast<String, dynamic>(),
];

/// Die Antwort trägt eine andere `version` als die, die diese App versteht
/// (meist eine neuere): Die Oberfläche bittet dann um ein Update der App.
class VerlaufVersionFehler extends FormatException {
  const VerlaufVersionFehler(this.version)
    : super('Verlauf in unbekannter Version');

  /// Was in `version` stand.
  final Object? version;
}

/// Die erlaubten Zeiträume des Schläfchen-Trackers.
const List<String> verlaufZeitraeume = <String>['7t', '30t', '6m', '1j'];

enum VerlaufArt { balken, kurve, kreis, unbekannt }

/// Ein Bündel der Achse (Tag, Woche oder Monat), von alt nach neu.
class VerlaufAchse {
  const VerlaufAchse({
    required this.von,
    required this.bis,
    required this.label,
    required this.lang,
    required this.teilweise,
  });

  factory VerlaufAchse.fromJson(Map<String, dynamic> json) => VerlaufAchse(
    von: _text(json['von']),
    bis: _text(json['bis']),
    label: _text(json['label']),
    lang: _text(json['lang']),
    teilweise: json['teilweise'] == true,
  );

  final String von;
  final String bis;

  /// Kurze Beschriftung („Mo“, „7.11.“, „KW 48“, „Nov“).
  final String label;

  /// Ausgeschrieben für Hinweis und Tabelle.
  final String lang;

  /// Laufende Woche bzw. laufender Monat.
  final bool teilweise;
}

/// Kennzahl über den Diagrammen.
class VerlaufKennzahl {
  const VerlaufKennzahl({
    required this.name,
    required this.wert,
    required this.einheit,
  });

  factory VerlaufKennzahl.fromJson(Map<String, dynamic> json) {
    final Object? wert = json['wert'];
    return VerlaufKennzahl(
      name: _text(json['name']),
      wert: wert is num || wert is String ? wert : null,
      einheit: _text(json['einheit']),
    );
  }

  final String name;

  /// Zahl, Text oder `null` (kein Wert).
  final Object? wert;

  final String einheit;
}

/// Zeitgetreuer Messpunkt (`t`: `JJJJ-MM-TT` oder `JJJJ-MM-TTThh:mm`, Berliner Zeit).
class VerlaufPunkt {
  const VerlaufPunkt({required this.t, required this.w});

  final String t;
  final double w;
}

class VerlaufReihe {
  const VerlaufReihe({
    required this.id,
    required this.name,
    required this.farbe,
    required this.werte,
    required this.hervorheben,
    required this.hervorhebenName,
    required this.punkte,
  });

  factory VerlaufReihe.fromJson(Map<String, dynamic> json) {
    final Object? werte = json['werte'];
    final Object? hervorheben = json['hervorheben'];
    final String hervorhebenName = _text(json['hervorheben_name']);
    return VerlaufReihe(
      id: _text(json['id']),
      name: _text(json['name']),
      farbe: _text(json['farbe']),
      werte: <double?>[
        if (werte is List)
          for (final Object? w in werte) _kommazahl(w),
      ],
      hervorheben: hervorheben is List
          ? <bool>[for (final Object? h in hervorheben) h == true]
          : null,
      hervorhebenName: hervorhebenName.isEmpty ? null : hervorhebenName,
      punkte: <VerlaufPunkt>[
        for (final Map<String, dynamic> p in _objekte(json['punkte']))
          if (_kommazahl(p['w']) != null && _text(p['t']).isNotEmpty)
            VerlaufPunkt(t: _text(p['t']), w: _kommazahl(p['w'])!),
      ],
    );
  }

  final String id;
  final String name;

  /// Token-Name (`data-1` … `data-6`), kein Farbwert.
  final String farbe;

  /// Ein Wert je Bündel der Achse; `null` ist eine Lücke.
  final List<double?> werte;

  /// Optional, gleich lang wie [werte].
  final List<bool>? hervorheben;

  /// Optional: wofür die Hervorhebung steht („Ziel erreicht“), für die
  /// Legende.
  final String? hervorhebenName;

  /// Nur bei zeitgetreuen Kurven.
  final List<VerlaufPunkt> punkte;
}

/// Waagerechte Hilfslinie.
class VerlaufLinie {
  const VerlaufLinie({required this.wert, required this.name});

  final double wert;
  final String name;
}

class VerlaufSegment {
  const VerlaufSegment({
    required this.id,
    required this.name,
    required this.farbe,
    required this.wert,
  });

  final String id;
  final String name;
  final String farbe;
  final double wert;
}

class VerlaufDiagramm {
  const VerlaufDiagramm({
    required this.id,
    required this.art,
    required this.titel,
    required this.einheit,
    required this.gestapelt,
    required this.zeitgetreu,
    required this.reihen,
    required this.linie,
    required this.segmente,
  });

  factory VerlaufDiagramm.fromJson(Map<String, dynamic> json) {
    final Object? linie = json['linie'];
    final double? linienWert = linie is Map ? _kommazahl(linie['wert']) : null;
    return VerlaufDiagramm(
      id: _text(json['id']),
      art: switch (json['art']) {
        'balken' => VerlaufArt.balken,
        'kurve' => VerlaufArt.kurve,
        'kreis' => VerlaufArt.kreis,
        _ => VerlaufArt.unbekannt,
      },
      titel: _text(json['titel']),
      einheit: _text(json['einheit']),
      gestapelt: json['gestapelt'] == true,
      zeitgetreu: json['achse'] == 'zeit',
      reihen: <VerlaufReihe>[
        for (final Map<String, dynamic> r in _objekte(json['reihen']))
          VerlaufReihe.fromJson(r),
      ],
      linie: linie is Map && linienWert != null
          ? VerlaufLinie(wert: linienWert, name: _text(linie['name']))
          : null,
      segmente: <VerlaufSegment>[
        // Segmente ohne Wert fehlen laut Vertrag; kommt doch eines, zählt
        // es nicht mit.
        for (final Map<String, dynamic> s in _objekte(json['segmente']))
          if (_kommazahl(s['wert']) case final double wert when wert > 0)
            VerlaufSegment(
              id: _text(s['id']),
              name: _text(s['name']),
              farbe: _text(s['farbe']),
              wert: wert,
            ),
      ],
    );
  }

  /// Beim Schlaf: `schlaf`, `unterbrechungen`, `laengster`, `gruende`.
  final String id;
  final VerlaufArt art;

  /// Eine Art, die diese App zeichnen kann. Andere werden übersprungen.
  bool get bekannt => art != VerlaufArt.unbekannt;

  final String titel;
  final String einheit;

  /// Balken: Reihen übereinander statt nebeneinander.
  final bool gestapelt;

  /// Kurve mit echter Zeitachse (`reihen[].punkte` statt `werte`).
  final bool zeitgetreu;

  final List<VerlaufReihe> reihen;
  final VerlaufLinie? linie;

  /// Nur beim Kreis. Leer heißt: keine Daten im Zeitraum.
  final List<VerlaufSegment> segmente;
}

class Verlauf {
  const Verlauf({
    required this.version,
    required this.app,
    required this.zeitraum,
    required this.zeitzone,
    required this.von,
    required this.bis,
    required this.buendel,
    required this.achse,
    required this.zusammenfassung,
    required this.diagramme,
  });

  /// Wirft [VerlaufVersionFehler] (eine [FormatException]), wenn die Version
  /// nicht 1 ist.
  factory Verlauf.fromJson(Map<String, dynamic> json) {
    final Object? version = json['version'];
    if (version != null && version != 1) {
      throw VerlaufVersionFehler(version);
    }
    return Verlauf(
      version: 1,
      app: _text(json['app']),
      zeitraum: _text(json['zeitraum']),
      zeitzone: json['zeitzone'] is String
          ? json['zeitzone'] as String
          : 'Europe/Berlin',
      von: _text(json['von']),
      bis: _text(json['bis']),
      buendel: _text(json['buendel']),
      achse: <VerlaufAchse>[
        for (final Map<String, dynamic> a in _objekte(json['achse']))
          VerlaufAchse.fromJson(a),
      ],
      zusammenfassung: <VerlaufKennzahl>[
        for (final Map<String, dynamic> k in _objekte(json['zusammenfassung']))
          VerlaufKennzahl.fromJson(k),
      ],
      diagramme: <VerlaufDiagramm>[
        for (final Map<String, dynamic> d in _objekte(json['diagramme']))
          VerlaufDiagramm.fromJson(d),
      ],
    );
  }

  /// Liest das rohe JSON, das `SchlafService.verlauf` liefert.
  /// Wirft [FormatException], wenn es kein JSON-Objekt ist.
  factory Verlauf.ausText(String text) {
    final Object? roh = jsonDecode(text);
    if (roh is! Map) {
      throw const FormatException('Verlauf: JSON-Objekt erwartet');
    }
    return Verlauf.fromJson(roh.cast<String, dynamic>());
  }

  final int version;
  final String app;
  final String zeitraum;
  final String zeitzone;

  /// Erster und letzter Kalendertag (Berlin), `JJJJ-MM-TT`.
  final String von;
  final String bis;

  /// `tag`, `woche`, `monat` oder `kein`.
  final String buendel;

  final List<VerlaufAchse> achse;
  final List<VerlaufKennzahl> zusammenfassung;
  final List<VerlaufDiagramm> diagramme;

  VerlaufDiagramm? diagramm(String id) {
    for (final VerlaufDiagramm d in diagramme) {
      if (d.id == id) return d;
    }
    return null;
  }
}
