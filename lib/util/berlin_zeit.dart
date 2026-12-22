/// Berliner Zeit ohne die Zeitzonen-Datenbank des Geräts.
///
/// Der Server speichert UTC und zieht Tagesgrenzen, Nacht/Tag und Bezugstag in
/// Europe/Berlin. Die App rechnet genauso, auch wenn das Gerät in einer
/// anderen Zeitzone steht. Zeitpunkte sind hier immer echte Zeitpunkte
/// (`DateTime`, intern nach UTC gewandelt). Eine „Ortszeit“ ist ein `DateTime`,
/// dessen Felder (Jahr bis Minute) die Berliner Wanduhr tragen; ob es als UTC
/// oder Gerätezeit angelegt wurde, spielt dafür keine Rolle.
///
/// Regel (EU-Richtlinie 2000/84/EG, in Deutschland seit 1996 so): MESZ
/// (UTC+2) vom letzten Sonntag im März 01:00 UTC bis zum letzten Sonntag im
/// Oktober 01:00 UTC, sonst MEZ (UTC+1).
library;

/// Beginn ab 19:00 Berliner Zeit gilt als Nachtschlaf …
const int nachtAbStunde = 19;

/// … bis vor 06:00 (und zählt bis dahin zum Vortag).
const int nachtBisStunde = 6;

const Duration _mez = Duration(hours: 1);
const Duration _mesz = Duration(hours: 2);

DateTime _letzterSonntagUtc(int jahr, int monat) {
  final DateTime letzterTag = DateTime.utc(jahr, monat + 1, 0);
  // weekday: Montag 1 … Sonntag 7.
  final DateTime sonntag = letzterTag.subtract(
    Duration(days: letzterTag.weekday % DateTime.daysPerWeek),
  );
  return DateTime.utc(sonntag.year, sonntag.month, sonntag.day, 1);
}

/// Versatz von Berlin gegenüber UTC zu diesem Zeitpunkt.
Duration berlinVersatz(DateTime zeitpunkt) {
  final DateTime utc = zeitpunkt.toUtc();
  final DateTime beginn = _letzterSonntagUtc(utc.year, DateTime.march);
  final DateTime ende = _letzterSonntagUtc(utc.year, DateTime.october);
  return (!utc.isBefore(beginn) && utc.isBefore(ende)) ? _mesz : _mez;
}

/// Zeitpunkt als Berliner Ortszeit. Das Ergebnis ist ein `DateTime` in
/// UTC-Form, dessen Felder (`hour`, `day` …) die Berliner Wanduhr zeigen.
DateTime nachBerlin(DateTime zeitpunkt) =>
    zeitpunkt.toUtc().add(berlinVersatz(zeitpunkt));

DateTime _wand(DateTime ortszeit) => DateTime.utc(
  ortszeit.year,
  ortszeit.month,
  ortszeit.day,
  ortszeit.hour,
  ortszeit.minute,
);

/// Alle Zeitpunkte, zu denen in Berlin diese Ortszeit (auf die Minute) gilt:
/// normalerweise einer, in der Nacht der Zeitumstellung keiner oder zwei.
List<DateTime> berlinKandidaten(DateTime ortszeit) {
  final DateTime wand = _wand(ortszeit);
  return <DateTime>[
    for (final Duration versatz in <Duration>[_mesz, _mez])
      if (nachBerlin(wand.subtract(versatz)) == wand) wand.subtract(versatz),
  ];
}

/// Berliner Ortszeit als Zeitpunkt (UTC). Liefert `null`, wenn es die
/// Ortszeit wegen der Zeitumstellung nicht oder doppelt gibt.
///
/// [bisher]: der bisher gespeicherte Zeitpunkt eines Feldes. Zeigt er dieselbe
/// Ortszeit, bleibt er erhalten. So ändert sich beim Bearbeiten nichts, wenn
/// die Uhrzeit nicht angefasst wurde (wichtig in der Umstellungsnacht).
DateTime? berlinNachUtc(DateTime ortszeit, {DateTime? bisher}) {
  final DateTime wand = _wand(ortszeit);
  if (bisher != null && nachBerlin(aufMinute(bisher)) == wand) {
    return aufMinute(bisher);
  }
  final List<DateTime> treffer = berlinKandidaten(wand);
  return treffer.length == 1 ? treffer.single : null;
}

/// Zeitpunkt in UTC, auf die volle Minute abgeschnitten (so speichert der Server).
DateTime aufMinute(DateTime zeitpunkt) {
  final DateTime utc = zeitpunkt.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day, utc.hour, utc.minute);
}

/// Beginn des Berliner Kalendertags, in dem der Zeitpunkt liegt (als UTC).
DateTime berlinTagesbeginn(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(zeitpunkt);
  return _mitternacht(ort.year, ort.month, ort.day);
}

/// Die nächste Berliner Mitternacht nach dem Zeitpunkt (als UTC).
DateTime berlinNaechsteMitternacht(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(zeitpunkt);
  return _mitternacht(ort.year, ort.month, ort.day + 1);
}

/// Mitternacht gibt es in Berlin immer genau einmal (umgestellt wird um 2 bzw. 3 Uhr).
DateTime _mitternacht(int jahr, int monat, int tag) =>
    berlinKandidaten(DateTime.utc(jahr, monat, tag)).single;

String _zwei(int wert) => wert.toString().padLeft(2, '0');

String _datum(DateTime ort) =>
    '${ort.year.toString().padLeft(4, '0')}-${_zwei(ort.month)}-${_zwei(ort.day)}';

/// Berliner Kalendertag als `JJJJ-MM-TT`.
String berlinTag(DateTime zeitpunkt) => _datum(nachBerlin(zeitpunkt));

/// Nachtschlaf, wenn der Beginn zwischen 19:00 und 05:59 Berliner Zeit liegt.
bool istNachtschlaf(DateTime beginn) {
  final int stunde = nachBerlin(beginn).hour;
  return stunde >= nachtAbStunde || stunde < nachtBisStunde;
}

/// Berliner Tag, zu dem ein Schlaf in der Auswertung gehört: der Tag des
/// Beginns, bei Beginn vor 06:00 der Vortag.
String bezugstag(DateTime beginn) {
  DateTime ort = nachBerlin(beginn);
  if (ort.hour < nachtBisStunde) {
    ort = DateTime.utc(ort.year, ort.month, ort.day - 1);
  }
  return _datum(ort);
}

/// Minuten eines Schlafs je Berliner Kalendertag (an Mitternacht geteilt),
/// von alt nach neu. Tage ohne volle Minute fehlen.
Map<String, int> teileNachTagen(DateTime beginn, DateTime ende) {
  final DateTime bis = ende.toUtc();
  final Map<String, int> teile = <String, int>{};
  DateTime zeiger = beginn.toUtc();
  while (zeiger.isBefore(bis)) {
    final DateTime mitternacht = berlinNaechsteMitternacht(zeiger);
    final DateTime grenze = mitternacht.isBefore(bis) ? mitternacht : bis;
    final int minuten = grenze.difference(zeiger).inMinutes;
    if (minuten > 0) {
      final String tag = berlinTag(zeiger);
      teile[tag] = (teile[tag] ?? 0) + minuten;
    }
    zeiger = mitternacht;
  }
  return teile;
}

/// ISO 8601 mit Berliner Versatz, auf die Minute: `2026-12-01T20:05:00+01:00`.
/// So stehen Zeiten in den Antworten des Servers.
String berlinIso(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(aufMinute(zeitpunkt));
  final int stunden = berlinVersatz(zeitpunkt).inHours;
  return '${_datum(ort)}T${_zwei(ort.hour)}:${_zwei(ort.minute)}:00'
      '+${_zwei(stunden)}:00';
}

/// ISO 8601 in UTC, auf die Minute: `2026-12-01T19:05:00Z`. So schickt die
/// App Zeiten an den Server (eindeutig, auch in der Umstellungsnacht).
String utcIso(DateTime zeitpunkt) {
  final DateTime utc = aufMinute(zeitpunkt);
  return '${_datum(utc)}T${_zwei(utc.hour)}:${_zwei(utc.minute)}:00Z';
}

/// `HH:MM` in Berliner Zeit.
String berlinUhrzeit(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(zeitpunkt);
  return '${_zwei(ort.hour)}:${_zwei(ort.minute)}';
}

/// `TT.MM.` in Berliner Zeit.
String berlinTagMonat(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(zeitpunkt);
  return '${_zwei(ort.day)}.${_zwei(ort.month)}.';
}

/// `TT.MM.JJJJ, HH:MM` in Berliner Zeit, zum Beispiel für „Stand: …“.
String berlinDatumUhrzeit(DateTime zeitpunkt) {
  final DateTime ort = nachBerlin(zeitpunkt);
  return '${_zwei(ort.day)}.${_zwei(ort.month)}.${ort.year}, '
      '${_zwei(ort.hour)}:${_zwei(ort.minute)}';
}

const List<String> _wochentage = <String>[
  'Mo',
  'Di',
  'Mi',
  'Do',
  'Fr',
  'Sa',
  'So',
];

/// Wochentag in Berliner Zeit, kurz: `Mo` bis `So`.
String berlinWochentagKurz(DateTime zeitpunkt) =>
    _wochentage[nachBerlin(zeitpunkt).weekday - 1];

/// Tag kurz wie auf der Webseite: `Mo., 21.12.`.
String berlinTagKurz(DateTime zeitpunkt) =>
    '${berlinWochentagKurz(zeitpunkt)}., ${berlinTagMonat(zeitpunkt)}';

/// Uhrzeit für „Schläft seit …“ und „Wach seit …“: heute nur `20:14`, an
/// anderen Tagen `Mo., 21.12., 20:14`.
String zeitMitTag(DateTime zeitpunkt, DateTime jetzt) =>
    berlinTag(zeitpunkt) == berlinTag(jetzt)
    ? berlinUhrzeit(zeitpunkt)
    : '${berlinTagKurz(zeitpunkt)}, ${berlinUhrzeit(zeitpunkt)}';
