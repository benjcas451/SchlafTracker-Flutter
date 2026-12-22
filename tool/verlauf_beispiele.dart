/// Erzeugt die erfundenen Beispielantworten für den Verlauf im lokalen Modus:
/// `assets/verlauf/schlaf-7t.json`, `-30t`, `-6m` und `-1j` nach dem
/// Verlauf-Vertrag Version 1 (`docs/verlauf-vertrag.md`).
///
/// Es sind KEINE echten Daten. Das Skript denkt sich für ein Baby ein halbes
/// Jahr Schlaf aus (Nächte mit Unterbrechungen, Tagschläfchen) und wertet ihn
/// so aus wie der Server (`verlauf_def.php` und `lib/verlauf.php`): dieselben
/// Diagramme, Namen, Farben, Bündel und Rundungen. Zufallsstart und Stichtag
/// stehen fest, deshalb kommt bei jedem Lauf dasselbe heraus; ein Test
/// vergleicht die Dateien im Repo mit dem Ergebnis.
///
/// Aufruf: `dart run tool/verlauf_beispiele.dart`
///
/// Alle Zeiten hier sind Berliner Wanduhr (als `DateTime.utc` abgelegt). Die
/// Stunde der Zeitumstellung bleibt außer Acht; für Beispielzahlen reicht das.
library;

import 'dart:convert';
import 'dart:io';

/// Gedachter Abruf: Sonntagmorgen, das Baby ist nach der Nacht wach. Der
/// laufende Tag ist damit wie beim Server noch unvollständig (`teilweise`).
final DateTime stichzeit = DateTime.utc(2026, 12, 6, 8, 15);

/// Tag des ersten Eintrags. Bündel davor sind Lücken (`null`).
final DateTime ersterTag = DateTime.utc(2026, 6, 24);

const int _zufallsstart = 20261206;

const List<String> zeitraeume = <String>['7t', '30t', '6m', '1j'];

const List<String> _wochentage = <String>[
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

const List<String> _monate = <String>[
  'Januar',
  'Februar',
  'März',
  'April',
  'Mai',
  'Juni',
  'Juli',
  'August',
  'September',
  'Oktober',
  'November',
  'Dezember',
];

/// Gründe der Unterbrechungen: Schlüssel, Name und Farbrolle wie beim Server.
const List<(String, String, String)> _gruende = <(String, String, String)>[
  ('stillen', 'Stillen', 'data-1'),
  ('windel', 'Windel', 'data-2'),
  ('sonstiges', 'Sonstiges', 'data-5'),
];

/// Eigener kleiner Zufallsgenerator (linearer Kongruenzgenerator), damit das
/// Ergebnis nicht von der Dart-Version abhängt.
class _Zufall {
  _Zufall(this._zustand);

  int _zustand;

  /// Gleichverteilt in [0, 1).
  double naechste() {
    _zustand = (1664525 * _zustand + 1013904223) & 0xFFFFFFFF;
    return (_zustand >> 8) / 0x1000000;
  }

  /// Ganze Zahl von [von] bis einschließlich [bis].
  int zwischen(int von, int bis) =>
      von + (naechste() * (bis - von + 1)).floor();

  bool trifft(double wahrscheinlichkeit) => naechste() < wahrscheinlichkeit;
}

/// Ein erfundener Schlaf mit den drei Zählern.
class _Schlaf {
  const _Schlaf(this.beginn, this.ende, this.zaehler);

  final DateTime beginn;
  final DateTime ende;

  /// Unterbrechungen je Grund (`stillen`, `windel`, `sonstiges`).
  final Map<String, int> zaehler;

  /// Nachtschlaf beginnt zwischen 19:00 und 05:59.
  bool get nacht => beginn.hour >= 19 || beginn.hour < 6;

  /// Tag des Beginns, bei Beginn vor 06:00 der Vortag.
  DateTime get bezugstag =>
      _tag(beginn.hour < 6 ? beginn.subtract(const Duration(days: 1)) : beginn);

  int get minuten => ende.difference(beginn).inMinutes;

  /// Minuten je Kalendertag, an Mitternacht geteilt.
  Map<DateTime, int> get minutenJeTag {
    final Map<DateTime, int> teile = <DateTime, int>{};
    DateTime von = beginn;
    while (von.isBefore(ende)) {
      final DateTime mitternacht = _tag(von).add(const Duration(days: 1));
      final DateTime bis = mitternacht.isBefore(ende) ? mitternacht : ende;
      teile[_tag(von)] = bis.difference(von).inMinutes;
      von = bis;
    }
    return teile;
  }
}

/// Ein Bündel der Achse.
class _Buendel {
  const _Buendel(this.von, this.bis, this.label, this.lang, this.teilweise);

  final DateTime von;
  final DateTime bis;
  final String label;
  final String lang;
  final bool teilweise;
}

DateTime _tag(DateTime t) => DateTime.utc(t.year, t.month, t.day);

String _zwei(int zahl) => zahl.toString().padLeft(2, '0');

String _iso(DateTime t) => '${t.year}-${_zwei(t.month)}-${_zwei(t.day)}';

String _tagMonat(DateTime t) => '${_zwei(t.day)}.${_zwei(t.month)}.';

/// Kalenderwoche nach ISO 8601 für einen Montag.
int _kalenderwoche(DateTime montag) {
  final DateTime donnerstag = montag.add(const Duration(days: 3));
  final int tagImJahr = donnerstag
      .difference(DateTime.utc(donnerstag.year))
      .inDays;
  return tagImJahr ~/ 7 + 1;
}

/// Auf eine Nachkommastelle, wie `round($wert, 1)` beim Server.
double _runden(double wert) => (wert * 10).round() / 10;

/// Denkt sich den Schlaf vom ersten Tag bis zum Morgen des Stichtags aus.
/// Mit dem Alter werden die Nächte ruhiger und die Tagschläfchen weniger.
List<_Schlaf> _ausdenken() {
  final _Zufall zufall = _Zufall(_zufallsstart);
  final DateTime heute = _tag(stichzeit);
  final int tage = heute.difference(ersterTag).inDays;
  final List<_Schlaf> alle = <_Schlaf>[];

  DateTime um(DateTime tag, int minuteDesTages) =>
      tag.add(Duration(minutes: minuteDesTages));

  for (int i = 0; i < tage; i++) {
    final DateTime tag = ersterTag.add(Duration(days: i));
    final double alter = i / tage; // 0 = erster Tag, 1 = Stichtag

    // Tagschläfchen: Fenster für den Beginn und Dauer in Minuten.
    final int anzahl = alter < 0.35
        ? (zufall.trifft(0.75) ? 4 : 3)
        : alter < 0.75
        ? (zufall.trifft(0.85) ? 3 : 2)
        : (zufall.trifft(0.55) ? 3 : 2);
    final List<(int, int, int, int)> plan = switch (anzahl) {
      4 => <(int, int, int, int)>[
        (500, 550, 35, 95),
        (680, 730, 45, 110),
        (850, 900, 40, 100),
        (1010, 1050, 25, 45),
      ],
      3 => <(int, int, int, int)>[
        (525, 575, 45, 100),
        (730, 780, 70, 130),
        (930, 980, 35, 75),
      ],
      _ => <(int, int, int, int)>[(555, 600, 60, 110), (790, 840, 90, 150)],
    };
    for (final (int frueh, int spaet, int kurz, int lang) in plan) {
      final DateTime beginn = um(tag, zufall.zwischen(frueh, spaet));
      final int dauer = zufall.zwischen(kurz, lang);
      alle.add(
        _Schlaf(beginn, beginn.add(Duration(minutes: dauer)), <String, int>{
          'stillen': 0,
          'windel': zufall.trifft(0.02) ? 1 : 0,
          'sonstiges': zufall.trifft(0.05) ? 1 : 0,
        }),
      );
    }

    // Nacht: abends ins Bett, am nächsten Morgen wach.
    final DateTime abends = um(tag, zufall.zwischen(1160, 1235));
    final DateTime morgens = um(
      tag.add(const Duration(days: 1)),
      zufall.zwischen(365, 435),
    );
    final double streuung = (zufall.naechste() + zufall.naechste() - 1) * 1.3;
    final int stillen = (3.2 - 2.0 * alter + streuung).round().clamp(0, 5);
    final int windel =
        (zufall.trifft(0.55 - 0.3 * alter) ? 1 : 0) +
        (zufall.trifft(0.06) ? 1 : 0);
    final int sonstiges = zufall.trifft(0.14) ? 1 : 0;

    if (zufall.trifft(0.1)) {
      // Länger wach in der Nacht: zwei Einträge, die zur selben Nacht zählen.
      final DateTime wach = um(
        tag.add(const Duration(days: 1)),
        zufall.zwischen(90, 240),
      );
      final DateTime weiter = wach.add(
        Duration(minutes: zufall.zwischen(30, 75)),
      );
      alle
        ..add(
          _Schlaf(abends, wach, <String, int>{
            'stillen': stillen ~/ 2,
            'windel': windel,
            'sonstiges': 0,
          }),
        )
        ..add(
          _Schlaf(weiter, morgens, <String, int>{
            'stillen': stillen - stillen ~/ 2,
            'windel': 0,
            'sonstiges': sonstiges,
          }),
        );
    } else {
      alle.add(
        _Schlaf(abends, morgens, <String, int>{
          'stillen': stillen,
          'windel': windel,
          'sonstiges': sonstiges,
        }),
      );
    }
  }
  return alle;
}

/// Die Bündel eines Zeitraums von alt nach neu, wie `verlauf_raster`.
(String, List<_Buendel>) _raster(String zeitraum) {
  final DateTime heute = _tag(stichzeit);
  final List<_Buendel> achse = <_Buendel>[];
  void buendel(DateTime von, DateTime bis, String label, String lang) =>
      achse.add(_Buendel(von, bis, label, lang, !bis.isBefore(heute)));

  switch (zeitraum) {
    case '7t' || '30t':
      final int n = zeitraum == '7t' ? 7 : 30;
      for (int i = n - 1; i >= 0; i--) {
        final DateTime tag = heute.subtract(Duration(days: i));
        final String wochentag = _wochentage[tag.weekday - 1];
        buendel(
          tag,
          tag,
          n == 7 ? wochentag.substring(0, 2) : '${tag.day}.${tag.month}.',
          '$wochentag, ${_tagMonat(tag)}${tag.year}',
        );
      }
      return ('tag', achse);
    case '6m':
      final DateTime montag = heute.subtract(Duration(days: heute.weekday - 1));
      for (int i = 25; i >= 0; i--) {
        final DateTime von = montag.subtract(Duration(days: i * 7));
        final DateTime bis = von.add(const Duration(days: 6));
        final String kw = 'KW ${_kalenderwoche(von)}';
        buendel(
          von,
          bis,
          kw,
          '$kw · ${_tagMonat(von)}–${_tagMonat(bis)}${bis.year}',
        );
      }
      return ('woche', achse);
    case '1j':
      for (int i = 11; i >= 0; i--) {
        final DateTime von = DateTime.utc(heute.year, heute.month - i);
        final DateTime bis = DateTime.utc(von.year, von.month + 1, 0);
        final String monat = _monate[von.month - 1];
        buendel(von, bis, monat.substring(0, 3), '$monat ${von.year}');
      }
      return ('monat', achse);
    default:
      throw ArgumentError.value(zeitraum, 'zeitraum', 'Unbekannter Zeitraum');
  }
}

/// Die Antwort des Servers für einen Zeitraum als Baum aus Listen und Maps
/// (Reihenfolge der Felder wie beim Server).
Map<String, Object?> verlaufBeispiel(String zeitraum) {
  final DateTime heute = _tag(stichzeit);
  final (String buendelArt, List<_Buendel> achse) = _raster(zeitraum);
  final DateTime von = achse.first.von;
  final int n = achse.length;

  int? index(DateTime tag) {
    if (tag.isBefore(von) || tag.isAfter(heute)) return null;
    for (int i = 0; i < n; i++) {
      if (!tag.isBefore(achse[i].von) && !tag.isAfter(achse[i].bis)) return i;
    }
    return null;
  }

  List<double> nullen() => List<double>.filled(n, 0);

  // Tag: die Summe. Woche und Monat: Durchschnitt pro Tag über die Tage seit
  // dem ersten Eintrag; Bündel davor sind Lücken.
  List<double?> proTag(List<double> summen) => <double?>[
    for (int i = 0; i < n; i++)
      () {
        final DateTime ende = achse[i].teilweise ? heute : achse[i].bis;
        if (ende.isBefore(ersterTag)) return null;
        if (buendelArt == 'tag') return _runden(summen[i]);
        final DateTime beginn = achse[i].von.isBefore(ersterTag)
            ? ersterTag
            : achse[i].von;
        return _runden(summen[i] / (ende.difference(beginn).inDays + 1));
      }(),
  ];

  final List<double> nacht = nullen();
  final List<double> tag = nullen();
  final Map<String, List<double>> naechtlich = <String, List<double>>{
    for (final (String id, _, _) in _gruende) id: nullen(),
  };
  final Map<String, int> jeGrund = <String, int>{
    for (final (String id, _, _) in _gruende) id: 0,
  };
  final Map<DateTime, int> laengsterJeTag = <DateTime, int>{};
  final Set<DateTime> naechte = <DateTime>{};
  int nachtUnterbrechungen = 0;

  for (final _Schlaf schlaf in _ausdenken()) {
    // „Schlaf pro Tag“ rechnet nach Kalendertagen …
    schlaf.minutenJeTag.forEach((DateTime kalendertag, int minuten) {
      final int? i = index(kalendertag);
      if (i != null) (schlaf.nacht ? nacht : tag)[i] += minuten / 60;
    });
    // … alles andere nach dem Bezugstag.
    final DateTime bezug = schlaf.bezugstag;
    final int? i = index(bezug);
    if (i == null) continue;
    final int bisher = laengsterJeTag[bezug] ?? 0;
    laengsterJeTag[bezug] = schlaf.minuten > bisher ? schlaf.minuten : bisher;
    schlaf.zaehler.forEach((String grund, int anzahl) {
      jeGrund[grund] = jeGrund[grund]! + anzahl;
      if (schlaf.nacht) {
        naechtlich[grund]![i] += anzahl;
        nachtUnterbrechungen += anzahl;
      }
    });
    if (schlaf.nacht) naechte.add(bezug);
  }

  // Längster Schlaf: Mittel der Tageswerte je Bündel, ohne Werte eine Lücke.
  final List<double> laengsterSumme = nullen();
  final List<int> laengsterAnzahl = List<int>.filled(n, 0);
  laengsterJeTag.forEach((DateTime bezug, int minuten) {
    final int i = index(bezug)!;
    laengsterSumme[i] += minuten / 60;
    laengsterAnzahl[i]++;
  });
  final List<double?> laengster = <double?>[
    for (int i = 0; i < n; i++)
      laengsterAnzahl[i] > 0
          ? _runden(laengsterSumme[i] / laengsterAnzahl[i])
          : null,
  ];

  final List<double> gesamt = proTag(<double>[
    for (int i = 0; i < n; i++) nacht[i] + tag[i],
  ]).whereType<double>().toList();
  final int laengsterUeberhaupt = laengsterJeTag.values.fold(
    0,
    (int bisher, int minuten) => minuten > bisher ? minuten : bisher,
  );

  Map<String, Object?> reihe(
    String id,
    String name,
    String farbe,
    List<double?> werte,
  ) => <String, Object?>{
    'id': id,
    'name': name,
    'farbe': farbe,
    'werte': werte,
  };

  final List<Map<String, Object?>> segmente = <Map<String, Object?>>[
    for (final (String id, String name, String farbe) in _gruende)
      if (jeGrund[id]! > 0)
        <String, Object?>{
          'id': id,
          'name': name,
          'farbe': farbe,
          'wert': jeGrund[id],
        },
  ];

  return <String, Object?>{
    'version': 1,
    'app': 'schlaf',
    'zeitraum': zeitraum,
    'zeitzone': 'Europe/Berlin',
    'von': _iso(von),
    'bis': _iso(heute),
    'buendel': buendelArt,
    'achse': <Map<String, Object?>>[
      for (final _Buendel b in achse)
        <String, Object?>{
          'von': _iso(b.von),
          'bis': _iso(b.bis),
          'label': b.label,
          'lang': b.lang,
          'teilweise': b.teilweise,
        },
    ],
    'zusammenfassung': <Map<String, Object?>>[
      <String, Object?>{
        'name': 'Ø Schlaf pro Tag',
        'wert': gesamt.isEmpty
            ? null
            : _runden(
                gesamt.reduce((double a, double b) => a + b) / gesamt.length,
              ),
        'einheit': 'Std.',
      },
      <String, Object?>{
        'name': 'Längster Schlaf',
        'wert': laengsterJeTag.isEmpty
            ? null
            : _runden(laengsterUeberhaupt / 60),
        'einheit': 'Std.',
      },
      <String, Object?>{
        'name': 'Ø Unterbrechungen pro Nacht',
        'wert': naechte.isEmpty
            ? null
            : _runden(nachtUnterbrechungen / naechte.length),
        'einheit': '',
      },
    ],
    'diagramme': <Map<String, Object?>>[
      <String, Object?>{
        'id': 'schlaf',
        'art': 'balken',
        'titel': 'Schlaf pro Tag',
        'einheit': 'Std.',
        'gestapelt': true,
        'reihen': <Map<String, Object?>>[
          reihe('nacht', 'Nacht', 'data-3', proTag(nacht)),
          reihe('tag', 'Tag', 'data-2', proTag(tag)),
        ],
        'linie': null,
      },
      <String, Object?>{
        'id': 'unterbrechungen',
        'art': 'balken',
        'titel': 'Unterbrechungen pro Nacht',
        'einheit': '',
        'gestapelt': true,
        'reihen': <Map<String, Object?>>[
          for (final (String id, String name, String farbe) in _gruende)
            reihe(id, name, farbe, proTag(naechtlich[id]!)),
        ],
        'linie': null,
      },
      <String, Object?>{
        'id': 'laengster',
        'art': 'kurve',
        'titel': 'Längster Schlaf am Stück',
        'einheit': 'Std.',
        'reihen': <Map<String, Object?>>[
          reihe('laengster', 'Längster Schlaf', 'data-3', laengster),
        ],
        'linie': null,
      },
      // Die Gründe gibt es nur, wenn im Zeitraum unterbrochen wurde.
      if (segmente.isNotEmpty)
        <String, Object?>{
          'id': 'gruende',
          'art': 'kreis',
          'titel': 'Gründe der Unterbrechungen',
          'einheit': '',
          'segmente': segmente,
        },
    ],
  };
}

/// JSON in einer Zeile mit Leerzeichen nach Komma und Doppelpunkt.
String _knapp(Object? wert) => switch (wert) {
  final Map<String, Object?> m =>
    '{${m.entries.map((MapEntry<String, Object?> e) => '${jsonEncode(e.key)}: ${_knapp(e.value)}').join(', ')}}',
  final List<Object?> l => '[${l.map(_knapp).join(', ')}]',
  _ => jsonEncode(wert),
};

/// Liste mit einem Eintrag je Zeile.
String _zeilen(List<Object?> liste, String einzug) => liste.isEmpty
    ? '[]'
    : '[\n${liste.map((Object? e) => '$einzug  ${_knapp(e)}').join(',\n')}\n$einzug]';

/// Der Text der Datei: lesbar gesetzt, eine Zeile je Bündel und je Reihe.
String verlaufBeispielText(String zeitraum) {
  final Map<String, Object?> antwort = verlaufBeispiel(zeitraum);
  final StringBuffer text = StringBuffer('{\n');
  antwort.forEach((String feld, Object? wert) {
    switch (feld) {
      case 'achse' || 'zusammenfassung':
        text.writeln('  "$feld": ${_zeilen(wert! as List<Object?>, '  ')},');
      case 'diagramme':
        final List<String> diagramme = <String>[
          for (final Map<String, Object?> d
              in (wert! as List<Object?>).cast<Map<String, Object?>>())
            () {
              final List<String> kopf = <String>[];
              final List<String> rest = <String>[];
              d.forEach((String k, Object? v) {
                if (v is List<Object?>) {
                  rest.add('      "$k": ${_zeilen(v, '      ')}');
                } else if (k == 'linie') {
                  rest.add('      "$k": ${_knapp(v)}');
                } else {
                  kopf.add('"$k": ${_knapp(v)}');
                }
              });
              return '    {\n      ${kopf.join(', ')},\n${rest.join(',\n')}\n    }';
            }(),
        ];
        text.writeln('  "$feld": [\n${diagramme.join(',\n')}\n  ]');
      default:
        text.writeln('  "$feld": ${_knapp(wert)},');
    }
  });
  text.writeln('}');
  return text.toString();
}

/// Dateiname im Ordner `assets/verlauf/`.
String verlaufBeispielDatei(String zeitraum) => 'schlaf-$zeitraum.json';

void main() {
  final Directory ziel = Directory.fromUri(
    Platform.script.resolve('../assets/verlauf/'),
  )..createSync(recursive: true);
  for (final String zeitraum in zeitraeume) {
    final File datei = File.fromUri(
      ziel.uri.resolve(verlaufBeispielDatei(zeitraum)),
    );
    datei.writeAsStringSync(verlaufBeispielText(zeitraum));
    stdout.writeln('geschrieben: ${datei.path}');
  }
}
