import 'dart:ui' show AppLifecycleState;

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/services/schlaf_service.dart';
import 'package:schlaf/services/verlauf_ablauf.dart';
import 'package:schlaf/settings/app_settings.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hilfen/fake_dienst.dart';
import '../hilfen/test_speicher.dart';

const String adresse = 'https://test.invalid/schlaf-tracker/api.php';

void main() {
  late Uhr uhr;
  late FakeDienst server;
  late SharedPreferences prefs;
  late AppSettings einstellungen;
  late AppState state;

  /// Wie oft ein Dienst gebaut wurde, getrennt nach „mit Warteschlange“.
  late List<bool> gebaut;

  /// Der Zustand spricht direkt mit dem nachgestellten Dienst.
  AppState direkt() => AppState(
    einstellungen,
    jetzt: uhr.call,
    wiederholung: null,
    dienstBauen: (AppSettings e, {required bool mitWarteschlange}) {
      gebaut.add(mitWarteschlange);
      return server;
    },
  );

  /// Wie im Server-Modus: Warteschlange vor dem nachgestellten Server.
  AppState mitWarteschlange({Duration? wiederholung}) => AppState(
    einstellungen,
    jetzt: uhr.call,
    wiederholung: wiederholung,
    dienstBauen: (AppSettings e, {required bool mitWarteschlange}) {
      gebaut.add(mitWarteschlange);
      if (!mitWarteschlange) return server;
      return OfflineService(
        server: server,
        kennung: e.warteschlangenKennung,
        prefs: prefs,
        jetzt: uhr.call,
      );
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    einstellungen = await AppSettings.laden(
      prefs: prefs,
      geheim: TestSpeicher(),
    );
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, adresse);
    uhr = Uhr(dez(2, 15));
    server = FakeDienst(uhr.call);
    gebaut = <bool>[];
    state = direkt();
  });

  tearDown(() async {
    state.dispose();
    await server.server.schliessen();
  });

  /// Eine Nacht von 20:05 bis 06:40 auf dem Server.
  Future<Eintrag> nacht() => server.server.add(
    EintragEingabe(beginn: dez(1, 20, 5), ende: dez(2, 6, 40)),
  );

  group('laden', () {
    test('vor dem ersten Laden ist der Zustand unbekannt', () {
      expect(state.zustand, Zustand.unbekannt);
      expect(state.geladen, isFalse);
      expect(state.status, isNull);
      expect(state.eintraege, isEmpty);
      expect(state.heute, Heute.leer);
      expect(state.laufender, isNull);
      expect(state.weiterschlafbar, isNull);
      expect(state.rueckgaengig, isNull);
      expect(state.fehler, isNull);
      expect(state.meldung, isNull);
      expect(state.anmeldungNoetig, isFalse);
      expect(gebaut, isEmpty, reason: 'der Dienst entsteht erst bei Bedarf');
    });

    test('leerer Bestand: wach, ohne „seit“', () async {
      await state.laden();

      expect(state.zustand, Zustand.wach);
      expect(state.geladen, isTrue);
      expect(state.wachSeit, isNull);
      expect(state.wachMinuten, isNull);
      expect(state.eintraege, isEmpty);
      expect(state.weitere, isFalse);
      expect(state.fehler, isNull);
      expect(server.aufrufe, <String>['status', 'liste limit=30']);
    });

    test('wach seit dem letzten Ende; die Dauer läuft mit der Uhr', () async {
      await nacht();
      await state.laden();

      expect(state.zustand, Zustand.wach);
      expect(state.wachSeit, dez(2, 6, 40));
      expect(state.wachMinuten, 500);
      expect(state.heute.minuten, 400);
      expect(state.eintraege.single.dauerMinuten, 635);

      uhr.jetzt = dez(2, 15, 10);
      expect(state.wachMinuten, 510);
    });

    test('schläft; die Dauer läuft mit der Uhr', () async {
      uhr.jetzt = dez(2, 13);
      final Eintrag e = await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();

      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.id, e.id);
      expect(state.schlafMinuten, 120);
      expect(state.wachSeit, isNull);
      expect(state.weiterschlafbar, isNull);

      uhr.jetzt = dez(2, 15, 30);
      expect(state.schlafMinuten, 150);
    });

    test('überfällig, wenn der Schlaf seit über 24 Stunden läuft', () async {
      uhr.jetzt = dez(1, 13);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();

      expect(state.zustand, Zustand.ueberfaellig);
      expect(state.schlafMinuten, 1440);
    });

    test('wird überfällig, während die App offen ist', () async {
      uhr.jetzt = dez(1, 16);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();
      expect(state.zustand, Zustand.schlaeft);

      uhr.jetzt = dez(2, 16, 1);
      expect(state.zustand, Zustand.ueberfaellig);
    });

    test('zeigt während des Ladens „lädt“ und meldet sich danach', () async {
      final List<bool> gesehen = <bool>[];
      state.addListener(() => gesehen.add(state.laedt));

      await state.laden();

      expect(gesehen.first, isTrue);
      expect(gesehen.last, isFalse);
      expect(state.laedt, isFalse);
    });

    test('Fehler beim Laden: Text des Servers, alter Stand bleibt', () async {
      await nacht();
      await state.laden();
      server.fehler = const SchlafFehler('Interner Fehler', 500);

      await state.laden();

      expect(state.fehler, 'Interner Fehler');
      expect(state.anmeldungNoetig, isFalse);
      expect(state.eintraege, hasLength(1), reason: 'der alte Stand bleibt');

      server.fehler = null;
      await state.laden();
      expect(state.fehler, isNull);
    });
  });

  group('Schläft jetzt', () {
    test('wach → schläft, mit Rückgängig', () async {
      await state.laden();

      expect(await state.schlaeftJetzt(), isNull);

      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.beginn, dez(2, 15));
      expect(state.eintraege.single.laeuft, isTrue);
      expect(state.rueckgaengig!.art, RueckgaengigArt.start);
      expect(state.rueckgaengig!.id, state.laufender!.id);
      expect(state.rueckgaengig!.hinweis, 'Schlaf begonnen');
      expect(state.fehler, isNull);
      expect(server.geschrieben, <String>['start']);
    });

    test(
      '409: Das andere Gerät war schneller, der Stand wird neu geladen',
      () async {
        await state.laden();
        uhr.jetzt = dez(2, 15, 3);
        final Eintrag anderer = await server.server.start(
          beginn: dez(2, 15, 1),
        );
        expect(
          state.zustand,
          Zustand.wach,
          reason: 'die App weiß es noch nicht',
        );

        expect(await state.schlaeftJetzt(), isNull);

        expect(state.zustand, Zustand.schlaeft);
        expect(state.laufender!.id, anderer.id);
        expect(state.laufender!.beginn, dez(2, 15, 1));
        expect(
          state.meldung,
          'Es läuft bereits ein Schlaf. Der Stand wurde neu geladen.',
        );
        expect(state.fehler, isNull);
        expect(state.rueckgaengig, isNull, reason: 'nicht unser Schlaf');
      },
    );

    test('400: Fehlertext des Servers, der Zustand bleibt', () async {
      await state.laden();
      server.fehlerEinmal = const SchlafFehler(
        'Der Beginn liegt in der Zukunft.',
        400,
      );

      expect(await state.schlaeftJetzt(), 'Der Beginn liegt in der Zukunft.');

      expect(state.fehler, 'Der Beginn liegt in der Zukunft.');
      expect(state.zustand, Zustand.wach);
      expect(state.rueckgaengig, isNull);
      expect(state.anmeldungNoetig, isFalse);
    });

    test('ein zweiter Tipp, solange der erste läuft, zählt nicht', () async {
      await state.laden();

      final List<String?> ergebnisse = await Future.wait(<Future<String?>>[
        state.schlaeftJetzt(),
        state.schlaeftJetzt(),
      ]);

      expect(ergebnisse, <String?>[null, null]);
      expect(server.geschrieben, <String>['start']);
      expect(state.meldung, isNull);
    });
  });

  group('Aufgewacht', () {
    test('schläft → wach, mit Rückgängig und Meldung', () async {
      uhr.jetzt = dez(1, 20, 5);
      await server.server.start();
      uhr.jetzt = dez(2, 6, 40);
      await state.laden();

      expect(await state.aufgewacht(), isNull);

      expect(state.zustand, Zustand.wach);
      expect(state.wachSeit, dez(2, 6, 40));
      expect(state.heute.minuten, 400);
      expect(state.eintraege.single.ende, dez(2, 6, 40));
      expect(state.rueckgaengig!.art, RueckgaengigArt.stop);
      expect(state.rueckgaengig!.id, state.eintraege.single.id);
      expect(state.rueckgaengig!.hinweis, 'Schlaf beendet');
      expect(state.meldung, 'Aufgewacht nach 10 Std 35 Min');
      expect(server.geschrieben, <String>['stop']);
    });

    test('409: Das andere Gerät hat schon beendet', () async {
      uhr.jetzt = dez(2, 13);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();
      await server.server.stop(ende: dez(2, 14, 30));

      expect(await state.aufgewacht(), isNull);

      expect(state.zustand, Zustand.wach);
      expect(state.wachSeit, dez(2, 14, 30));
      expect(
        state.meldung,
        'Es läuft kein Schlaf. Der Stand wurde neu geladen.',
      );
      expect(state.fehler, isNull);
      expect(state.rueckgaengig, isNull);
    });

    test('400: in der Minute des Beginns', () async {
      await state.laden();
      await state.schlaeftJetzt();

      const String text =
          'Der Schlaf hat gerade erst begonnen. Zum Verwerfen bitte den Eintrag löschen.';
      expect(await state.aufgewacht(), text);

      expect(state.fehler, text);
      expect(state.zustand, Zustand.schlaeft);
      expect(state.rueckgaengig!.art, RueckgaengigArt.start);
    });
  });

  group('Zähler', () {
    setUp(() async {
      uhr.jetzt = dez(2, 13);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();
      server.aufrufe.clear();
    });

    test('plus und minus speichern sofort, ohne alles neu zu laden', () async {
      expect(await state.zaehler(Grund.stillen, 1), isNull);
      expect(await state.zaehler(Grund.stillen, 1), isNull);
      expect(await state.zaehler(Grund.windel, 1), isNull);
      expect(await state.zaehler(Grund.stillen, -1), isNull);

      expect(state.laufender!.unterbrStillen, 1);
      expect(state.laufender!.unterbrWindel, 1);
      expect(state.laufender!.unterbrechungen, 2);
      expect(
        state.eintraege.single.unterbrStillen,
        1,
        reason: 'auch in der Liste',
      );
      expect(server.aufrufe, <String>[
        'unterbrechung stillen 1',
        'unterbrechung stillen 1',
        'unterbrechung windel 1',
        'unterbrechung stillen -1',
      ]);
    });

    test('schnelle Tipps hintereinander zählen alle', () async {
      await Future.wait(<Future<String?>>[
        state.zaehler(Grund.sonstiges, 1),
        state.zaehler(Grund.sonstiges, 1),
        state.zaehler(Grund.sonstiges, 1),
      ]);

      expect(state.laufender!.unterbrSonstiges, 3);
      expect((await server.server.status()).eintrag!.unterbrSonstiges, 3);
    });

    test('minus bei 0 bleibt 0', () async {
      expect(await state.zaehler(Grund.windel, -1), isNull);
      expect(state.laufender!.unterbrWindel, 0);
      expect(state.fehler, isNull);
    });

    test('über 20: Fehlertext des Servers', () async {
      for (int i = 0; i < 20; i++) {
        await server.server.unterbrechung(Grund.stillen, 1);
      }
      await state.laden();

      expect(await state.zaehler(Grund.stillen, 1), 'Stillen: höchstens 20');
      expect(state.fehler, 'Stillen: höchstens 20');
      expect(state.laufender!.unterbrStillen, 20);
    });

    test('409: Der Schlaf wurde inzwischen beendet', () async {
      await server.server.stop(ende: dez(2, 14, 30));

      expect(await state.zaehler(Grund.stillen, 1), isNull);

      expect(state.zustand, Zustand.wach);
      expect(
        state.meldung,
        'Es läuft kein Schlaf. Der Stand wurde neu geladen.',
      );
    });

    test('ohne laufenden Schlaf geschieht nichts', () async {
      await server.server.stop(ende: dez(2, 14, 30));
      await state.laden();
      server.aufrufe.clear();

      expect(await state.zaehler(Grund.stillen, 1), isNull);
      expect(server.aufrufe, isEmpty);
    });
  });

  group('Rückgängig', () {
    test('nach „Schläft jetzt“: löscht den eben begonnenen Eintrag', () async {
      await nacht();
      await state.laden();
      await state.schlaeftJetzt();
      final int id = state.laufender!.id;
      // Ein Zähler-Tipp nimmt das Rückgängig nicht weg.
      await state.zaehler(Grund.stillen, 1);
      expect(state.rueckgaengig, isNotNull);

      expect(await state.rueckgaengigMachen(), isNull);

      expect(state.zustand, Zustand.wach);
      expect(state.wachSeit, dez(2, 6, 40));
      expect(state.eintraege, hasLength(1));
      expect(state.rueckgaengig, isNull);
      expect(state.meldung, 'Zurückgenommen');
      expect(server.geschrieben.last, 'delete $id');
    });

    test('nach „Aufgewacht“: öffnet den Eintrag wieder (ende: null)', () async {
      uhr.jetzt = dez(2, 13);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();
      await state.aufgewacht();
      final int id = state.eintraege.single.id;
      state.meldungGelesen();

      expect(await state.rueckgaengigMachen(), isNull);

      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.id, id);
      expect(state.laufender!.beginn, dez(2, 13));
      expect(state.rueckgaengig, isNull);
      expect(state.meldung, 'Schläft weiter');
      expect(server.geschrieben.last, 'update {id: $id, ende: null}');
    });

    test('ohne Vormerkung geschieht nichts', () async {
      await state.laden();
      server.aufrufe.clear();
      expect(await state.rueckgaengigMachen(), isNull);
      expect(server.aufrufe, isEmpty);
    });

    test('schlägt es fehl, kommt der Text des Servers', () async {
      await state.laden();
      await state.schlaeftJetzt();
      // Das andere Gerät hat den Eintrag schon gelöscht.
      await server.server.delete(state.laufender!.id);

      expect(
        await state.rueckgaengigMachen(),
        'Diesen Eintrag gibt es nicht (mehr).',
      );

      expect(state.fehler, 'Diesen Eintrag gibt es nicht (mehr).');
      expect(state.zustand, Zustand.wach, reason: 'neu geladen');
      expect(state.rueckgaengig, isNull);
    });

    test('verfällt bei Nachtragen, Bearbeiten, Löschen und von Hand', () async {
      await state.laden();
      await state.schlaeftJetzt();
      expect(state.rueckgaengig, isNotNull);
      await state.nachtragen(
        EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)),
      );
      expect(state.rueckgaengig, isNull);

      await state.loeschen(state.laufender!.id);
      await state.schlaeftJetzt();
      expect(state.rueckgaengig, isNotNull);
      state.rueckgaengigVerwerfen();
      expect(state.rueckgaengig, isNull);
    });
  });

  group('Schläft weiter', () {
    test('am neuesten beendeten Eintrag, solange keiner läuft', () async {
      await nacht();
      final Eintrag nickerchen = await server.server.add(
        EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14)),
      );
      await state.laden();
      expect(state.weiterschlafbar!.id, nickerchen.id);

      expect(await state.schlaeftWeiter(), isNull);

      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.id, nickerchen.id);
      expect(state.schlafMinuten, 120);
      expect(state.weiterschlafbar, isNull);
      expect(state.meldung, 'Schläft weiter');
      expect(state.rueckgaengig, isNull);
      expect(
        server.geschrieben.last,
        'update {id: ${nickerchen.id}, ende: null}',
      );
    });

    test(
      'ohne Einträge oder bei laufendem Schlaf gibt es nichts zu öffnen',
      () async {
        await state.laden();
        expect(state.weiterschlafbar, isNull);
        expect(await state.schlaeftWeiter(), isNull);
        expect(server.geschrieben, isEmpty);

        await nacht();
        await state.schlaeftJetzt();
        expect(state.weiterschlafbar, isNull);
      },
    );

    test('lehnt der Server ab, kommt sein Text', () async {
      // Der neueste Eintrag begann vor über 24 Stunden.
      await server.server.add(
        EintragEingabe(beginn: dez(1, 13), ende: dez(1, 14)),
      );
      await state.laden();

      final String? text = await state.schlaeftWeiter();

      expect(
        text,
        startsWith('Ein laufender Schlaf kann höchstens 24 Stunden'),
      );
      expect(state.fehler, text);
      expect(state.zustand, Zustand.wach);
    });
  });

  group('überfällig', () {
    setUp(() async {
      uhr.jetzt = dez(1, 13);
      await server.server.start();
      uhr.jetzt = dez(2, 15);
      await state.laden();
    });

    test('„Aufgewacht“ ohne Ende lehnt der Server ab', () async {
      const String text =
          'Der Schlaf läuft seit über 24 Stunden. Bitte das Ende eintragen.';
      expect(await state.aufgewacht(), text);
      expect(state.zustand, Zustand.ueberfaellig);
    });

    test('Ende eintragen', () async {
      expect(await state.endeEintragen(dez(1, 14, 30)), isNull);

      expect(state.zustand, Zustand.wach);
      expect(state.eintraege.single.dauerMinuten, 90);
      expect(state.rueckgaengig, isNull);
      expect(server.geschrieben.last, 'stop 2026-12-01T13:30:00Z');
    });

    test(
      'Ende eintragen: Fehlertext für den Dialog, nicht für die Startseite',
      () async {
        expect(
          await state.endeEintragen(dez(2, 14)),
          'Ein Schlaf kann höchstens 24 Stunden dauern.',
        );
        expect(state.fehler, isNull);
        expect(state.zustand, Zustand.ueberfaellig);
      },
    );

    test('Eintrag löschen', () async {
      expect(await state.loeschen(state.laufender!.id), isNull);
      expect(state.zustand, Zustand.wach);
      expect(state.eintraege, isEmpty);
    });
  });

  group('Nachtragen, Bearbeiten, Löschen', () {
    test('nachtragen', () async {
      await state.laden();

      expect(
        await state.nachtragen(
          EintragEingabe(
            beginn: dez(1, 20, 5),
            ende: dez(2, 6, 40),
            unterbrStillen: 3,
            notiz: 'unruhig',
          ),
        ),
        isNull,
      );

      expect(state.eintraege.single.dauerMinuten, 635);
      expect(state.eintraege.single.unterbrStillen, 3);
      expect(state.eintraege.single.notiz, 'unruhig');
      expect(state.wachSeit, dez(2, 6, 40));
    });

    test('Überschneidung: Fehlertext des Servers für den Dialog', () async {
      await nacht();
      await state.laden();

      final String? text = await state.nachtragen(
        EintragEingabe(beginn: dez(2, 6), ende: dez(2, 8)),
      );

      expect(
        text,
        'Der Zeitraum überschneidet sich mit einem anderen Eintrag (01.12. 20:05, bis 06:40).',
      );
      expect(state.fehler, isNull, reason: 'der Dialog zeigt den Text selbst');
      expect(state.meldung, isNull);
      expect(state.eintraege, hasLength(1));
    });

    test('bearbeiten', () async {
      final Eintrag e = await nacht();
      await state.laden();

      expect(
        await state.bearbeiten(
          e.id,
          EintragAenderung(
            ende: Wert<DateTime?>(dez(2, 7)),
            unterbrWindel: 1,
            notiz: const Wert<String?>('spät eingeschlafen'),
          ),
        ),
        isNull,
      );

      expect(state.eintraege.single.ende, dez(2, 7));
      expect(state.eintraege.single.unterbrWindel, 1);
      expect(state.eintraege.single.notiz, 'spät eingeschlafen');
      expect(state.wachSeit, dez(2, 7));

      expect(
        await state.bearbeiten(e.id, EintragAenderung(beginn: dez(2, 8))),
        'Das Ende muss nach dem Beginn liegen.',
      );
      expect(state.fehler, isNull);
    });

    test('löschen', () async {
      final Eintrag e = await nacht();
      await state.laden();

      expect(await state.loeschen(e.id), isNull);
      expect(state.eintraege, isEmpty);

      expect(
        await state.loeschen(e.id),
        'Diesen Eintrag gibt es nicht (mehr).',
      );
    });
  });

  group('Ältere anzeigen', () {
    setUp(() async {
      // 35 Schläfchen, jede Stunde eines, das neueste am 02.12. um 12:00.
      for (int i = 0; i < 35; i++) {
        final DateTime beginn = dez(2, 12).subtract(Duration(hours: i));
        await server.server.add(
          EintragEingabe(
            beginn: beginn,
            ende: beginn.add(const Duration(minutes: 30)),
          ),
        );
      }
      await state.laden();
      server.aufrufe.clear();
    });

    test('lädt die nächste Seite und hängt sie an', () async {
      expect(state.eintraege, hasLength(30));
      expect(state.weitere, isTrue);
      final int letzte = state.eintraege.last.id;

      expect(await state.aeltereAnzeigen(), isNull);

      expect(state.eintraege, hasLength(35));
      expect(state.weitere, isFalse);
      expect(server.aufrufe, <String>['liste limit=30 vor=$letzte']);
      expect(
        state.eintraege.map((Eintrag e) => e.id).toSet(),
        hasLength(35),
        reason: 'kein Eintrag doppelt',
      );
      // Älteste zuletzt.
      expect(
        state.eintraege.last.beginn,
        dez(2, 12).subtract(const Duration(hours: 34)),
      );
    });

    test('beim Neuladen bleiben die aufgeklappten Einträge sichtbar', () async {
      await state.aeltereAnzeigen();
      server.aufrufe.clear();

      await state.laden();

      expect(state.eintraege, hasLength(35));
      expect(server.aufrufe, <String>['status', 'liste limit=35']);
    });

    test('gibt es keine weiteren, geschieht nichts', () async {
      await state.aeltereAnzeigen();
      server.aufrufe.clear();
      expect(await state.aeltereAnzeigen(), isNull);
      expect(server.aufrufe, isEmpty);
    });
  });

  group('401: Einstellungen öffnen', () {
    test('beim Laden', () async {
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);

      await state.laden();

      expect(state.anmeldungNoetig, isTrue);
      expect(state.fehler, 'Nicht angemeldet');
      expect(state.zustand, Zustand.unbekannt);

      // Nach berichtigtem Schlüssel ist das Signal wieder weg.
      server.fehler = null;
      await state.laden();
      expect(state.anmeldungNoetig, isFalse);
      expect(state.fehler, isNull);
      expect(state.zustand, Zustand.wach);
    });

    test('bei einem Tipp', () async {
      await state.laden();
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);

      expect(await state.schlaeftJetzt(), 'Nicht angemeldet');

      expect(state.anmeldungNoetig, isTrue);
      expect(state.zustand, Zustand.wach);
    });

    test('in einem Dialog', () async {
      await state.laden();
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);

      expect(
        await state.nachtragen(
          EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)),
        ),
        'Nicht angemeldet',
      );
      expect(state.anmeldungNoetig, isTrue);
    });

    test('fehlende Einstellungen führen ebenfalls dorthin', () async {
      server.fehler = const SchlafFehler.einstellung(
        'Die Adresse des Servers fehlt. Bitte in den Einstellungen eintragen.',
      );
      await state.laden();
      expect(state.anmeldungNoetig, isTrue);
    });
  });

  group('Meldungen und Fehler', () {
    test('lassen sich als gelesen abhaken', () async {
      await state.laden();
      server.fehlerEinmal = const SchlafFehler('Interner Fehler', 500);
      await state.schlaeftJetzt();
      expect(state.fehler, 'Interner Fehler');

      int meldungen = 0;
      state.addListener(() => meldungen++);
      state.fehlerGelesen();
      expect(state.fehler, isNull);
      expect(meldungen, 1);

      await state.schlaeftJetzt();
      uhr.jetzt = dez(2, 16);
      await state.aufgewacht();
      expect(state.meldung, 'Aufgewacht nach 1 Std');
      state.meldungGelesen();
      expect(state.meldung, isNull);
    });

    test('der nächste Tipp räumt den alten Fehler weg', () async {
      await state.laden();
      server.fehlerEinmal = const SchlafFehler('Interner Fehler', 500);
      await state.schlaeftJetzt();
      expect(state.fehler, isNotNull);

      await state.schlaeftJetzt();
      expect(state.fehler, isNull);
      expect(state.zustand, Zustand.schlaeft);
    });

    test('ein Netzfehler ohne Warteschlange wird als Fehler gezeigt', () async {
      await state.laden();
      server.erreichbar = false;

      final String? text = await state.schlaeftJetzt();

      expect(text, 'Keine Verbindung zu test.invalid.');
      expect(state.fehler, text);
      expect(state.zustand, Zustand.wach);
      expect(state.anmeldungNoetig, isFalse);
    });
  });

  group('Zurückkehren in die App', () {
    test(
      'holt den Stand neu: Das andere Gerät hat inzwischen getippt',
      () async {
        await state.laden();
        expect(state.zustand, Zustand.wach);
        await server.server.start();

        await state.zurueckInApp();

        expect(state.zustand, Zustand.schlaeft);
      },
    );

    test('über den Lebenszyklus der App', () async {
      await state.laden();
      await server.server.start();
      server.aufrufe.clear();

      state.lebenszyklus(AppLifecycleState.paused);
      state.lebenszyklus(AppLifecycleState.inactive);
      await state.bereit;
      expect(server.aufrufe, isEmpty);

      state.lebenszyklus(AppLifecycleState.resumed);
      await state.bereit;
      expect(server.aufrufe, <String>['status', 'liste limit=30']);
      expect(state.zustand, Zustand.schlaeft);
    });
  });

  group('Einstellungen ändern', () {
    test(
      'neue Verbindung: neuer Dienst, alter Stand weg, neu geladen',
      () async {
        await nacht();
        await state.laden();
        await state.schlaeftJetzt();
        expect(gebaut, <bool>[true]);
        server.aufrufe.clear();

        await einstellungen.setzeApiKey(Anmeldeart.apiKey, 'neuer-schluessel');
        expect(state.rueckgaengig, isNull);
        await state.bereit;

        expect(gebaut, <bool>[true, true]);
        expect(
          server.entsorgt,
          isTrue,
          reason: 'der alte Dienst ist freigegeben',
        );
        expect(server.aufrufe, <String>['status', 'liste limit=30']);
        expect(state.zustand, Zustand.schlaeft);
      },
    );

    test('eine Änderung ohne Belang baut nichts neu', () async {
      await state.laden();
      server.aufrufe.clear();

      await einstellungen.setzeBasisUrl(
        Anmeldeart.cloudflare,
        'https://anders.invalid/schlaf-tracker/api.php',
      );
      await state.bereit;

      expect(gebaut, <bool>[true]);
      expect(server.aufrufe, isEmpty);
    });

    test('Betriebsart ist an den Einstellungen abzulesen', () async {
      expect(state.istLokal, isFalse);
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      expect(state.istLokal, isTrue);
    });
  });

  group('ohne Verbindung (Warteschlange)', () {
    setUp(() {
      state.dispose();
      state = mitWarteschlange();
    });

    test('ein Tipp wird gemerkt: erwarteter Zustand und Hinweis', () async {
      await state.laden();
      expect(state.offline, isFalse);
      expect(state.wartend, 0);
      server.erreichbar = false;

      expect(await state.schlaeftJetzt(), isNull);

      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.beginn, dez(2, 15));
      expect(state.wartend, 1);
      expect(state.offline, isTrue);
      expect(state.fehler, isNull);
      expect(state.rueckgaengig!.art, RueckgaengigArt.start);

      uhr.jetzt = dez(2, 15, 30);
      expect(await state.zaehler(Grund.stillen, 1), isNull);
      expect(state.laufender!.unterbrStillen, 1);
      expect(state.wartend, 2);
      expect(state.eintraege.single.unterbrStillen, 1);
    });

    test(
      'mit Verbindung wird nachgereicht und der Stand des Servers gezeigt',
      () async {
        await state.laden();
        server.erreichbar = false;
        await state.schlaeftJetzt();
        uhr.jetzt = dez(2, 16);
        await state.aufgewacht();
        expect(state.zustand, Zustand.wach);
        expect(state.wartend, 2);

        server.erreichbar = true;
        await state.laden();

        expect(state.wartend, 0);
        expect(state.offline, isFalse);
        expect(state.meldung, 'Aufgewacht nach 1 Std');
        expect(state.eintraege.single.id, greaterThan(0));
        expect(state.eintraege.single.beginn, dez(2, 15));
        expect(state.eintraege.single.ende, dez(2, 16));
        expect(server.geschrieben, <String>[
          'start 2026-12-02T14:00:00Z',
          'stop 2026-12-02T15:00:00Z',
        ]);
      },
    );

    test('lehnt der Server ab: Meldung und Stand des Servers', () async {
      await state.laden();
      server.erreichbar = false;
      await state.schlaeftJetzt(); // 15:00
      uhr.jetzt = dez(2, 15, 20);
      await state.zaehler(Grund.windel, 1);

      // Das andere Gerät hat um 14:58 getippt.
      await server.server.start(beginn: dez(2, 14, 58));
      server.erreichbar = true;
      await state.zurueckInApp();

      expect(state.wartend, 0);
      expect(
        state.meldung,
        'Der gemerkte Tipp „Schläft jetzt“ von 15:00 wurde nicht übernommen: '
        'Es läuft bereits ein Schlaf. Damit entfällt auch 1 weiterer gemerkter Tipp.',
      );
      expect(state.zustand, Zustand.schlaeft);
      expect(state.laufender!.beginn, dez(2, 14, 58));
      expect(state.laufender!.unterbrWindel, 0);
      expect(state.fehler, isNull);
      expect(
        state.rueckgaengig,
        isNull,
        reason: 'der eigene Start ist verworfen',
      );
    });

    test(
      'nach dem Nachreichen trifft Rückgängig den Eintrag des Servers',
      () async {
        await state.laden();
        server.erreichbar = false;
        await state.schlaeftJetzt();
        expect(state.rueckgaengig!.id, lessThan(0));

        server.erreichbar = true;
        await state.laden();
        final int echteId = state.laufender!.id;
        expect(echteId, greaterThan(0));
        expect(state.rueckgaengig!.id, echteId);

        expect(await state.rueckgaengigMachen(), isNull);
        expect(state.zustand, Zustand.wach);
        expect(server.geschrieben.last, 'delete $echteId');
      },
    );

    test('Rückgängig nimmt den gemerkten Tipp wieder heraus', () async {
      await state.laden();
      server.erreichbar = false;
      await state.schlaeftJetzt();
      expect(state.wartend, 1);

      expect(await state.rueckgaengigMachen(), isNull);

      expect(state.zustand, Zustand.wach);
      expect(state.wartend, 0);
      expect(state.meldung, 'Zurückgenommen');
    });

    test('Nachtragen geht ohne Verbindung nicht', () async {
      await state.laden();
      server.erreichbar = false;

      expect(
        await state.nachtragen(
          EintragEingabe(beginn: dez(2, 9), ende: dez(2, 10)),
        ),
        OfflineService.nurMitVerbindung,
      );
      expect(state.wartend, 0);
      expect(state.offline, isTrue);
    });

    test(
      'ohne Verbindung und ohne früheren Stand: Fehler beim Laden',
      () async {
        server.erreichbar = false;

        await state.laden();

        expect(state.zustand, Zustand.unbekannt);
        expect(state.fehler, 'Keine Verbindung zu test.invalid.');
        expect(state.offline, isTrue);
        expect(state.anmeldungNoetig, isFalse);
      },
    );

    test('ohne Verbindung, aber mit früherem Stand: kein Fehler', () async {
      await nacht();
      await state.laden();
      server.erreichbar = false;

      await state.laden();

      expect(state.fehler, isNull);
      expect(state.offline, isTrue);
      expect(state.zustand, Zustand.wach);
      expect(state.eintraege, hasLength(1));
    });
  });

  group('erneuter Versuch von selbst', () {
    test('solange etwas wartet, versucht die App es wieder', () async {
      state.dispose();
      state = mitWarteschlange(wiederholung: const Duration(milliseconds: 40));
      await state.laden();
      server.erreichbar = false;
      await state.schlaeftJetzt();
      expect(state.wartend, 1);

      server.erreichbar = true;
      for (int i = 0; i < 100 && state.wartend > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await state.bereit;

      expect(state.wartend, 0);
      expect(state.offline, isFalse);
      expect(state.laufender!.id, greaterThan(0));
      expect(server.geschrieben, <String>['start 2026-12-02T14:00:00Z']);
    });
  });

  group('Verlauf', () {
    test('Antwort vom Server: gelesen, ohne Stand, kein Beispiel', () async {
      final VerlaufZustand z = await state.verlaufLaden('7t');

      expect(z, isA<VerlaufDaten>());
      z as VerlaufDaten;
      expect(z.verlauf.app, 'schlaf');
      expect(z.verlauf.diagramm('laengster')!.art, VerlaufArt.kurve);
      expect(z.stand, isNull);
      expect(z.beispiel, isFalse);
      expect(server.aufrufe, <String>['verlauf 7t']);
    });

    test('im lokalen Modus sind es Beispieldaten', () async {
      expect(state.verlaufIstBeispiel, isFalse);
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      expect(state.verlaufIstBeispiel, isTrue);

      final VerlaufZustand z = await state.verlaufLaden('7t');

      expect((z as VerlaufDaten).beispiel, isTrue);
      // Beispiele kommen nicht in den Zwischenspeicher.
      expect(
        prefs.getKeys().where((String k) => k.startsWith('schlaf.verlauf.')),
        isEmpty,
      );
    });

    test('401 setzt das Signal für die Einstellungen', () async {
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);
      int meldungen = 0;
      state.addListener(() => meldungen++);

      final VerlaufZustand z = await state.verlaufLaden('7t');

      expect(z, isA<VerlaufFehler>());
      z as VerlaufFehler;
      expect(z.text, contains('Nicht angemeldet'));
      expect(z.anmeldungNoetig, isTrue);
      expect(state.anmeldungNoetig, isTrue);
      expect(meldungen, 1);
    });

    test('unbekannter Zeitraum: Fehler des Dienstes', () async {
      final VerlaufZustand z = await state.verlaufLaden('3w');

      expect((z as VerlaufFehler).text, contains('Unbekannter Zeitraum'));
      expect(state.anmeldungNoetig, isFalse);
    });

    test('ohne Verbindung: der letzte Stand dieses Zeitraums', () async {
      await state.verlaufLaden('7t');
      final DateTime geladen = uhr.jetzt;
      uhr.jetzt = dez(3, 9);
      server.erreichbar = false;

      final VerlaufZustand z = await state.verlaufLaden('7t');

      expect(z, isA<VerlaufDaten>());
      expect((z as VerlaufDaten).stand, geladen);
      expect(z.verlauf.app, 'schlaf');

      final VerlaufZustand anderer = await state.verlaufLaden('30t');
      expect((anderer as VerlaufFehler).text, startsWith('Keine Verbindung.'));
    });

    test('jede Verbindung hat ihren eigenen Stand', () async {
      await state.verlaufLaden('7t');
      await einstellungen.setzeBasisUrl(
        Anmeldeart.apiKey,
        'https://anderer.invalid/schlaf-tracker/api.php',
      );
      await state.bereit;
      server.erreichbar = false;

      final VerlaufZustand z = await state.verlaufLaden('7t');

      expect((z as VerlaufFehler).text, startsWith('Keine Verbindung.'));

      // Zurück zur ersten Verbindung: Ihr Stand ist noch da.
      await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, adresse);
      await state.bereit;
      expect(await state.verlaufLaden('7t'), isA<VerlaufDaten>());
    });

    test('mit Warteschlange: gekappte Verbindung zeigt den Stand', () async {
      state.dispose();
      state = mitWarteschlange();
      await state.verlaufLaden('6m');
      server.erreichbar = false;

      final VerlaufZustand z = await state.verlaufLaden('6m');

      expect((z as VerlaufDaten).stand, uhr.jetzt);
      expect(state.offline, isTrue);
    });
  });

  group('Verbindung testen', () {
    test('baut dafür die Schnittstelle ohne Warteschlange', () async {
      expect(await state.verbindungTesten(), isNull);
      expect(gebaut, <bool>[false]);
      expect(server.aufrufe, <String>['status']);
      expect(server.entsorgt, isTrue);
    });

    test('Fehlertext bei Misserfolg', () async {
      server.fehler = const SchlafFehler('Nicht angemeldet', 401);
      expect(await state.verbindungTesten(), 'Nicht angemeldet');
      expect(state.anmeldungNoetig, isFalse, reason: 'nur ein Test');
    });

    test('im lokalen Modus gibt es nichts zu testen', () async {
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      expect(await state.verbindungTesten(), isNull);
      expect(gebaut, isEmpty);
    });
  });

  group('lokaler Modus: Sicherung', () {
    late LokalService lokal;

    setUp(() async {
      state.dispose();
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      lokal = server.server;
      state = AppState(
        einstellungen,
        jetzt: uhr.call,
        wiederholung: null,
        dienstBauen: (AppSettings e, {required bool mitWarteschlange}) =>
            _Unentsorgbar(lokal),
      );
    });

    test('erstellen und wieder einlesen', () async {
      await nacht();
      await state.laden();
      expect(state.wartend, 0);
      expect(state.offline, isFalse);

      final String sicherung = await state.sicherungErstellen();
      expect(await state.loeschen(state.eintraege.single.id), isNull);
      expect(state.eintraege, isEmpty);

      expect(await state.sicherungEinlesen(sicherung), isNull);

      expect(state.eintraege.single.dauerMinuten, 635);
      expect(state.meldung, 'Sicherung eingelesen: 1 Eintrag.');
    });

    test('unbrauchbare Datei: Fehlertext, der Bestand bleibt', () async {
      await nacht();
      await state.laden();

      expect(
        await state.sicherungEinlesen('kein JSON'),
        'Die Datei ist keine Sicherung des Schläfchen-Trackers.',
      );
      expect(state.eintraege, hasLength(1));
    });
  });

  group('Sicherung gibt es nur lokal', () {
    test('im Server-Modus kommt ein Hinweis', () async {
      await expectLater(
        state.sicherungErstellen(),
        throwsA(isA<SchlafFehler>()),
      );
      expect(await state.sicherungEinlesen('{}'), isNotNull);
    });
  });

  group('dispose', () {
    test('gibt den Dienst frei und meldet danach nichts mehr', () async {
      final AppState eigener = direkt();
      await eigener.laden();
      int meldungen = 0;
      eigener.addListener(() => meldungen++);
      final Future<void> lauf = eigener.laden();
      final Future<String?> tipp = eigener.schlaeftJetzt();
      eigener.dispose();
      await lauf;
      await tipp;

      expect(server.entsorgt, isTrue);
      final int danach = meldungen;
      await einstellungen.setzeApiKey(Anmeldeart.apiKey, 'anders');
      expect(meldungen, danach);
      expect(gebaut, <bool>[true], reason: 'kein neuer Dienst nach dem Ende');
    });
  });
}

/// Reicht an einen [LokalService] durch, lässt ihn beim Entsorgen aber offen
/// (der Test schließt ihn selbst).
class _Unentsorgbar implements SchlafService, LokalSicherung {
  _Unentsorgbar(this.innen);

  final LokalService innen;

  @override
  Future<Status> status() => innen.status();

  @override
  Future<Liste> liste({int limit = 30, int? vor}) =>
      innen.liste(limit: limit, vor: vor);

  @override
  Future<Eintrag> start({DateTime? beginn}) => innen.start(beginn: beginn);

  @override
  Future<Eintrag> stop({DateTime? ende}) => innen.stop(ende: ende);

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) =>
      innen.unterbrechung(grund, schritt, id: id);

  @override
  Future<Eintrag> add(EintragEingabe eingabe) => innen.add(eingabe);

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) =>
      innen.update(id, aenderung);

  @override
  Future<void> delete(int id) => innen.delete(id);

  @override
  Future<String> verlauf(String zeitraum) => innen.verlauf(zeitraum);

  @override
  Future<String> sicherungExportieren() => innen.sicherungExportieren();

  @override
  Future<int> sicherungImportieren(String text) =>
      innen.sicherungImportieren(text);

  @override
  void dispose() {}
}
