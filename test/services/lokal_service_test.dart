import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher abgelehnt(int status, Object text) => throwsA(
  isA<SchlafFehler>()
      .having((SchlafFehler e) => e.status, 'status', status)
      .having((SchlafFehler e) => e.text, 'text', text),
);

/// Berliner Ortszeit im Dezember 2026 (Winterzeit) als Zeitpunkt.
DateTime dez(int tag, int stunde, [int minute = 0]) =>
    DateTime.utc(2026, 12, tag, stunde - 1, minute);

void main() {
  sqfliteFfiInit();

  // 02.12.2026, 15:00 Berliner Zeit. Tests stellen die Uhr über `jetzt`.
  late DateTime jetzt;
  late LokalService dienst;

  LokalService neuerDienst({String? pfad}) => LokalService(
    fabrik: databaseFactoryFfi,
    // Jeder Dienst bekommt seine eigene Datenbank im Arbeitsspeicher.
    pfad: pfad ?? inMemoryDatabasePath,
    jetzt: () => jetzt,
    beispielVerlauf: (String zeitraum) =>
        File('test/daten/verlauf_beispiel.json').readAsString(),
  );

  setUp(() {
    jetzt = dez(2, 15);
    dienst = neuerDienst();
  });

  tearDown(() => dienst.schliessen());

  Future<Eintrag> nacht() =>
      dienst.add(EintragEingabe(beginn: dez(1, 20, 5), ende: dez(2, 6, 40)));

  group('leer', () {
    test('status und liste', () async {
      final Status status = await dienst.status();
      expect(status.laeuft, isFalse);
      expect(status.eintrag, isNull);
      expect(status.wachSeit, isNull);
      expect(status.heute, Heute.leer);

      final Liste liste = await dienst.liste();
      expect(liste.eintraege, isEmpty);
      expect(liste.weitere, isFalse);
    });
  });

  group('start', () {
    test('beginnt jetzt, auf die Minute', () async {
      jetzt = DateTime.utc(2026, 12, 2, 14, 0, 42);
      final Eintrag e = await dienst.start();
      expect(e.id, greaterThan(0));
      expect(e.beginn, dez(2, 15));
      expect(e.ende, isNull);
      expect(e.laeuft, isTrue);
      expect(e.ueberfaellig, isFalse);
      expect(e.dauerMinuten, 0);
      expect(e.art, Art.tag);
      expect(e.unterbrechungen, 0);

      jetzt = dez(2, 16, 5);
      final Status status = await dienst.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.id, e.id);
      expect(status.eintrag!.dauerMinuten, 65);
      expect(status.wachSeit, isNull);
    });

    test('mit Uhrzeit; abends ist es Nachtschlaf', () async {
      jetzt = dez(2, 21);
      final Eintrag e = await dienst.start(beginn: dez(2, 19));
      expect(e.beginn, dez(2, 19));
      expect(e.art, Art.nacht);
      expect(e.dauerMinuten, 120);
    });

    test('läuft schon einer: 409', () async {
      await dienst.start();
      await expectLater(
        dienst.start(),
        abgelehnt(409, 'Es läuft bereits ein Schlaf.'),
      );
    });

    test('Beginn in der Zukunft: 400, fünf Minuten Toleranz', () async {
      await expectLater(
        dienst.start(beginn: dez(2, 15, 6)),
        abgelehnt(400, 'Der Beginn liegt in der Zukunft.'),
      );
      final Eintrag e = await dienst.start(beginn: dez(2, 15, 5));
      expect(e.dauerMinuten, 0);
    });

    test('Beginn über 24 Stunden zurück: 400', () async {
      await expectLater(
        dienst.start(beginn: dez(1, 14)),
        abgelehnt(
          400,
          'Ein laufender Schlaf kann höchstens 24 Stunden zurückliegen. '
          'Bitte Beginn und Ende eintragen.',
        ),
      );
    });

    test('Beginn mitten in einem anderen Eintrag: 409', () async {
      await nacht();
      await expectLater(
        dienst.start(beginn: dez(2, 5)),
        abgelehnt(
          409,
          'Der Zeitraum überschneidet sich mit einem anderen Eintrag (01.12. 20:05, bis 06:40).',
        ),
      );
    });
  });

  group('stop', () {
    test('beendet jetzt', () async {
      jetzt = dez(2, 13);
      final Eintrag begonnen = await dienst.start();
      jetzt = DateTime.utc(2026, 12, 2, 13, 30, 59);
      final Eintrag e = await dienst.stop();
      expect(e.id, begonnen.id);
      expect(e.ende, dez(2, 14, 30));
      expect(e.laeuft, isFalse);
      expect(e.dauerMinuten, 90);

      final Status status = await dienst.status();
      expect(status.laeuft, isFalse);
      expect(status.eintrag, isNull);
      expect(status.wachSeit, dez(2, 14, 30));
    });

    test('mit Uhrzeit', () async {
      jetzt = dez(2, 13);
      await dienst.start();
      jetzt = dez(2, 15);
      final Eintrag e = await dienst.stop(ende: dez(2, 14, 10));
      expect(e.ende, dez(2, 14, 10));
      expect(e.dauerMinuten, 70);
    });

    test('läuft keiner: 409', () async {
      await expectLater(dienst.stop(), abgelehnt(409, 'Es läuft kein Schlaf.'));
    });

    test('in der Minute des Beginns: 400', () async {
      jetzt = DateTime.utc(2026, 12, 2, 14, 0, 5);
      await dienst.start();
      jetzt = DateTime.utc(2026, 12, 2, 14, 0, 50);
      await expectLater(
        dienst.stop(),
        abgelehnt(
          400,
          'Der Schlaf hat gerade erst begonnen. Zum Verwerfen bitte den Eintrag löschen.',
        ),
      );
      expect((await dienst.status()).laeuft, isTrue);
    });

    test('überfällig: ohne Ende 400, mit Ende geht es', () async {
      jetzt = dez(1, 13);
      await dienst.start();
      jetzt = dez(2, 15);

      final Status status = await dienst.status();
      expect(status.eintrag!.ueberfaellig, isTrue);
      expect(status.eintrag!.dauerMinuten, 1440);

      await expectLater(
        dienst.stop(),
        abgelehnt(
          400,
          'Der Schlaf läuft seit über 24 Stunden. Bitte das Ende eintragen.',
        ),
      );
      await expectLater(
        dienst.stop(ende: dez(2, 14)),
        abgelehnt(400, 'Ein Schlaf kann höchstens 24 Stunden dauern.'),
      );
      final Eintrag e = await dienst.stop(ende: dez(1, 14, 30));
      expect(e.dauerMinuten, 90);
      expect(e.ueberfaellig, isFalse);
    });

    test('Ende vor dem Beginn oder in der Zukunft: 400', () async {
      jetzt = dez(2, 13);
      await dienst.start();
      jetzt = dez(2, 15);
      await expectLater(
        dienst.stop(ende: dez(2, 12)),
        abgelehnt(400, 'Das Ende muss nach dem Beginn liegen.'),
      );
      await expectLater(
        dienst.stop(ende: dez(2, 15, 6)),
        abgelehnt(400, 'Das Ende liegt in der Zukunft.'),
      );
    });
  });

  group('unterbrechung', () {
    test('zählt am laufenden Schlaf hoch und runter, nie unter 0', () async {
      await dienst.start();
      expect((await dienst.unterbrechung(Grund.stillen, 1)).unterbrStillen, 1);
      expect((await dienst.unterbrechung(Grund.stillen, 1)).unterbrStillen, 2);
      expect((await dienst.unterbrechung(Grund.windel, 1)).unterbrWindel, 1);
      final Eintrag e = await dienst.unterbrechung(Grund.stillen, -1);
      expect(e.unterbrStillen, 1);
      expect(e.unterbrechungen, 2);

      final Eintrag unten = await dienst.unterbrechung(Grund.sonstiges, -1);
      expect(unten.unterbrSonstiges, 0);
    });

    test('höchstens 20: 400', () async {
      final Eintrag e = await dienst.add(
        EintragEingabe(beginn: dez(1, 20), ende: dez(2, 6), unterbrStillen: 20),
      );
      await expectLater(
        dienst.unterbrechung(Grund.stillen, 1, id: e.id),
        abgelehnt(400, 'Stillen: höchstens 20'),
      );
    });

    test('läuft keiner: 409', () async {
      await expectLater(
        dienst.unterbrechung(Grund.windel, 1),
        abgelehnt(409, 'Es läuft kein Schlaf.'),
      );
    });

    test('mit id an einem beendeten Eintrag; unbekannte id: 404', () async {
      final Eintrag e = await nacht();
      final Eintrag danach = await dienst.unterbrechung(
        Grund.sonstiges,
        1,
        id: e.id,
      );
      expect(danach.unterbrSonstiges, 1);
      expect(danach.laeuft, isFalse);
      await expectLater(
        dienst.unterbrechung(Grund.sonstiges, 1, id: 999),
        abgelehnt(404, 'Diesen Eintrag gibt es nicht (mehr).'),
      );
    });

    test('anderer Schritt als 1 oder -1: 400', () async {
      await dienst.start();
      await expectLater(
        dienst.unterbrechung(Grund.windel, 2),
        abgelehnt(400, 'schritt: 1 oder -1 erwartet'),
      );
    });
  });

  group('add', () {
    test('fertiger Schlaf mit Zählern und Notiz', () async {
      final Eintrag e = await dienst.add(
        EintragEingabe(
          beginn: DateTime.utc(2026, 12, 1, 19, 5, 30),
          ende: dez(2, 6, 40),
          unterbrStillen: 3,
          unterbrWindel: 1,
          notiz: '  unruhig ',
        ),
      );
      expect(e.toJson(), <String, dynamic>{
        'id': e.id,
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
        'notiz': 'unruhig',
      });
      expect((await dienst.status()).wachSeit, dez(2, 6, 40));
    });

    test('Überschneidung: 409 mit dem Text des Servers', () async {
      await nacht();
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(2, 6), ende: dez(2, 8))),
        abgelehnt(
          409,
          'Der Zeitraum überschneidet sich mit einem anderen Eintrag (01.12. 20:05, bis 06:40).',
        ),
      );
      // Der neue Eintrag umschließt den alten.
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(1, 20), ende: dez(2, 7))),
        abgelehnt(409, contains('überschneidet sich')),
      );
    });

    test('Überschneidung mit dem laufenden Schlaf', () async {
      jetzt = dez(2, 12);
      await dienst.start();
      jetzt = dez(2, 15);
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14))),
        abgelehnt(
          409,
          'Der Zeitraum überschneidet sich mit einem anderen Eintrag (02.12. 12:00, läuft noch).',
        ),
      );
      // Vor dem laufenden Schlaf ist Platz.
      await dienst.add(EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)));
    });

    test('direkt aneinander ist erlaubt', () async {
      await nacht();
      final Eintrag e = await dienst.add(
        EintragEingabe(beginn: dez(2, 6, 40), ende: dez(2, 7, 30)),
      );
      expect(e.dauerMinuten, 50);
      await dienst.add(EintragEingabe(beginn: dez(1, 19), ende: dez(1, 20, 5)));
    });

    test('Spanne, Zähler und Notiz werden geprüft', () async {
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(2, 10), ende: dez(2, 10))),
        abgelehnt(400, 'Das Ende muss nach dem Beginn liegen.'),
      );
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(1, 10), ende: dez(2, 10, 1))),
        abgelehnt(400, 'Ein Schlaf kann höchstens 24 Stunden dauern.'),
      );
      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(2, 14), ende: dez(2, 15, 6))),
        abgelehnt(400, 'Das Ende liegt in der Zukunft.'),
      );
      await expectLater(
        dienst.add(
          EintragEingabe(
            beginn: DateTime.utc(1999, 12, 31, 20),
            ende: DateTime.utc(1999, 12, 31, 22),
          ),
        ),
        abgelehnt(400, 'Der Beginn liegt vor dem Jahr 2000.'),
      );
      await expectLater(
        dienst.add(
          EintragEingabe(
            beginn: dez(2, 10),
            ende: dez(2, 11),
            unterbrWindel: 21,
          ),
        ),
        abgelehnt(400, 'Windel: ganze Zahl von 0 bis 20 erwartet'),
      );
      await expectLater(
        dienst.add(
          EintragEingabe(
            beginn: dez(2, 10),
            ende: dez(2, 11),
            notiz: 'x' * 201,
          ),
        ),
        abgelehnt(400, 'Notiz: höchstens 200 Zeichen'),
      );
      expect((await dienst.liste()).eintraege, isEmpty);
    });

    test('Nacht der Zeitumstellung: 22:00 bis 07:00 sind 10 Stunden', () async {
      jetzt = DateTime.utc(2026, 10, 25, 12);
      final Eintrag e = await dienst.add(
        EintragEingabe(
          beginn: DateTime.utc(2026, 10, 24, 20),
          ende: DateTime.utc(2026, 10, 25, 6),
        ),
      );
      expect(e.dauerMinuten, 600);
      expect(e.toJson()['beginn'], '2026-10-24T22:00:00+02:00');
      expect(e.toJson()['ende'], '2026-10-25T07:00:00+01:00');
      // Heute (25.10.) zählen die Stunden ab Mitternacht: 8 Stunden.
      expect((await dienst.status()).heute.minuten, 480);
    });
  });

  group('update', () {
    test('nur genannte Felder ändern sich', () async {
      final Eintrag e = await dienst.add(
        EintragEingabe(
          beginn: dez(1, 20, 5),
          ende: dez(2, 6, 40),
          unterbrStillen: 3,
          notiz: 'unruhig',
        ),
      );

      final Eintrag zaehler = await dienst.update(
        e.id,
        const EintragAenderung(unterbrWindel: 2),
      );
      expect(zaehler.unterbrWindel, 2);
      expect(zaehler.unterbrStillen, 3);
      expect(zaehler.notiz, 'unruhig');
      expect(zaehler.beginn, e.beginn);
      expect(zaehler.ende, e.ende);

      final Eintrag ohneNotiz = await dienst.update(
        e.id,
        const EintragAenderung(notiz: Wert<String?>(null)),
      );
      expect(ohneNotiz.notiz, isNull);
      expect(ohneNotiz.unterbrWindel, 2);

      final Eintrag leer = await dienst.update(e.id, const EintragAenderung());
      expect(leer, ohneNotiz);
    });

    test(
      'Zeiten ändern; der eigene Eintrag zählt nicht als Überschneidung',
      () async {
        final Eintrag e = await nacht();
        final Eintrag geaendert = await dienst.update(
          e.id,
          EintragAenderung(
            beginn: dez(1, 20, 30),
            ende: Wert<DateTime?>(dez(2, 7)),
          ),
        );
        expect(geaendert.beginn, dez(1, 20, 30));
        expect(geaendert.ende, dez(2, 7));
        expect(geaendert.dauerMinuten, 630);
      },
    );

    test('Überschneidung mit einem anderen Eintrag: 409', () async {
      await nacht();
      final Eintrag e = await dienst.add(
        EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)),
      );
      await expectLater(
        dienst.update(e.id, EintragAenderung(beginn: dez(2, 6))),
        abgelehnt(
          409,
          'Der Zeitraum überschneidet sich mit einem anderen Eintrag (01.12. 20:05, bis 06:40).',
        ),
      );
    });

    test('„ende: null“ öffnet den neuesten Eintrag wieder', () async {
      await nacht();
      final Eintrag e = await dienst.add(
        EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14)),
      );

      final Eintrag offen = await dienst.update(
        e.id,
        const EintragAenderung.wiederOeffnen(),
      );

      expect(offen.laeuft, isTrue);
      expect(offen.ende, isNull);
      expect(offen.dauerMinuten, 120);
      final Status status = await dienst.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.id, e.id);
    });

    test('nur der neueste lässt sich öffnen: 409', () async {
      final Eintrag alt = await nacht();
      await dienst.add(EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14)));
      await expectLater(
        dienst.update(alt.id, const EintragAenderung.wiederOeffnen()),
        abgelehnt(409, 'Nur der neueste Eintrag lässt sich wieder öffnen.'),
      );
    });

    test('öffnen, während ein anderer läuft: 409', () async {
      final Eintrag alt = await nacht();
      jetzt = dez(2, 13);
      await dienst.start();
      await expectLater(
        dienst.update(alt.id, const EintragAenderung.wiederOeffnen()),
        abgelehnt(409, 'Es läuft bereits ein Schlaf.'),
      );
    });

    test('öffnen, wenn der Beginn über 24 Stunden zurückliegt: 400', () async {
      final Eintrag e = await dienst.add(
        EintragEingabe(beginn: dez(1, 13), ende: dez(1, 14)),
      );
      await expectLater(
        dienst.update(e.id, const EintragAenderung.wiederOeffnen()),
        abgelehnt(400, startsWith('Ein laufender Schlaf kann höchstens 24')),
      );
    });

    test(
      'Beginn des laufenden Schlafs ändern, das Ende bleibt offen',
      () async {
        jetzt = dez(2, 13);
        final Eintrag e = await dienst.start();
        jetzt = dez(2, 15);
        final Eintrag geaendert = await dienst.update(
          e.id,
          EintragAenderung(beginn: dez(2, 12, 30)),
        );
        expect(geaendert.laeuft, isTrue);
        expect(geaendert.dauerMinuten, 150);
      },
    );

    test('Zähler außerhalb 0 bis 20 und unbekannte id', () async {
      final Eintrag e = await nacht();
      await expectLater(
        dienst.update(e.id, const EintragAenderung(unterbrStillen: 21)),
        abgelehnt(400, 'Stillen: ganze Zahl von 0 bis 20 erwartet'),
      );
      await expectLater(
        dienst.update(999, const EintragAenderung(unterbrStillen: 1)),
        abgelehnt(404, 'Diesen Eintrag gibt es nicht (mehr).'),
      );
    });
  });

  group('delete', () {
    test('entfernt den Eintrag; unbekannte id: 404', () async {
      final Eintrag e = await nacht();
      await dienst.delete(e.id);
      expect((await dienst.liste()).eintraege, isEmpty);
      await expectLater(
        dienst.delete(e.id),
        abgelehnt(404, 'Diesen Eintrag gibt es nicht (mehr).'),
      );
    });

    test(
      'der laufende Schlaf lässt sich löschen (Rückgängig nach Start)',
      () async {
        final Eintrag e = await dienst.start();
        await dienst.delete(e.id);
        expect((await dienst.status()).laeuft, isFalse);
      },
    );
  });

  group('liste', () {
    Future<List<int>> fuenf() async {
      final List<int> ids = <int>[];
      // Absichtlich nicht in zeitlicher Reihenfolge eingetragen.
      for (final int stunde in <int>[9, 3, 11, 1, 7]) {
        ids.add(
          (await dienst.add(
            EintragEingabe(beginn: dez(2, stunde), ende: dez(2, stunde, 30)),
          )).id,
        );
      }
      return ids;
    }

    test('neueste zuerst, nach Beginn', () async {
      await fuenf();
      final Liste liste = await dienst.liste();
      expect(liste.eintraege.map((Eintrag e) => e.beginn), <DateTime>[
        dez(2, 11),
        dez(2, 9),
        dez(2, 7),
        dez(2, 3),
        dez(2, 1),
      ]);
      expect(liste.weitere, isFalse);
    });

    test('limit und „weitere“, dann mit vor weiterblättern', () async {
      await fuenf();
      final Liste erste = await dienst.liste(limit: 2);
      expect(erste.eintraege, hasLength(2));
      expect(erste.weitere, isTrue);

      final Liste zweite = await dienst.liste(
        limit: 2,
        vor: erste.eintraege.last.id,
      );
      expect(zweite.eintraege.map((Eintrag e) => e.beginn), <DateTime>[
        dez(2, 7),
        dez(2, 3),
      ]);
      expect(zweite.weitere, isTrue);

      final Liste dritte = await dienst.liste(
        limit: 2,
        vor: zweite.eintraege.last.id,
      );
      expect(dritte.eintraege.single.beginn, dez(2, 1));
      expect(dritte.weitere, isFalse);
    });

    test('unbekanntes vor: 404; limit wird auf 1 bis 200 begrenzt', () async {
      await fuenf();
      await expectLater(
        dienst.liste(vor: 999),
        abgelehnt(404, 'Diesen Eintrag gibt es nicht (mehr).'),
      );
      expect((await dienst.liste(limit: 0)).eintraege, hasLength(1));
      expect((await dienst.liste(limit: 5000)).eintraege, hasLength(5));
    });
  });

  group('heute und wach_seit', () {
    test('Summe heute wie auf dem Server', () async {
      await nacht(); // heute 400 Minuten
      await dienst.add(EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10, 30)));
      jetzt = dez(2, 14);
      await dienst.start();
      jetzt = DateTime.utc(2026, 12, 2, 14, 0, 30); // 15:00:30

      final Status status = await dienst.status();
      expect(
        status.heute,
        const Heute(minuten: 550, tagMinuten: 150, schlaefchen: 2),
      );
      expect(status.wachSeit, isNull);
    });

    test('wach seit dem spätesten Ende', () async {
      await dienst.add(EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10, 30)));
      await nacht();
      expect((await dienst.status()).wachSeit, dez(2, 10, 30));
    });

    test('ältere Einträge zählen heute nicht mit', () async {
      await dienst.add(EintragEingabe(beginn: dez(1, 9), ende: dez(1, 11)));
      expect((await dienst.status()).heute, Heute.leer);
    });
  });

  group('Bestand auf dem Gerät', () {
    test('überlebt einen Neustart', () async {
      final Directory ordner = await Directory.systemTemp.createTemp(
        'schlaf-db-',
      );
      addTearDown(() => ordner.delete(recursive: true));
      final String pfad = '${ordner.path}/schlaf.db';

      final LokalService erster = neuerDienst(pfad: pfad);
      final Eintrag e = await erster.start();
      await erster.unterbrechung(Grund.stillen, 1);
      await erster.schliessen();

      final LokalService zweiter = neuerDienst(pfad: pfad);
      addTearDown(zweiter.schliessen);
      final Status status = await zweiter.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.id, e.id);
      expect(status.eintrag!.unterbrStillen, 1);
    });
  });

  group('Sicherung', () {
    test('exportieren und in einen leeren Bestand einlesen', () async {
      await dienst.add(
        EintragEingabe(
          beginn: dez(1, 20, 5),
          ende: dez(2, 6, 40),
          unterbrStillen: 3,
          unterbrWindel: 1,
          notiz: 'unruhig',
        ),
      );
      jetzt = dez(2, 14);
      await dienst.start();
      await dienst.unterbrechung(Grund.sonstiges, 1);
      jetzt = dez(2, 15);

      final String sicherung = await dienst.sicherungExportieren();

      final Map<String, dynamic> inhalt =
          jsonDecode(sicherung) as Map<String, dynamic>;
      expect(inhalt['app'], 'schlaf');
      expect(inhalt['art'], 'sicherung');
      expect(inhalt['version'], 1);
      expect(inhalt['erstellt'], '2026-12-02T14:00:00Z');
      expect(inhalt['eintraege'], <Map<String, dynamic>>[
        <String, dynamic>{
          'beginn': '2026-12-01T19:05:00Z',
          'ende': '2026-12-02T05:40:00Z',
          'unterbr_stillen': 3,
          'unterbr_windel': 1,
          'unterbr_sonstiges': 0,
          'notiz': 'unruhig',
        },
        <String, dynamic>{
          'beginn': '2026-12-02T13:00:00Z',
          'ende': null,
          'unterbr_stillen': 0,
          'unterbr_windel': 0,
          'unterbr_sonstiges': 1,
          'notiz': null,
        },
      ]);

      final LokalService anderer = neuerDienst();
      addTearDown(anderer.schliessen);
      expect(await anderer.sicherungImportieren(sicherung), 2);

      final Liste liste = await anderer.liste();
      expect(liste.eintraege, hasLength(2));
      expect(liste.eintraege.first.laeuft, isTrue);
      expect(liste.eintraege.first.unterbrSonstiges, 1);
      expect(liste.eintraege.last.notiz, 'unruhig');
      expect(liste.eintraege.last.dauerMinuten, 635);
      expect((await anderer.status()).laeuft, isTrue);
    });

    test('einlesen ersetzt den Bestand', () async {
      await dienst.add(EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)));
      final String sicherung = await dienst.sicherungExportieren();
      await dienst.add(EintragEingabe(beginn: dez(2, 11), ende: dez(2, 12)));
      expect((await dienst.liste()).eintraege, hasLength(2));

      await dienst.sicherungImportieren(sicherung);

      final Liste liste = await dienst.liste();
      expect(liste.eintraege.single.beginn, dez(2, 9));
    });

    test('eine überfällige Sicherung bleibt überfällig', () async {
      final String sicherung = jsonEncode(<String, dynamic>{
        'app': 'schlaf',
        'art': 'sicherung',
        'version': 1,
        'eintraege': <Map<String, dynamic>>[
          <String, dynamic>{'beginn': '2026-11-30T12:00:00Z', 'ende': null},
        ],
      });
      expect(await dienst.sicherungImportieren(sicherung), 1);
      expect((await dienst.status()).eintrag!.ueberfaellig, isTrue);
    });

    group('Prüfung beim Einlesen; der Bestand bleibt, wie er war', () {
      String datei(List<Map<String, dynamic>> eintraege) =>
          jsonEncode(<String, dynamic>{
            'app': 'schlaf',
            'art': 'sicherung',
            'version': 1,
            'eintraege': eintraege,
          });

      Future<void> pruefe(String text, Object fehlertext) async {
        await dienst.add(EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)));
        await expectLater(
          dienst.sicherungImportieren(text),
          abgelehnt(400, fehlertext),
        );
        expect((await dienst.liste()).eintraege.single.beginn, dez(2, 9));
      }

      test(
        'kein JSON',
        () => pruefe(
          'PK-Archiv',
          'Die Datei ist keine Sicherung des Schläfchen-Trackers.',
        ),
      );

      test(
        'fremde Datei',
        () => pruefe(
          '{"app": "wickel", "eintraege": []}',
          'Die Datei ist keine Sicherung des Schläfchen-Trackers.',
        ),
      );

      test(
        'ohne Einträge-Liste',
        () => pruefe(
          '{"app": "schlaf", "art": "sicherung", "version": 1}',
          'Die Datei ist keine Sicherung des Schläfchen-Trackers.',
        ),
      );

      test(
        'neuere Version',
        () => pruefe(
          '{"app": "schlaf", "art": "sicherung", "version": 2, "eintraege": []}',
          'Die Sicherung stammt aus einer neueren Version der App.',
        ),
      );

      test(
        'Beginn nicht lesbar',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{'beginn': 'gestern', 'ende': null},
          ]),
          'Eintrag 1: Beginn fehlt oder ist nicht lesbar.',
        ),
      );

      test(
        'Ende vor Beginn',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{
              'beginn': '2026-12-01T19:05:00Z',
              'ende': '2026-12-02T05:40:00Z',
            },
            <String, dynamic>{
              'beginn': '2026-12-02T09:00:00Z',
              'ende': '2026-12-02T08:00:00Z',
            },
          ]),
          'Eintrag 2: Das Ende muss nach dem Beginn liegen.',
        ),
      );

      test(
        'Zähler außerhalb 0 bis 20',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{
              'beginn': '2026-12-01T19:05:00Z',
              'ende': '2026-12-02T05:40:00Z',
              'unterbr_windel': 50,
            },
          ]),
          'Eintrag 1: Windel: ganze Zahl von 0 bis 20 erwartet',
        ),
      );

      test(
        'Zähler ist keine Zahl',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{
              'beginn': '2026-12-01T19:05:00Z',
              'ende': '2026-12-02T05:40:00Z',
              'unterbr_stillen': 'oft',
            },
          ]),
          'Eintrag 1: Stillen: ganze Zahl von 0 bis 20 erwartet',
        ),
      );

      test(
        'zwei laufende',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{'beginn': '2026-12-02T09:00:00Z', 'ende': null},
            <String, dynamic>{'beginn': '2026-12-02T12:00:00Z', 'ende': null},
          ]),
          'Die Sicherung enthält mehr als einen laufenden Schlaf.',
        ),
      );

      test(
        'Überschneidung',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{
              'beginn': '2026-12-02T05:00:00Z',
              'ende': '2026-12-02T07:00:00Z',
            },
            <String, dynamic>{
              'beginn': '2026-12-01T19:05:00Z',
              'ende': '2026-12-02T05:40:00Z',
            },
          ]),
          'Die Sicherung enthält Einträge, die sich überschneiden (02.12. 06:00).',
        ),
      );

      test(
        'Eintrag in der Zukunft',
        () => pruefe(
          datei(<Map<String, dynamic>>[
            <String, dynamic>{
              'beginn': '2026-12-05T09:00:00Z',
              'ende': '2026-12-05T10:00:00Z',
            },
          ]),
          'Eintrag 1: Der Beginn liegt in der Zukunft.',
        ),
      );
    });
  });

  group('verlauf', () {
    test('liefert die mitgelieferte Beispielantwort', () async {
      final String roh = await dienst.verlauf('7t');
      final Verlauf verlauf = Verlauf.ausText(roh);
      expect(verlauf.app, 'schlaf');
      expect(verlauf.diagramm('schlaf')!.art, VerlaufArt.balken);
      expect(verlauf.diagramm('gruende')!.art, VerlaufArt.kreis);
    });

    test('unbekannter Zeitraum: 400 mit dem Text des Servers', () async {
      await expectLater(
        dienst.verlauf('3w'),
        abgelehnt(400, 'Unbekannter Zeitraum'),
      );
    });

    test('fehlt die Beispieldatei, kommt ein verständlicher Fehler', () async {
      final LokalService ohne = LokalService(
        fabrik: databaseFactoryFfi,
        pfad: inMemoryDatabasePath,
        jetzt: () => jetzt,
        beispielVerlauf: (String zeitraum) =>
            File('test/daten/gibt-es-nicht-$zeitraum.json').readAsString(),
      );
      addTearDown(ohne.schliessen);
      await expectLater(
        ohne.verlauf('30t'),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler e) => e.text,
            'text',
            contains('Beispieldaten'),
          ),
        ),
      );
    });
  });
}
