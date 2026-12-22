import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/services/warteschlange.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hilfen/fake_dienst.dart';

const String kennung =
    'schlaf:apiKey|https://test.invalid/schlaf-tracker/api.php';

Matcher abgelehnt(Object? status, Object text) => throwsA(
  isA<SchlafFehler>()
      .having((SchlafFehler e) => e.status, 'status', status)
      .having((SchlafFehler e) => e.text, 'text', text),
);

void main() {
  late Uhr uhr;
  late FakeDienst server;
  late SharedPreferences prefs;
  late OfflineService dienst;

  OfflineService neuerDienst({String k = kennung}) =>
      OfflineService(server: server, kennung: k, prefs: prefs, jetzt: uhr.call);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    uhr = Uhr(dez(1, 20, 5));
    server = FakeDienst(uhr.call);
    dienst = neuerDienst();
  });

  tearDown(() => server.server.schliessen());

  group('mit Verbindung', () {
    test('reicht alles durch, nichts wartet', () async {
      final Eintrag e = await dienst.start();
      expect(e.id, greaterThan(0));
      expect(dienst.wartend, 0);
      expect(dienst.offline, isFalse);
      expect(server.aufrufe, <String>['start']);

      uhr.jetzt = dez(2, 6, 40);
      await dienst.unterbrechung(Grund.stillen, 1);
      final Eintrag fertig = await dienst.stop();
      expect(fertig.dauerMinuten, 635);
      expect(fertig.unterbrStillen, 1);
      expect((await dienst.status()).wachSeit, dez(2, 6, 40));
      expect((await dienst.liste()).eintraege.single.id, e.id);
      expect(dienst.meldungenAbholen(), isEmpty);
    });

    test('Fehler des Servers kommen unverändert an', () async {
      await expectLater(dienst.stop(), abgelehnt(409, 'Es läuft kein Schlaf.'));
      expect(dienst.wartend, 0);
      expect(dienst.offline, isFalse);
    });
  });

  group('Tipp ohne Verbindung', () {
    test('„Schläft jetzt“ wird mit Uhrzeit gemerkt', () async {
      server.erreichbar = false;
      uhr.jetzt = DateTime.utc(2026, 12, 1, 19, 5, 40);

      final Eintrag e = await dienst.start();

      expect(e.id, lessThan(0), reason: 'noch ohne id des Servers');
      expect(e.laeuft, isTrue);
      expect(e.beginn, dez(1, 20, 5));
      expect(dienst.wartend, 1);
      expect(dienst.offline, isTrue);
      expect(server.aufrufe, isEmpty);
      expect((await server.server.status()).laeuft, isFalse);
    });

    test('der erwartete Stand zeigt den gemerkten Schlaf', () async {
      server.erreichbar = false;
      final Eintrag e = await dienst.start();
      uhr.jetzt = dez(1, 21, 5);

      final Status status = await dienst.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.id, e.id);
      expect(status.eintrag!.beginn, dez(1, 20, 5));
      expect(status.eintrag!.dauerMinuten, 60);
      expect(status.eintrag!.art, Art.nacht);
      expect(status.heute.minuten, 60);

      final Liste liste = await dienst.liste();
      expect(liste.eintraege.single.id, e.id);
      expect(liste.eintraege.single.laeuft, isTrue);
    });

    test('wird später mit der Uhrzeit des Tipps nachgereicht', () async {
      server.erreichbar = false;
      await dienst.start();

      // Eine halbe Stunde später ist die Verbindung wieder da.
      uhr.jetzt = dez(1, 20, 35);
      server.erreichbar = true;
      await dienst.nachreichen();

      expect(server.geschrieben, <String>['start 2026-12-01T19:05:00Z']);
      expect(dienst.wartend, 0);
      expect(dienst.offline, isFalse);
      expect(dienst.meldungenAbholen(), isEmpty);
      final Status status = await server.server.status();
      expect(status.eintrag!.beginn, dez(1, 20, 5));
      expect(status.eintrag!.dauerMinuten, 30);
    });

    test('das Lesen des Stands reicht von selbst nach', () async {
      server.erreichbar = false;
      await dienst.start();
      server.erreichbar = true;

      final Status status = await dienst.status();

      expect(dienst.wartend, 0);
      expect(status.eintrag!.id, greaterThan(0));
      expect(server.aufrufe, <String>['start 2026-12-01T19:05:00Z', 'status']);
    });

    test('bei unklarem Ausgang wird nichts gemerkt', () async {
      server.erreichbar = false;
      server.nieGesendet = false;

      await expectLater(
        dienst.start(),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler e) => e.istNetzfehler,
            'istNetzfehler',
            isTrue,
          ),
        ),
      );
      expect(dienst.wartend, 0);
      expect(dienst.offline, isTrue);
    });

    test(
      'eine ganze Nacht: Reihenfolge und Uhrzeiten bleiben erhalten',
      () async {
        server.erreichbar = false;
        await dienst.start();
        uhr.jetzt = dez(1, 23, 10);
        expect(
          (await dienst.unterbrechung(Grund.stillen, 1)).unterbrStillen,
          1,
        );
        uhr.jetzt = dez(2, 2);
        expect(
          (await dienst.unterbrechung(Grund.stillen, 1)).unterbrStillen,
          2,
        );
        expect((await dienst.unterbrechung(Grund.windel, 1)).unterbrWindel, 1);
        expect(
          (await dienst.unterbrechung(Grund.stillen, -1)).unterbrStillen,
          1,
        );
        uhr.jetzt = dez(2, 6, 40);
        final Eintrag fertig = await dienst.stop();

        expect(fertig.laeuft, isFalse);
        expect(fertig.ende, dez(2, 6, 40));
        expect(fertig.dauerMinuten, 635);
        expect(fertig.unterbrechungen, 2);
        expect(dienst.wartend, 6);
        final Status erwartet = await dienst.status();
        expect(erwartet.laeuft, isFalse);
        expect(erwartet.wachSeit, dez(2, 6, 40));
        expect(erwartet.heute.minuten, 400);

        uhr.jetzt = dez(2, 8);
        server.erreichbar = true;
        await dienst.nachreichen();

        expect(server.geschrieben, <String>[
          'start 2026-12-01T19:05:00Z',
          'unterbrechung stillen 1',
          'unterbrechung stillen 1',
          'unterbrechung windel 1',
          'unterbrechung stillen -1',
          'stop 2026-12-02T05:40:00Z',
        ]);
        expect(dienst.wartend, 0);
        final Eintrag e = (await server.server.liste()).eintraege.single;
        expect(e.beginn, dez(1, 20, 5));
        expect(e.ende, dez(2, 6, 40));
        expect(e.unterbrStillen, 1);
        expect(e.unterbrWindel, 1);
        expect(dienst.meldungenAbholen(), isEmpty);
      },
    );

    test('Tipps am Schlaf, der schon auf dem Server läuft', () async {
      final Eintrag e = await dienst.start();
      await dienst.liste(); // letzter Stand vom Server
      server.erreichbar = false;
      server.aufrufe.clear();

      uhr.jetzt = dez(1, 23);
      final Eintrag gezaehlt = await dienst.unterbrechung(Grund.windel, 1);
      expect(gezaehlt.id, e.id);
      expect(gezaehlt.unterbrWindel, 1);
      uhr.jetzt = dez(2, 6);
      final Eintrag fertig = await dienst.stop();
      expect(fertig.id, e.id);
      expect(fertig.ende, dez(2, 6));
      expect(dienst.wartend, 2);

      server.erreichbar = true;
      await dienst.nachreichen();

      expect(server.geschrieben, <String>[
        'unterbrechung windel 1',
        'stop 2026-12-02T05:00:00Z',
      ]);
      final Eintrag aufServer = (await server.server.liste()).eintraege.single;
      expect(aufServer.ende, dez(2, 6));
      expect(aufServer.unterbrWindel, 1);
    });

    test('ohne Verbindung prüft die App schon selbst', () async {
      server.erreichbar = false;
      await expectLater(dienst.stop(), abgelehnt(409, 'Es läuft kein Schlaf.'));
      await expectLater(
        dienst.unterbrechung(Grund.stillen, 1),
        abgelehnt(409, 'Es läuft kein Schlaf.'),
      );

      await dienst.start();
      await expectLater(
        dienst.start(),
        abgelehnt(409, 'Es läuft bereits ein Schlaf.'),
      );
      await expectLater(
        dienst.stop(),
        abgelehnt(
          400,
          'Der Schlaf hat gerade erst begonnen. Zum Verwerfen bitte den Eintrag löschen.',
        ),
      );
      // Minus bei 0 ändert nichts und wird nicht gemerkt.
      expect((await dienst.unterbrechung(Grund.windel, -1)).unterbrWindel, 0);
      expect(dienst.wartend, 1);

      for (int i = 0; i < 20; i++) {
        await dienst.unterbrechung(Grund.stillen, 1);
      }
      await expectLater(
        dienst.unterbrechung(Grund.stillen, 1),
        abgelehnt(400, 'Stillen: höchstens 20'),
      );
      expect(dienst.wartend, 21);
    });

    test('nach 24 Stunden ohne Verbindung: überfällig, Ende nötig', () async {
      server.erreichbar = false;
      await dienst.start();
      uhr.jetzt = dez(2, 21);

      expect((await dienst.status()).eintrag!.ueberfaellig, isTrue);
      await expectLater(
        dienst.stop(),
        abgelehnt(
          400,
          'Der Schlaf läuft seit über 24 Stunden. Bitte das Ende eintragen.',
        ),
      );
      final Eintrag e = await dienst.stop(ende: dez(2, 6));
      expect(e.dauerMinuten, 595);
    });
  });

  group('Ablehnung durch den Server', () {
    test('verwirft den Tipp und die davon abhängigen, mit Meldung', () async {
      server.erreichbar = false;
      await dienst.start(); // 20:05
      uhr.jetzt = dez(1, 23);
      await dienst.unterbrechung(Grund.stillen, 1);
      uhr.jetzt = dez(2, 6, 40);
      await dienst.stop();
      expect(dienst.wartend, 3);

      // Das andere Elternteil hat um 20:02 schon getippt.
      await server.server.start(beginn: dez(1, 20, 2));
      uhr.jetzt = dez(2, 7);
      server.erreichbar = true;
      await dienst.nachreichen();

      // Nur der Start wurde versucht; Zähler und Stopp hingen an ihm.
      expect(server.geschrieben, <String>['start 2026-12-01T19:05:00Z']);
      expect(dienst.wartend, 0);
      expect(dienst.meldungenAbholen(), <String>[
        'Der gemerkte Tipp „Schläft jetzt“ von 20:05 wurde nicht übernommen: '
            'Es läuft bereits ein Schlaf. '
            'Damit entfallen auch 2 weitere gemerkte Tipps.',
      ]);
      expect(dienst.meldungenAbholen(), isEmpty, reason: 'nur einmal');

      // Danach gilt der Stand des Servers.
      final Status status = await dienst.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.beginn, dez(1, 20, 2));
      expect(status.eintrag!.unterbrStillen, 0);
    });

    test('unabhängige Tipps danach werden trotzdem gesendet', () async {
      // Schlaf A läuft seit 19:00 und ist der App bekannt.
      await dienst.start(beginn: dez(1, 19));
      await dienst.liste();
      server.erreichbar = false;
      server.aufrufe.clear();

      uhr.jetzt = dez(1, 19, 30);
      await dienst.unterbrechung(Grund.stillen, 1);
      uhr.jetzt = dez(1, 20);
      await dienst.stop();
      uhr.jetzt = dez(1, 21);
      await dienst.start();
      uhr.jetzt = dez(1, 21, 30);
      await dienst.unterbrechung(Grund.windel, 1);
      expect(dienst.wartend, 4);

      // Inzwischen hat das andere Gerät Schlaf A um 19:45 beendet.
      await server.server.stop(ende: dez(1, 19, 45));
      uhr.jetzt = dez(1, 22);
      server.erreichbar = true;
      await dienst.nachreichen();

      expect(server.geschrieben, <String>[
        'unterbrechung stillen 1',
        'stop 2026-12-01T19:00:00Z',
        'start 2026-12-01T20:00:00Z',
        'unterbrechung windel 1',
      ]);
      expect(dienst.meldungenAbholen(), <String>[
        'Der gemerkte Tipp „Stillen +1“ von 19:30 wurde nicht übernommen: '
            'Es läuft kein Schlaf.',
        'Der gemerkte Tipp „Aufgewacht“ von 20:00 wurde nicht übernommen: '
            'Es läuft kein Schlaf.',
      ]);
      final Liste liste = await server.server.liste();
      expect(liste.eintraege, hasLength(2));
      expect(liste.eintraege.first.beginn, dez(1, 21));
      expect(liste.eintraege.first.laeuft, isTrue);
      expect(liste.eintraege.first.unterbrWindel, 1);
      expect(liste.eintraege.last.ende, dez(1, 19, 45));
      expect(liste.eintraege.last.unterbrStillen, 0);
    });

    test('400 verwirft nur den einen Tipp', () async {
      await dienst.start(beginn: dez(1, 19));
      await dienst.liste();
      server.erreichbar = false;
      uhr.jetzt = dez(1, 21);
      await dienst.unterbrechung(Grund.stillen, 1);
      await dienst.unterbrechung(Grund.windel, 1);

      // Das andere Gerät hat Stillen inzwischen auf 20 gezählt.
      for (int i = 0; i < 20; i++) {
        await server.server.unterbrechung(Grund.stillen, 1);
      }
      server.erreichbar = true;
      await dienst.nachreichen();

      expect(dienst.meldungenAbholen(), <String>[
        'Der gemerkte Tipp „Stillen +1“ von 21:00 wurde nicht übernommen: '
            'Stillen: höchstens 20',
      ]);
      final Eintrag e = (await server.server.status()).eintrag!;
      expect(e.unterbrStillen, 20);
      expect(e.unterbrWindel, 1);
    });

    test('derselbe Beginn läuft schon: gilt als angekommen', () async {
      server.erreichbar = false;
      await dienst.start(); // 20:05
      uhr.jetzt = dez(1, 23);
      await dienst.unterbrechung(Grund.stillen, 1);

      // Derselbe Tipp ist schon auf dem Server (anderes Gerät in derselben
      // Minute oder eine verlorene Antwort).
      await server.server.start(beginn: dez(1, 20, 5));
      server.erreichbar = true;
      await dienst.nachreichen();

      expect(server.geschrieben, <String>[
        'start 2026-12-01T19:05:00Z',
        'unterbrechung stillen 1',
      ]);
      expect(dienst.meldungenAbholen(), isEmpty);
      expect((await server.server.status()).eintrag!.unterbrStillen, 1);
    });

    test('geht beim Nachreichen die Antwort verloren, entsteht kein zweiter Schlaf', () async {
      server.erreichbar = false;
      await dienst.start();
      uhr.jetzt = dez(2, 6, 40);
      await dienst.stop();

      server.erreichbar = true;
      server.antwortGehtVerloren = (String a) => a.startsWith('start');
      await dienst.nachreichen();
      expect(dienst.wartend, 2, reason: 'Ausgang unklar, also noch einmal');
      expect(dienst.offline, isTrue);

      server.antwortGehtVerloren = null;
      await dienst.nachreichen();

      expect(dienst.wartend, 0);
      expect(dienst.meldungenAbholen(), isEmpty);
      final Liste liste = await server.server.liste();
      expect(liste.eintraege.single.beginn, dez(1, 20, 5));
      expect(liste.eintraege.single.ende, dez(2, 6, 40));
    });
  });

  group('Reihenfolge und Neustart', () {
    test(
      'bricht die Verbindung mittendrin ab, bleibt der Rest in der Reihe',
      () async {
        server.erreichbar = false;
        await dienst.start();
        uhr.jetzt = dez(1, 23);
        await dienst.unterbrechung(Grund.stillen, 1);
        await dienst.unterbrechung(Grund.windel, 1);
        uhr.jetzt = dez(2, 6, 40);
        await dienst.stop();

        server.erreichbar = true;
        server.verbindungBrichtAbBei = (String a) => a.contains('windel');
        await dienst.nachreichen();

        expect(server.geschrieben, <String>[
          'start 2026-12-01T19:05:00Z',
          'unterbrechung stillen 1',
        ]);
        expect(dienst.wartend, 2);
        expect(dienst.offline, isTrue);

        server.verbindungBrichtAbBei = null;
        server.erreichbar = true;
        await dienst.nachreichen();

        expect(server.geschrieben, <String>[
          'start 2026-12-01T19:05:00Z',
          'unterbrechung stillen 1',
          'unterbrechung windel 1',
          'stop 2026-12-02T05:40:00Z',
        ]);
        expect(dienst.wartend, 0);
        final Eintrag e = (await server.server.liste()).eintraege.single;
        expect(e.unterbrStillen, 1);
        expect(e.unterbrWindel, 1);
      },
    );

    test('die Warteschlange überlebt einen Neustart', () async {
      server.erreichbar = false;
      await dienst.start();
      uhr.jetzt = dez(1, 23);
      await dienst.unterbrechung(Grund.sonstiges, 1);
      expect(dienst.wartend, 2);

      // Neustart der App: neuer Dienst, derselbe Speicher.
      final OfflineService neu = neuerDienst();
      expect(neu.wartend, 2);
      final Status erwartet = await neu.status();
      expect(erwartet.laeuft, isTrue);
      expect(erwartet.eintrag!.beginn, dez(1, 20, 5));
      expect(erwartet.eintrag!.unterbrSonstiges, 1);

      server.erreichbar = true;
      await neu.nachreichen();

      expect(server.geschrieben, <String>[
        'start 2026-12-01T19:05:00Z',
        'unterbrechung sonstiges 1',
      ]);
      expect(neu.wartend, 0);
      expect(neuerDienst().wartend, 0);
    });

    test('auch der letzte Stand des Servers überlebt den Neustart', () async {
      await dienst.start(beginn: dez(1, 19));
      await dienst.liste();
      server.erreichbar = false;

      final OfflineService neu = neuerDienst();
      final Status status = await neu.status();
      expect(status.laeuft, isTrue);
      expect(status.eintrag!.beginn, dez(1, 19));
      expect(neu.offline, isTrue);
    });

    test('je Server eine eigene Warteschlange', () async {
      server.erreichbar = false;
      await dienst.start();

      final OfflineService anderer = neuerDienst(
        k: 'schlaf:apiKey|https://anders.invalid/schlaf-tracker/api.php',
      );
      expect(anderer.wartend, 0);
      expect(neuerDienst().wartend, 1);
    });

    test('Tipps lassen sich speichern und wieder lesen', () {
      final Tipp tipp = Tipp(
        nr: 7,
        art: TippArt.unterbrechung,
        zeit: dez(1, 23),
        gruppe: 5,
        grund: Grund.windel,
        schritt: -1,
      );
      final Tipp gelesen = Tipp.fromJson(tipp.toJson())!;
      expect(gelesen.nr, 7);
      expect(gelesen.art, TippArt.unterbrechung);
      expect(gelesen.zeit, dez(1, 23));
      expect(gelesen.gruppe, 5);
      expect(gelesen.grund, Grund.windel);
      expect(gelesen.schritt, -1);
      expect(Tipp.fromJson(<String, dynamic>{'art': 'unbekannt'}), isNull);
    });

    test('ein beschädigter Speicher ergibt eine leere Warteschlange', () async {
      await prefs.setString('${Warteschlange.praefix}$kennung', '{kaputt');
      expect(neuerDienst().wartend, 0);
    });
  });

  group('Rückgängig ohne Verbindung', () {
    test(
      'nach „Schläft jetzt“: der gemerkte Start verschwindet samt Anhang',
      () async {
        await dienst.liste(); // letzter Stand vom Server: leer
        server.aufrufe.clear();
        server.erreichbar = false;
        final Eintrag e = await dienst.start();
        await dienst.unterbrechung(Grund.stillen, 1);
        expect(dienst.wartend, 2);

        await dienst.delete(e.id);

        expect(dienst.wartend, 0);
        expect((await dienst.status()).laeuft, isFalse);
        server.erreichbar = true;
        await dienst.nachreichen();
        expect(server.geschrieben, isEmpty);
      },
    );

    test('nach „Aufgewacht“: der gemerkte Stopp verschwindet', () async {
      server.erreichbar = false;
      final Eintrag e = await dienst.start();
      uhr.jetzt = dez(2, 6, 40);
      final Eintrag fertig = await dienst.stop();
      expect(fertig.id, e.id);

      final Eintrag offen = await dienst.update(
        fertig.id,
        const EintragAenderung.wiederOeffnen(),
      );

      expect(offen.laeuft, isTrue);
      expect(offen.id, e.id);
      expect(dienst.wartend, 1);
      expect((await dienst.status()).laeuft, isTrue);
    });

    test(
      'der eben auf dem Server begonnene Schlaf: Löschen wird gemerkt',
      () async {
        final Eintrag e = await dienst.start();
        await dienst.liste();
        server.erreichbar = false;
        server.aufrufe.clear();
        await dienst.unterbrechung(Grund.stillen, 1);

        await dienst.delete(e.id);

        // Der Zähler-Tipp am gelöschten Schlaf ist hinfällig.
        expect(dienst.wartend, 1);
        final Status erwartet = await dienst.status();
        expect(erwartet.laeuft, isFalse);
        expect((await dienst.liste()).eintraege, isEmpty);

        server.erreichbar = true;
        await dienst.nachreichen();
        expect(server.geschrieben, <String>['delete ${e.id}']);
        expect((await server.server.liste()).eintraege, isEmpty);
      },
    );

    test(
      'nach dem Nachreichen trifft Rückgängig den Eintrag des Servers',
      () async {
        server.erreichbar = false;
        final Eintrag e = await dienst.start();
        server.erreichbar = true;
        await dienst.nachreichen();
        final int echteId = (await server.server.status()).eintrag!.id;

        await dienst.delete(e.id);

        expect(server.geschrieben.last, 'delete $echteId');
        expect((await server.server.status()).laeuft, isFalse);
      },
    );
  });

  group('geht nur mit Verbindung', () {
    const String text =
        'Das geht nur mit Verbindung zum Server. Bitte später noch einmal versuchen.';

    test('Nachtragen, Bearbeiten und Löschen älterer Einträge', () async {
      final Eintrag alt = await dienst.add(
        EintragEingabe(beginn: dez(1, 9), ende: dez(1, 10)),
      );
      await dienst.liste();
      server.erreichbar = false;

      await expectLater(
        dienst.add(EintragEingabe(beginn: dez(1, 12), ende: dez(1, 13))),
        abgelehnt(isNull, text),
      );
      await expectLater(
        dienst.update(alt.id, const EintragAenderung(unterbrWindel: 1)),
        abgelehnt(isNull, text),
      );
      await expectLater(dienst.delete(alt.id), abgelehnt(isNull, text));
      await expectLater(
        dienst.unterbrechung(Grund.windel, 1, id: alt.id),
        abgelehnt(isNull, text),
      );
      await expectLater(
        dienst.update(alt.id, const EintragAenderung.wiederOeffnen()),
        abgelehnt(isNull, text),
      );
      expect(dienst.wartend, 0);
    });

    test(
      'ein gemerkter Schlaf lässt sich erst nach dem Senden bearbeiten',
      () async {
        server.erreichbar = false;
        final Eintrag e = await dienst.start();
        await expectLater(
          dienst.update(e.id, EintragAenderung(beginn: dez(1, 20))),
          abgelehnt(isNull, text),
        );
      },
    );

    test('ältere Seiten der Liste', () async {
      server.erreichbar = false;
      await expectLater(
        dienst.liste(vor: 5),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler e) => e.istNetzfehler,
            'istNetzfehler',
            isTrue,
          ),
        ),
      );
    });
  });

  group('Lesen ohne Verbindung', () {
    test('ohne früheren Stand: Netzfehler', () async {
      server.erreichbar = false;
      await expectLater(
        dienst.status(),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler e) => e.istNetzfehler,
            'istNetzfehler',
            isTrue,
          ),
        ),
      );
      await expectLater(dienst.liste(), throwsA(isA<SchlafFehler>()));
      expect(dienst.offline, isTrue);
    });

    test(
      'mit früherem Stand: letzter Stand des Servers, Dauer läuft weiter',
      () async {
        await dienst.add(EintragEingabe(beginn: dez(1, 9), ende: dez(1, 10)));
        uhr.jetzt = dez(1, 20, 5);
        await dienst.start();
        await dienst.liste();
        server.erreichbar = false;
        uhr.jetzt = dez(1, 22, 5);

        final Status status = await dienst.status();
        expect(status.laeuft, isTrue);
        expect(status.eintrag!.dauerMinuten, 120);
        expect(status.heute.tagMinuten, 60);
        expect(dienst.offline, isTrue);

        final Liste liste = await dienst.liste();
        expect(liste.eintraege, hasLength(2));
        expect(liste.eintraege.first.laeuft, isTrue);
      },
    );

    test(
      'Antworten auf Schreiben halten den gemerkten Stand aktuell',
      () async {
        await dienst.liste(); // leerer Stand
        final Eintrag e = await dienst.start();
        await dienst.unterbrechung(Grund.stillen, 1);
        server.erreichbar = false;

        final Status status = await dienst.status();
        expect(status.eintrag!.id, e.id);
        expect(status.eintrag!.unterbrStillen, 1);
      },
    );
  });

  group('Fehler, die keine Ablehnung sind', () {
    test('401 beim Nachreichen: Tipps bleiben, der Fehler kommt an', () async {
      server.erreichbar = false;
      await dienst.start();
      server.erreichbar = true;
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);

      await expectLater(dienst.status(), abgelehnt(401, 'Nicht angemeldet'));
      expect(dienst.wartend, 1);
      expect(dienst.meldungenAbholen(), isEmpty);

      // Schlüssel berichtigt: Jetzt geht der Tipp durch.
      server.fehler = null;
      final Status status = await dienst.status();
      expect(dienst.wartend, 0);
      expect(status.eintrag!.beginn, dez(1, 20, 5));
    });
  });

  group('Hinweise an die Oberfläche', () {
    test('meldet Änderungen an wartend und offline', () async {
      int meldungen = 0;
      dienst.addListener(() => meldungen++);

      server.erreichbar = false;
      await dienst.start();
      expect(meldungen, greaterThan(0));

      final int vorher = meldungen;
      server.erreichbar = true;
      await dienst.nachreichen();
      expect(meldungen, greaterThan(vorher));
      expect(dienst.offline, isFalse);
    });

    test('dispose gibt auch den Server frei', () {
      final OfflineService eigener = neuerDienst();
      eigener.dispose();
      expect(server.entsorgt, isTrue);
    });
  });
}
