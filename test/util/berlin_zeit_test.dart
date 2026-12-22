import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/util/berlin_zeit.dart';

void main() {
  group('Umrechnung UTC und Berlin', () {
    test('Winterzeit: eine Stunde vor UTC', () {
      final DateTime utc = DateTime.utc(2026, 12, 1, 19, 5);
      expect(berlinVersatz(utc), const Duration(hours: 1));
      expect(nachBerlin(utc), DateTime.utc(2026, 12, 1, 20, 5));
      expect(berlinIso(utc), '2026-12-01T20:05:00+01:00');
    });

    test('Sommerzeit: zwei Stunden vor UTC', () {
      final DateTime utc = DateTime.utc(2026, 7, 1, 12);
      expect(berlinVersatz(utc), const Duration(hours: 2));
      expect(nachBerlin(utc), DateTime.utc(2026, 7, 1, 14));
      expect(berlinIso(utc), '2026-07-01T14:00:00+02:00');
    });

    test('Ortszeit zurück nach UTC', () {
      expect(
        berlinNachUtc(DateTime.utc(2026, 12, 1, 20, 5)),
        DateTime.utc(2026, 12, 1, 19, 5),
      );
      expect(
        berlinNachUtc(DateTime.utc(2026, 7, 1, 14)),
        DateTime.utc(2026, 7, 1, 12),
      );
    });

    test('Ausgabeformen', () {
      final DateTime utc = DateTime.utc(2026, 12, 1, 5, 7, 42);
      expect(utcIso(utc), '2026-12-01T05:07:00Z');
      expect(berlinUhrzeit(utc), '06:07');
      expect(berlinTagMonat(utc), '01.12.');
      expect(berlinTag(utc), '2026-12-01');
      expect(berlinWochentagKurz(utc), 'Di');
      expect(aufMinute(utc), DateTime.utc(2026, 12, 1, 5, 7));
    });
  });

  group('Anzeige wie auf der Webseite', () {
    test('Datum mit Uhrzeit, im Winter und im Sommer', () {
      expect(
        berlinDatumUhrzeit(DateTime.utc(2026, 12, 2, 14)),
        '02.12.2026, 15:00',
      );
      expect(
        berlinDatumUhrzeit(DateTime.utc(2026, 6, 30, 22, 5)),
        '01.07.2026, 00:05',
      );
    });

    test('Tag kurz: Wochentag und Datum', () {
      expect(berlinTagKurz(DateTime.utc(2026, 12, 21, 19, 14)), 'Mo., 21.12.');
      // 23:30 UTC ist in Berlin schon der nächste Tag.
      expect(berlinTagKurz(DateTime.utc(2026, 12, 1, 23, 30)), 'Mi., 02.12.');
    });

    test('Uhrzeit, an anderen Tagen mit Tag davor', () {
      final DateTime jetzt = DateTime.utc(2026, 12, 22, 9);
      expect(zeitMitTag(DateTime.utc(2026, 12, 22, 5, 40), jetzt), '06:40');
      expect(
        zeitMitTag(DateTime.utc(2026, 12, 21, 19, 14), jetzt),
        'Mo., 21.12., 20:14',
      );
      // Heute nach Berliner Zeit, obwohl in UTC noch gestern.
      expect(zeitMitTag(DateTime.utc(2026, 12, 21, 23, 30), jetzt), '00:30');
    });
  });

  group('Mitternacht', () {
    test('Tagesgrenze liegt bei Berliner Mitternacht, nicht bei UTC', () {
      // 23:30 UTC ist in Berlin schon 00:30 am nächsten Tag.
      final DateTime utc = DateTime.utc(2026, 12, 1, 23, 30);
      expect(berlinTag(utc), '2026-12-02');
      expect(berlinTagesbeginn(utc), DateTime.utc(2026, 12, 1, 23));
      expect(berlinNaechsteMitternacht(utc), DateTime.utc(2026, 12, 2, 23));
    });

    test('ein Schlaf über Mitternacht wird an der Tagesgrenze geteilt', () {
      // 20:05 bis 06:40 Berliner Zeit, das Beispiel aus dem Auftrag (635 Minuten).
      final Map<String, int> teile = teileNachTagen(
        DateTime.utc(2026, 12, 1, 19, 5),
        DateTime.utc(2026, 12, 2, 5, 40),
      );
      expect(teile, <String, int>{'2026-12-01': 235, '2026-12-02': 400});
    });

    test('ein Schlaf innerhalb eines Tages bleibt ein Teil', () {
      expect(
        teileNachTagen(
          DateTime.utc(2026, 12, 1, 12),
          DateTime.utc(2026, 12, 1, 13, 30),
        ),
        <String, int>{'2026-12-01': 90},
      );
      expect(
        teileNachTagen(
          DateTime.utc(2026, 12, 1, 12),
          DateTime.utc(2026, 12, 1, 12),
        ),
        isEmpty,
      );
    });
  });

  group('Zeitumstellung am 25.10.2026 (Ende der Sommerzeit)', () {
    test('Wechsel um 01:00 UTC', () {
      expect(
        berlinVersatz(DateTime.utc(2026, 10, 25, 0, 59, 59)),
        const Duration(hours: 2),
      );
      expect(
        berlinVersatz(DateTime.utc(2026, 10, 25, 1)),
        const Duration(hours: 1),
      );
      expect(
        nachBerlin(DateTime.utc(2026, 10, 25, 0, 30)),
        DateTime.utc(2026, 10, 25, 2, 30),
      );
      expect(
        nachBerlin(DateTime.utc(2026, 10, 25, 1, 30)),
        DateTime.utc(2026, 10, 25, 2, 30),
      );
    });

    test('der Tag hat 25 Stunden', () {
      final DateTime beginn = berlinTagesbeginn(DateTime.utc(2026, 10, 25, 12));
      final DateTime ende = berlinNaechsteMitternacht(
        DateTime.utc(2026, 10, 25, 12),
      );
      expect(beginn, DateTime.utc(2026, 10, 24, 22));
      expect(ende, DateTime.utc(2026, 10, 25, 23));
      expect(ende.difference(beginn), const Duration(hours: 25));
    });

    test(
      'Nachtschlaf über die Umstellung: 22:00 bis 07:00 sind 10 Stunden',
      () {
        final DateTime beginn = DateTime.utc(2026, 10, 24, 20); // 22:00 MESZ
        final DateTime ende = DateTime.utc(2026, 10, 25, 6); // 07:00 MEZ
        expect(berlinUhrzeit(beginn), '22:00');
        expect(berlinUhrzeit(ende), '07:00');
        expect(ende.difference(beginn).inMinutes, 600);
        expect(teileNachTagen(beginn, ende), <String, int>{
          '2026-10-24': 120,
          '2026-10-25': 480,
        });
      },
    );

    test('02:30 gibt es zweimal und gilt deshalb als nicht eindeutig', () {
      final DateTime wand = DateTime.utc(2026, 10, 25, 2, 30);
      expect(berlinKandidaten(wand), <DateTime>[
        DateTime.utc(2026, 10, 25, 0, 30),
        DateTime.utc(2026, 10, 25, 1, 30),
      ]);
      expect(berlinNachUtc(wand), isNull);
    });

    test('eine unveränderte Ortszeit behält ihren bisherigen Zeitpunkt', () {
      final DateTime wand = DateTime.utc(2026, 10, 25, 2, 30);
      final DateTime zweites = DateTime.utc(2026, 10, 25, 1, 30);
      expect(berlinNachUtc(wand, bisher: zweites), zweites);
      // Eine andere Ortszeit wird ganz normal umgerechnet.
      expect(
        berlinNachUtc(DateTime.utc(2026, 10, 25, 4), bisher: zweites),
        DateTime.utc(2026, 10, 25, 3),
      );
    });
  });

  group('Zeitumstellung am 28.03.2027 (Beginn der Sommerzeit)', () {
    test('Wechsel um 01:00 UTC', () {
      expect(
        berlinVersatz(DateTime.utc(2027, 3, 28, 0, 59)),
        const Duration(hours: 1),
      );
      expect(
        berlinVersatz(DateTime.utc(2027, 3, 28, 1)),
        const Duration(hours: 2),
      );
      expect(
        nachBerlin(DateTime.utc(2027, 3, 28, 0, 59)),
        DateTime.utc(2027, 3, 28, 1, 59),
      );
      expect(
        nachBerlin(DateTime.utc(2027, 3, 28, 1)),
        DateTime.utc(2027, 3, 28, 3),
      );
    });

    test('der Tag hat 23 Stunden', () {
      final DateTime mittag = DateTime.utc(2027, 3, 28, 12);
      expect(
        berlinNaechsteMitternacht(mittag).difference(berlinTagesbeginn(mittag)),
        const Duration(hours: 23),
      );
    });

    test('Nachtschlaf über die Umstellung: 22:00 bis 07:00 sind 8 Stunden', () {
      final DateTime beginn = DateTime.utc(2027, 3, 27, 21); // 22:00 MEZ
      final DateTime ende = DateTime.utc(2027, 3, 28, 5); // 07:00 MESZ
      expect(berlinUhrzeit(beginn), '22:00');
      expect(berlinUhrzeit(ende), '07:00');
      expect(teileNachTagen(beginn, ende), <String, int>{
        '2027-03-27': 120,
        '2027-03-28': 360,
      });
    });

    test('02:30 gibt es nicht', () {
      final DateTime wand = DateTime.utc(2027, 3, 28, 2, 30);
      expect(berlinKandidaten(wand), isEmpty);
      expect(berlinNachUtc(wand), isNull);
    });
  });

  group('Nacht oder Tag', () {
    DateTime berlin(int stunde, int minute, {int monat = 12}) =>
        berlinNachUtc(DateTime.utc(2026, monat, 1, stunde, minute))!;

    test('Beginn von 19:00 bis 05:59 ist Nachtschlaf', () {
      expect(istNachtschlaf(berlin(18, 59)), isFalse);
      expect(istNachtschlaf(berlin(19, 0)), isTrue);
      expect(istNachtschlaf(berlin(23, 59)), isTrue);
      expect(istNachtschlaf(berlin(0, 0)), isTrue);
      expect(istNachtschlaf(berlin(5, 59)), isTrue);
      expect(istNachtschlaf(berlin(6, 0)), isFalse);
      expect(istNachtschlaf(berlin(12, 0)), isFalse);
    });

    test('gilt in der Sommerzeit genauso', () {
      expect(istNachtschlaf(berlin(19, 0, monat: 7)), isTrue);
      expect(istNachtschlaf(berlin(18, 59, monat: 7)), isFalse);
      // 17:00 UTC ist im Sommer 19:00 in Berlin, im Winter 18:00.
      expect(istNachtschlaf(DateTime.utc(2026, 7, 1, 17)), isTrue);
      expect(istNachtschlaf(DateTime.utc(2026, 12, 1, 17)), isFalse);
    });
  });

  group('Bezugstag', () {
    test('Beginn vor 06:00 zählt zum Vortag', () {
      // 03:00 Berliner Zeit am 02.12.
      expect(bezugstag(DateTime.utc(2026, 12, 2, 2)), '2026-12-01');
      // 06:00 Berliner Zeit am 02.12.
      expect(bezugstag(DateTime.utc(2026, 12, 2, 5)), '2026-12-02');
      // 20:05 Berliner Zeit am 01.12.
      expect(bezugstag(DateTime.utc(2026, 12, 1, 19, 5)), '2026-12-01');
    });

    test('über den Jahreswechsel', () {
      // 02:00 Berliner Zeit am 01.01.2027.
      expect(bezugstag(DateTime.utc(2027, 1, 1, 1)), '2026-12-31');
    });
  });

  group('Gerät in anderer Zeitzone', () {
    test('Zeitpunkte in Gerätezeit ergeben dasselbe wie in UTC', () {
      final DateTime utc = DateTime.utc(2026, 12, 1, 23, 30);
      final DateTime geraet = utc.toLocal();
      expect(nachBerlin(geraet), nachBerlin(utc));
      expect(berlinTag(geraet), '2026-12-02');
      expect(berlinTagesbeginn(geraet), DateTime.utc(2026, 12, 1, 23));
      expect(berlinIso(geraet), '2026-12-02T00:30:00+01:00');
      expect(istNachtschlaf(geraet), isTrue);
      expect(aufMinute(geraet).isUtc, isTrue);
    });

    // Die Zeitzone eines laufenden Dart-Prozesses lässt sich nicht umstellen.
    // Deshalb rechnet ein eigener Prozess mit gesetzter Umgebungsvariable TZ
    // dieselben Werte; sie müssen in jeder Zone gleich sein.
    final String? dart = _dartProgramm();
    for (final String zone in <String>[
      'UTC',
      'America/Los_Angeles',
      'Asia/Kolkata',
      'Pacific/Auckland',
    ]) {
      test(
        'Probe im Prozess mit TZ=$zone',
        () async {
          final ProcessResult lauf = await Process.run(
            dart!,
            <String>['run', 'test/hilfen/zeitzone_probe.dart'],
            environment: <String, String>{'TZ': zone},
          );
          expect(lauf.exitCode, 0, reason: '${lauf.stderr}');
          final String zeile = (lauf.stdout as String)
              .split('\n')
              .lastWhere((String z) => z.trim().startsWith('{'));
          final Map<String, dynamic> werte =
              jsonDecode(zeile) as Map<String, dynamic>;

          // Die Probe läuft wirklich in der verlangten Zone …
          expect(werte['geraet_versatz_minuten'], _versatzImDezember[zone]);
          // … und rechnet trotzdem Berliner Zeit.
          expect(werte['tag'], '2026-12-02');
          expect(werte['tagesbeginn'], '2026-12-01T23:00:00Z');
          expect(werte['iso'], '2026-12-02T00:30:00+01:00');
          expect(werte['uhrzeit_aus_antwort'], '20:05');
          expect(werte['ende_aus_antwort'], '2026-12-02T05:40:00Z');
          expect(werte['nacht'], true);
          expect(werte['bezugstag'], '2026-12-01');
          expect(werte['teile'], <String, dynamic>{
            '2026-10-24': 120,
            '2026-10-25': 480,
          });
          expect(werte['ortszeit_zu_utc'], '2027-03-28T05:00:00Z');
        },
        skip: dart == null ? 'Dart-Programm nicht gefunden' : false,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }
  });
}

const Map<String, int> _versatzImDezember = <String, int>{
  'UTC': 0,
  'America/Los_Angeles': -480,
  'Asia/Kolkata': 330,
  'Pacific/Auckland': 780,
};

/// Pfad zum Programm `dart` des Flutter-SDK, mit dem die Tests laufen.
String? _dartProgramm() {
  final String name = Platform.isWindows ? 'dart.exe' : 'dart';
  final String? wurzel = Platform.environment['FLUTTER_ROOT'];
  if (wurzel != null) {
    final File datei = File('$wurzel/bin/cache/dart-sdk/bin/$name');
    if (datei.existsSync()) return datei.path;
  }
  return null;
}
