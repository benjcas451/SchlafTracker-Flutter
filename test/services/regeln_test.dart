import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/regeln.dart';

Zeile zeile(
  int id,
  DateTime beginn,
  DateTime? ende, {
  int stillen = 0,
  int windel = 0,
  int sonstiges = 0,
  String? notiz,
}) => Zeile(
  id: id,
  beginn: beginn,
  ende: ende,
  unterbrStillen: stillen,
  unterbrWindel: windel,
  unterbrSonstiges: sonstiges,
  notiz: notiz,
);

Matcher abgelehnt(int status, String text) => throwsA(
  isA<SchlafFehler>()
      .having((SchlafFehler e) => e.status, 'status', status)
      .having((SchlafFehler e) => e.text, 'text', text),
);

void main() {
  // 02.12.2026, 15:00 Berliner Zeit.
  final DateTime jetzt = DateTime.utc(2026, 12, 2, 14, 0, 30);

  group('Eintrag aus einer Zeile', () {
    test('beendeter Nachtschlaf wie im Beispiel des Auftrags', () {
      final Eintrag e = eintragAusZeile(
        zeile(
          12,
          DateTime.utc(2026, 12, 1, 19, 5),
          DateTime.utc(2026, 12, 2, 5, 40),
          stillen: 3,
          windel: 1,
        ),
        jetzt,
      );
      expect(e.toJson(), <String, dynamic>{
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
    });

    test('laufender Schlaf zählt bis jetzt', () {
      final Eintrag e = eintragAusZeile(
        zeile(1, DateTime.utc(2026, 12, 2, 13), null),
        jetzt,
      );
      expect(e.laeuft, isTrue);
      expect(e.ueberfaellig, isFalse);
      expect(e.dauerMinuten, 60);
      expect(e.art, Art.tag);
    });

    test('überfällig nach 24 Stunden, die Dauer bleibt bei 1440 stehen', () {
      final DateTime beginn = DateTime.utc(2026, 12, 1, 14);
      // Genau 24 Stunden: noch nicht überfällig.
      expect(
        eintragAusZeile(
          zeile(1, beginn, null),
          DateTime.utc(2026, 12, 2, 14),
        ).ueberfaellig,
        isFalse,
      );
      final Eintrag e = eintragAusZeile(
        zeile(1, beginn, null),
        DateTime.utc(2026, 12, 3, 9),
      );
      expect(e.ueberfaellig, isTrue);
      expect(e.dauerMinuten, 1440);
    });

    test('Beginn knapp in der Zukunft ergibt keine negative Dauer', () {
      final Eintrag e = eintragAusZeile(
        zeile(1, DateTime.utc(2026, 12, 2, 14, 3), null),
        jetzt,
      );
      expect(e.dauerMinuten, 0);
    });
  });

  group('Heute', () {
    test('Nacht wird an Mitternacht geteilt, der laufende zählt bis jetzt', () {
      final Heute heute = heuteAusZeilen(<Zeile>[
        // Nacht 20:05 bis 06:40: heute 400 Minuten.
        zeile(
          1,
          DateTime.utc(2026, 12, 1, 19, 5),
          DateTime.utc(2026, 12, 2, 5, 40),
        ),
        // Schläfchen 09:00 bis 10:30.
        zeile(
          2,
          DateTime.utc(2026, 12, 2, 8),
          DateTime.utc(2026, 12, 2, 9, 30),
        ),
        // Läuft seit 14:00 Berliner Zeit.
        zeile(3, DateTime.utc(2026, 12, 2, 13), null),
      ], jetzt);
      expect(heute, const Heute(minuten: 550, tagMinuten: 150, schlaefchen: 2));
    });

    test('Tagschlaf von gestern zählt nicht als Schläfchen von heute', () {
      final Heute heute = heuteAusZeilen(<Zeile>[
        // Gestern 18:00 bis heute 01:00 Berliner Zeit: Tagschlaf, 60 Minuten heute.
        zeile(1, DateTime.utc(2026, 12, 1, 17), DateTime.utc(2026, 12, 2, 0)),
      ], jetzt);
      expect(heute, const Heute(minuten: 60, tagMinuten: 60, schlaefchen: 0));
    });

    test('ohne Einträge', () {
      expect(heuteAusZeilen(<Zeile>[], jetzt), Heute.leer);
    });
  });

  group('Spanne prüfen', () {
    final DateTime beginn = DateTime.utc(2026, 12, 2, 8);

    test('in Ordnung', () {
      pruefeSpanne(beginn, DateTime.utc(2026, 12, 2, 9), jetzt);
      pruefeSpanne(beginn, null, jetzt);
      // Fünf Minuten Toleranz für Uhren, die vorgehen.
      pruefeSpanne(jetzt.add(const Duration(minutes: 5)), null, jetzt);
      pruefeSpanne(beginn, jetzt.add(const Duration(minutes: 5)), jetzt);
      // Genau 24 Stunden sind erlaubt.
      pruefeSpanne(
        DateTime.utc(2026, 12, 1, 8),
        DateTime.utc(2026, 12, 2, 8),
        jetzt,
      );
    });

    test('Fehlertexte des Servers', () {
      expect(
        () => pruefeSpanne(DateTime.utc(1999, 12, 31, 23), null, jetzt),
        abgelehnt(400, 'Der Beginn liegt vor dem Jahr 2000.'),
      );
      expect(
        () => pruefeSpanne(
          jetzt.add(const Duration(minutes: 5, seconds: 1)),
          null,
          jetzt,
        ),
        abgelehnt(400, 'Der Beginn liegt in der Zukunft.'),
      );
      expect(
        () => pruefeSpanne(DateTime.utc(2026, 12, 1, 14), null, jetzt),
        abgelehnt(
          400,
          'Ein laufender Schlaf kann höchstens 24 Stunden zurückliegen. '
          'Bitte Beginn und Ende eintragen.',
        ),
      );
      expect(
        () => pruefeSpanne(beginn, beginn, jetzt),
        abgelehnt(400, 'Das Ende muss nach dem Beginn liegen.'),
      );
      expect(
        () => pruefeSpanne(beginn, DateTime.utc(2026, 12, 2, 7), jetzt),
        abgelehnt(400, 'Das Ende muss nach dem Beginn liegen.'),
      );
      expect(
        () => pruefeSpanne(beginn, DateTime.utc(2026, 12, 2, 14, 6), jetzt),
        abgelehnt(400, 'Das Ende liegt in der Zukunft.'),
      );
      expect(
        () => pruefeSpanne(
          DateTime.utc(2026, 12, 1, 8),
          DateTime.utc(2026, 12, 2, 8, 1),
          jetzt,
        ),
        abgelehnt(400, 'Ein Schlaf kann höchstens 24 Stunden dauern.'),
      );
    });
  });

  group('Zähler und Notiz', () {
    test('Zähler 0 bis 20', () {
      expect(pruefeZaehler(0, Grund.stillen), 0);
      expect(pruefeZaehler(20, Grund.stillen), 20);
      expect(
        () => pruefeZaehler(21, Grund.windel),
        abgelehnt(400, 'Windel: ganze Zahl von 0 bis 20 erwartet'),
      );
      expect(
        () => pruefeZaehler(-1, Grund.sonstiges),
        abgelehnt(400, 'Sonstiges: ganze Zahl von 0 bis 20 erwartet'),
      );
    });

    test(
      'Notiz: gekürzt um Leerraum, leer wird null, höchstens 200 Zeichen',
      () {
        expect(pruefeNotiz(null), isNull);
        expect(pruefeNotiz('   '), isNull);
        expect(pruefeNotiz('  im Kinderwagen '), 'im Kinderwagen');
        expect(pruefeNotiz('ä' * 200), 'ä' * 200);
        expect(
          () => pruefeNotiz('ä' * 201),
          abgelehnt(400, 'Notiz: höchstens 200 Zeichen'),
        );
        expect(
          () => pruefeNotiz('Zeile\nzwei'),
          abgelehnt(400, 'Notiz: ungültige Zeichen'),
        );
      },
    );
  });

  test('Text bei Überschneidung', () {
    expect(
      ueberschneidungText(
        DateTime.utc(2026, 12, 1, 19, 5),
        DateTime.utc(2026, 12, 2, 5, 40),
      ),
      'Der Zeitraum überschneidet sich mit einem anderen Eintrag (01.12. 20:05, bis 06:40).',
    );
    expect(
      ueberschneidungText(DateTime.utc(2026, 12, 2, 11), null),
      'Der Zeitraum überschneidet sich mit einem anderen Eintrag (02.12. 12:00, läuft noch).',
    );
  });
}
