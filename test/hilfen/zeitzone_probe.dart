// Kleine Probe für test/util/berlin_zeit_test.dart: läuft als eigener Prozess
// mit gesetzter Umgebungsvariable TZ und gibt aus, was die App in dieser
// Gerätezeitzone rechnet. Kein Test für sich (Dateiname endet nicht auf _test).
import 'dart:convert';

import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/util/berlin_zeit.dart';

void main() {
  // Zeitpunkt in Gerätezeit: So liefern ihn DateTime.now() und Auswahlfelder.
  final DateTime geraet = DateTime.utc(2026, 12, 1, 23, 30).toLocal();
  final Eintrag eintrag = Eintrag.fromJson(<String, dynamic>{
    'id': 12,
    'beginn': '2026-12-01T20:05:00+01:00',
    'ende': '2026-12-02T06:40:00+01:00',
    'laeuft': false,
    'ueberfaellig': false,
    'dauer_minuten': 635,
    'art': 'nacht',
    'unterbr_stillen': 3,
    'unterbr_windel': 1,
    'unterbr_sonstiges': 0,
    'unterbrechungen': 4,
    'notiz': null,
  });

  // ignore: avoid_print
  print(
    jsonEncode(<String, Object?>{
      'geraet_versatz_minuten': geraet.timeZoneOffset.inMinutes,
      'tag': berlinTag(geraet),
      'tagesbeginn': utcIso(berlinTagesbeginn(geraet)),
      'iso': berlinIso(geraet),
      'uhrzeit_aus_antwort': berlinUhrzeit(eintrag.beginn),
      'ende_aus_antwort': utcIso(eintrag.ende!),
      'nacht': istNachtschlaf(eintrag.beginn),
      'bezugstag': bezugstag(eintrag.beginn),
      'teile': teileNachTagen(
        DateTime.utc(2026, 10, 24, 20).toLocal(),
        DateTime.utc(2026, 10, 25, 6).toLocal(),
      ),
      'ortszeit_zu_utc': utcIso(berlinNachUtc(DateTime(2027, 3, 28, 7))!),
    }),
  );
}
