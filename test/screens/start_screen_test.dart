import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/screens/bearbeiten_screen.dart';
import 'package:schlaf/screens/einstellungen_screen.dart';
import 'package:schlaf/screens/eintrag_zeile.dart';
import 'package:schlaf/screens/eintragen_ansicht.dart';
import 'package:schlaf/screens/verlauf_screen.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/state/app_state.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/app_hilfen.dart';
import '../hilfen/fake_dienst.dart';
import '../hilfen/widget_hilfen.dart';

void main() {
  setUpAll(schriftLaden);

  String zustand(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('zustand'))).data!;

  String? dauer(WidgetTester tester) {
    final Finder f = find.byKey(const Key('dauer'));
    return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
  }

  Finder heute(String text) => find.descendant(
    of: find.byKey(const Key('heute')),
    matching: find.text(text, findRichText: true),
  );

  group('Zustand unbekannt', () {
    testApp('vor dem Laden: Ladeanzeige, kein Knopf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await tester.pumpWidget(app.widget);

      expect(find.text('Schläfchen-Tracker'), findsOneWidget);
      expect(find.bySemanticsLabel('Wird geladen'), findsOneWidget);
      expect(find.byKey(const Key('hauptknopf')), findsNothing);
      expect(find.text('Letzte Einträge'.toUpperCase()), findsNothing);
      // Die Einstellungen sind trotzdem erreichbar.
      expect(find.byTooltip('Einstellungen'), findsOneWidget);
    });

    testApp('Laden scheitert: Fehlertext und „Erneut versuchen“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler('Interner Fehler', 500);
      await app.starten(tester);

      expect(app.state.zustand, Zustand.unbekannt);
      expect(find.text('Interner Fehler'), findsOneWidget);
      expect(find.text('Einstellungen öffnen'), findsNothing);
      expect(find.byKey(const Key('hauptknopf')), findsNothing);

      app.server.fehler = null;
      await app.tippe(tester, find.text('Erneut versuchen'));

      expect(app.state.zustand, Zustand.wach);
      expect(find.text('Interner Fehler'), findsNothing);
      expect(find.text('Schläft jetzt'), findsOneWidget);
    });

    testApp('401 führt in die Einstellungen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler('Zugriff verweigert', 401);
      await app.starten(tester);

      expect(find.text('Zugriff verweigert'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);

      await app.tippe(tester, find.text('Einstellungen öffnen'));
      await tester.pumpAndSettle();

      expect(find.byType(EinstellungenScreen), findsOneWidget);
    });

    testApp('fehlende Angaben führen in die Einstellungen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler.einstellung(
        'Die Adresse des Servers fehlt. Bitte in den Einstellungen eintragen.',
      );
      await app.starten(tester);

      expect(find.textContaining('Die Adresse des Servers fehlt'), findsOne);
      await app.tippe(tester, find.text('Einstellungen öffnen'));
      await tester.pumpAndSettle();

      expect(find.byType(EinstellungenScreen), findsOneWidget);
    });

    testApp('ohne Verbindung und ohne Stand: Fehler, kein Hinweis 401', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.erreichbar = false;
      await app.starten(tester);

      expect(find.text('Keine Verbindung zu test.invalid.'), findsOneWidget);
      expect(find.text('Einstellungen öffnen'), findsNothing);
      expect(find.text('Erneut versuchen'), findsOneWidget);
    });
  });

  group('wach', () {
    testApp('leerer Bestand: „Noch kein Eintrag“ und „Schläft jetzt“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      expect(zustand(tester), 'Noch kein Eintrag');
      expect(dauer(tester), isNull);
      expect(find.text('Schläft jetzt'), findsOneWidget);
      expect(find.text('Aufgewacht'), findsNothing);
      expect(heute('Heute noch kein Schlaf eingetragen'), findsOneWidget);
      expect(find.text('Noch kein Schlaf eingetragen.'), findsOneWidget);
      expect(find.text('UNTERBRECHUNGEN'), findsNothing);
      expect(find.text('Rückgängig'), findsNothing);
      expect(find.text('Ältere anzeigen'), findsNothing);
    });

    testApp('„Wach seit …“ mit Dauer und der Zeile „Heute“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 10), ende: dez(2, 11, 15)),
      );
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 13), ende: dez(2, 13, 50)),
      );
      await app.starten(tester);

      expect(zustand(tester), 'Wach seit 13:50');
      expect(dauer(tester), '1 Std 10 Min');
      expect(
        heute('Heute 8 Std 45 Min · davon am Tag 2 Std 5 Min (2 Schläfchen)'),
        findsOneWidget,
      );
    });

    testApp('an einem anderen Tag steht der Tag dabei', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      app.uhr.jetzt = dez(3, 9);
      await app.starten(tester);

      expect(zustand(tester), 'Wach seit Mi., 02.12., 06:40');
      expect(heute('Heute noch kein Schlaf eingetragen'), findsOneWidget);
    });

    testApp('die Dauer läuft im Minutentakt weiter', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await app.starten(tester);
      expect(dauer(tester), '8 Std 20 Min');

      app.uhr.jetzt = dez(2, 15, 7);
      await tester.pump(EintragenAnsicht.takt);

      expect(dauer(tester), '8 Std 27 Min');
    });
  });

  group('Schläft jetzt und Aufgewacht', () {
    testApp('Tipp auf „Schläft jetzt“ beginnt den Schlaf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      await app.tippe(tester, find.text('Schläft jetzt'));

      expect(app.server.geschrieben, <String>['start']);
      expect(zustand(tester), 'Schläft seit 15:00');
      expect(dauer(tester), '0 Min');
      expect(find.text('Aufgewacht'), findsOneWidget);
      expect(find.text('Schläft jetzt'), findsNothing);
      expect(find.text('UNTERBRECHUNGEN'), findsOneWidget);
      expect(find.byType(MhZaehler), findsNWidgets(3));
      expect(find.text('Schlaf begonnen'), findsOneWidget);
      expect(find.text('Rückgängig'), findsOneWidget);
      // In der Liste steht der laufende Schlaf.
      expect(find.text('Mi., 02.12. · 15:00–läuft'), findsOneWidget);
      expect(find.text('Tag · 0 Min bisher'), findsOneWidget);
    });

    testApp('die Dauer des Schlafs läuft weiter, auch in der Liste', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));

      app.uhr.jetzt = dez(2, 16, 5);
      await tester.pump(EintragenAnsicht.takt);

      expect(dauer(tester), '1 Std 5 Min');
      expect(find.text('Tag · 1 Std 5 Min bisher'), findsOneWidget);
    });

    testApp('Tipp auf „Aufgewacht“ beendet ihn und meldet die Dauer', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));
      app.uhr.jetzt = dez(2, 15, 45);

      await app.tippe(tester, find.text('Aufgewacht'));

      expect(app.server.geschrieben, <String>['start', 'stop']);
      expect(zustand(tester), 'Wach seit 15:45');
      expect(dauer(tester), '0 Min');
      expect(find.text('Schläft jetzt'), findsOneWidget);
      expect(find.text('UNTERBRECHUNGEN'), findsNothing);
      expect(find.text('Aufgewacht nach 45 Min'), findsOneWidget);
      expect(app.state.meldung, isNull, reason: 'als Meldung gezeigt');
      expect(find.text('Schlaf beendet'), findsOneWidget);
      expect(find.text('Mi., 02.12. · 15:00–15:45'), findsOneWidget);
      expect(
        heute('Heute 45 Min · davon am Tag 45 Min (1 Schläfchen)'),
        findsOne,
      );
    });

    testApp('409: Das andere Gerät hat schon getippt', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      // Das andere Elternteil tippt zuerst.
      await app.server.server.start(beginn: dez(2, 14, 50));

      await app.tippe(tester, find.text('Schläft jetzt'));

      expect(
        find.text('Es läuft bereits ein Schlaf. Der Stand wurde neu geladen.'),
        findsOneWidget,
      );
      expect(zustand(tester), 'Schläft seit 14:50');
      expect(find.byKey(const Key('fehler')), findsNothing);
      expect(find.text('Rückgängig'), findsNothing);
    });

    testApp('400 steht als Fehler auf der Seite und lässt sich schließen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));

      // Noch in derselben Minute: Der Server lehnt ab.
      await app.tippe(tester, find.text('Aufgewacht'));

      expect(
        find.descendant(
          of: find.byKey(const Key('fehler')),
          matching: find.text(
            'Der Schlaf hat gerade erst begonnen. Zum Verwerfen bitte den '
            'Eintrag löschen.',
          ),
        ),
        findsOneWidget,
      );
      expect(zustand(tester), 'Schläft seit 15:00');

      await app.tippe(tester, find.byTooltip('Meldung schließen'));
      expect(find.byKey(const Key('fehler')), findsNothing);
    });

    testApp('401 bei einem Tipp bietet die Einstellungen an', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      app.server.fehler = const SchlafFehler('Zugriff verweigert', 401);

      await app.tippe(tester, find.text('Schläft jetzt'));

      expect(find.text('Zugriff verweigert'), findsOneWidget);
      expect(zustand(tester), 'Noch kein Eintrag', reason: 'Stand bleibt');

      await app.tippe(tester, find.text('Einstellungen öffnen'));
      await tester.pumpAndSettle();
      expect(find.byType(EinstellungenScreen), findsOneWidget);
    });
  });

  group('Symbol des Zustands', () {
    String symbol(WidgetTester tester) => tester
        .widget<MhSymbol>(
          find.descendant(
            of: find.byKey(const Key('zustandssymbol')),
            matching: find.byType(MhSymbol),
          ),
        )
        .name;

    testApp('wach zeigt die Sonne, schlafend das Schlaf-Symbol', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      expect(symbol(tester), MhSymbole.sun);

      await app.tippe(tester, find.text('Schläft jetzt'));
      expect(symbol(tester), MhSymbole.sleep);
      // Schmuck: Vorgelesen werden nur Zustand und Dauer.
      expect(
        tester.getSemantics(find.byKey(const Key('zustand'))).label,
        'Schläft seit 15:00\n0 Min',
      );
    });
  });

  group('Zähler', () {
    testApp('Plus und Minus speichern sofort', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));

      await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
      await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
      await app.tippe(tester, find.byTooltip('Windel: eine mehr'));
      await app.tippe(tester, find.byTooltip('Stillen: eine weniger'));

      expect(app.server.geschrieben.skip(1), <String>[
        'unterbrechung stillen 1',
        'unterbrechung stillen 1',
        'unterbrechung windel 1',
        'unterbrechung stillen -1',
      ]);
      int wert(String name) => tester
          .widget<MhZaehler>(
            find.byWidgetPredicate(
              (Widget w) => w is MhZaehler && w.name == name,
            ),
          )
          .wert;
      expect(wert('Stillen'), 1);
      expect(wert('Windel'), 1);
      expect(wert('Sonstiges'), 0);
      // Auch in der Liste stehen die Zähler als Marken.
      expect(find.text('1× Stillen'), findsOneWidget);
      expect(find.text('1× Windel'), findsOneWidget);
      expect(find.text('0× Sonstiges'), findsNothing);
    });

    testApp('bei 0 ist Minus gesperrt', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));

      await app.tippe(tester, find.byTooltip('Sonstiges: eine weniger'));

      expect(app.server.geschrieben, <String>['start']);
    });
  });

  group('Rückgängig', () {
    testApp('nach „Schläft jetzt“: löscht den eben begonnenen Eintrag', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));
      final int id = app.state.laufender!.id;

      await app.tippe(tester, find.text('Rückgängig'));

      expect(app.server.geschrieben, <String>['start', 'delete $id']);
      expect(zustand(tester), 'Noch kein Eintrag');
      expect(find.text('Zurückgenommen'), findsOneWidget);
      expect(find.text('Rückgängig'), findsNothing);
      expect(find.text('Noch kein Schlaf eingetragen.'), findsOneWidget);
    });

    testApp('nach „Aufgewacht“: öffnet den Schlaf wieder', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Schläft jetzt'));
      final int id = app.state.laufender!.id;
      app.uhr.jetzt = dez(2, 15, 30);
      await app.tippe(tester, find.text('Aufgewacht'));

      await app.tippe(tester, find.text('Rückgängig'));

      expect(app.server.geschrieben.last, 'update {id: $id, ende: null}');
      expect(zustand(tester), 'Schläft seit 15:00');
      expect(dauer(tester), '30 Min');
      expect(find.text('Schläft weiter'), findsOneWidget, reason: 'Meldung');
      expect(find.text('Rückgängig'), findsNothing);
    });
  });

  group('Liste', () {
    testApp('Tag, Zeitspanne, Nacht oder Tag, Dauer, Marken, Notiz', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester, const Size(400, 1600));
      await app.nacht();
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 10), ende: dez(2, 11, 15)),
      );
      await app.starten(tester);

      expect(find.byType(EintragZeile), findsNWidgets(2));
      // Neueste zuerst.
      expect(
        tester.getTopLeft(find.text('Mi., 02.12. · 10:00–11:15')).dy,
        lessThan(tester.getTopLeft(find.text('Di., 01.12. · 20:05–06:40')).dy),
      );
      expect(find.text('Tag · 1 Std 15 Min'), findsOneWidget);
      expect(find.text('Nacht · 10 Std 35 Min'), findsOneWidget);
      expect(find.text('3× Stillen'), findsOneWidget);
      expect(find.text('1× Windel'), findsOneWidget);
      expect(find.textContaining('Sonstiges'), findsNothing);
      expect(find.text('Zähne'), findsOneWidget);
      expect(find.byTooltip('Bearbeiten'), findsNWidgets(2));
    });

    testApp('„Schläft weiter“ steht nur am neuesten beendeten Eintrag', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester, const Size(400, 1600));
      await app.nacht();
      final Eintrag mittag = await app.server.server.add(
        EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14)),
      );
      await app.starten(tester);

      expect(find.text('Schläft weiter'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ValueKey<int>(mittag.id)),
          matching: find.text('Schläft weiter'),
        ),
        findsOneWidget,
      );

      await app.tippe(tester, find.text('Schläft weiter'));

      expect(app.server.geschrieben, <String>[
        'update {id: ${mittag.id}, ende: null}',
      ]);
      expect(zustand(tester), 'Schläft seit 13:00');
      expect(dauer(tester), '2 Std');
      expect(find.text('Aufgewacht'), findsOneWidget);
      // Solange einer läuft, gibt es den Knopf nicht; die Meldung heißt so.
      expect(
        find.widgetWithText(OutlinedButton, 'Schläft weiter'),
        findsNothing,
      );
      expect(find.text('Rückgängig'), findsNothing);
    });

    testApp('„Ältere anzeigen“ hängt die nächste Seite an', (
      WidgetTester tester,
      TestApp app,
    ) async {
      for (int i = 0; i < 35; i++) {
        await app.server.server.add(
          EintragEingabe(
            beginn: dez(1, 0, 10).add(Duration(hours: i)),
            ende: dez(1, 0, 40).add(Duration(hours: i)),
          ),
        );
      }
      await app.starten(tester);
      expect(app.state.eintraege, hasLength(30));

      final Finder aeltere = find.text('Ältere anzeigen');
      await tester.scrollUntilVisible(
        aeltere,
        600,
        scrollable: find.byType(Scrollable).first,
      );
      await app.tippe(tester, aeltere);

      expect(app.state.eintraege, hasLength(35));
      expect(app.server.aufrufe.last, startsWith('liste limit=30 vor='));
      await tester.drag(find.byType(ListView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(find.text('Di., 01.12. · 00:10–00:40'), findsOneWidget);
      expect(aeltere, findsNothing);
    });
  });

  group('Fehler weiter unten', () {
    testApp('die Meldung kommt in den Blick, auch wenn gescrollt ist', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester);
      for (int i = 0; i < 35; i++) {
        await app.server.server.add(
          EintragEingabe(
            beginn: dez(1, 0, 10).add(Duration(hours: i)),
            ende: dez(1, 0, 40).add(Duration(hours: i)),
          ),
        );
      }
      await app.starten(tester);
      final Finder aeltere = find.text('Ältere anzeigen');
      await tester.scrollUntilVisible(
        aeltere,
        600,
        scrollable: find.byType(Scrollable).first,
      );
      app.server.fehler = const SchlafFehler('Interner Fehler', 500);

      await app.tippe(tester, aeltere);
      await tester.pumpAndSettle();

      expect(find.text('Interner Fehler').hitTestable(), findsOneWidget);
      expect(find.byKey(const Key('zustand')).hitTestable(), findsOneWidget);
    });
  });

  group('überfällig', () {
    testApp('Hinweis mit „Ende eintragen“ und „Eintrag löschen“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.ueberfaelliger();
      await app.starten(tester);

      expect(app.state.zustand, Zustand.ueberfaellig);
      expect(zustand(tester), 'Schläft seit Di., 01.12., 10:00');
      expect(dauer(tester), isNull);
      expect(find.byKey(const Key('hauptknopf')), findsNothing);
      expect(
        find.text(
          'Der Schlaf läuft seit über 24 Stunden. Vermutlich fehlt das Ende.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ende eintragen'), findsOneWidget);
      expect(find.text('Eintrag löschen'), findsOneWidget);
      expect(find.text('UNTERBRECHUNGEN'), findsNothing);
    });

    testApp('ein Schlaf wird überfällig, während die App offen ist', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.uhr.jetzt = dez(2, 9, 59);
      await app.server.server.start(beginn: dez(1, 10));
      await app.starten(tester);
      expect(find.text('Aufgewacht'), findsOneWidget);

      app.uhr.jetzt = dez(2, 10, 1);
      await tester.pump(EintragenAnsicht.takt);

      expect(find.text('Aufgewacht'), findsNothing);
      expect(find.byKey(const Key('ueberfaellig')), findsOneWidget);
    });

    testApp('„Eintrag löschen“ fragt nach und löscht', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.ueberfaelliger();
      await app.starten(tester);
      final int id = app.state.laufender!.id;

      await app.tippe(tester, find.text('Eintrag löschen'));
      expect(find.text('Den laufenden Eintrag wirklich löschen?'), findsOne);
      await app.tippe(tester, find.text('Abbrechen'));
      expect(app.server.geschrieben, isEmpty);

      await app.tippe(tester, find.text('Eintrag löschen'));
      await app.tippe(tester, find.text('Löschen'));

      expect(app.server.geschrieben, <String>['delete $id']);
      expect(zustand(tester), 'Noch kein Eintrag');
      expect(find.text('Gelöscht'), findsOneWidget);
    });

    testApp('„Ende eintragen“ öffnet den Dialog zum laufenden Schlaf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.ueberfaelliger();
      await app.starten(tester);

      await app.tippe(tester, find.text('Ende eintragen'));
      await tester.pumpAndSettle();

      expect(find.byType(BearbeitenScreen), findsOneWidget);
      expect(find.text('Schlaf bearbeiten'), findsOneWidget);
      expect(
        find.text('Leer lassen, solange der Schlaf noch läuft.'),
        findsOneWidget,
      );
    });
  });

  group('ohne Verbindung', () {
    testApp('Tipps warten auf Verbindung und werden nachgereicht', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      expect(find.byKey(const Key('wartend')), findsNothing);
      app.server.erreichbar = false;

      await app.tippe(tester, find.text('Schläft jetzt'));

      expect(zustand(tester), 'Schläft seit 15:00', reason: 'erwarteter Stand');
      expect(find.text('1 Tipp wartet auf Verbindung'), findsOneWidget);
      expect(app.server.geschrieben, isEmpty);

      await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
      expect(find.text('2 Tipps warten auf Verbindung'), findsOneWidget);

      app.server.erreichbar = true;
      await app.tippe(tester, find.byTooltip('Aktualisieren'));

      expect(app.server.geschrieben, <String>[
        'start 2026-12-02T14:00:00Z',
        'unterbrechung stillen 1',
      ]);
      expect(find.byKey(const Key('wartend')), findsNothing);
      expect(zustand(tester), 'Schläft seit 15:00');
    }, warteschlange: true);

    testApp('offline mit geladenem Stand: Hinweis „Keine Verbindung“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await app.starten(tester);
      app.server.erreichbar = false;

      await app.tippe(tester, find.byTooltip('Aktualisieren'));

      expect(find.text('Keine Verbindung zum Server'), findsOneWidget);
      expect(zustand(tester), 'Wach seit 06:40', reason: 'letzter Stand');
    }, warteschlange: true);

    testApp('abgelehnter Tipp: Meldung, danach gilt der Stand des Servers', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      app.server.erreichbar = false;
      await app.tippe(tester, find.text('Schläft jetzt'));
      // Inzwischen hat das andere Gerät einen Schlaf begonnen.
      await app.server.server.start(beginn: dez(2, 14, 30));
      app.server.erreichbar = true;

      await app.tippe(tester, find.byTooltip('Aktualisieren'));

      expect(zustand(tester), 'Schläft seit 14:30');
      expect(find.byKey(const Key('wartend')), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('Schläft jetzt'),
        ),
        findsOneWidget,
        reason: 'die Meldung nennt den verworfenen Tipp',
      );
    }, warteschlange: true);
  });

  group('zwei Geräte', () {
    testApp('beim Zurückkehren in die App wird neu geladen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      expect(zustand(tester), 'Noch kein Eintrag');

      await app.server.server.start(beginn: dez(2, 14, 40));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.ruhe(tester);

      expect(zustand(tester), 'Schläft seit 14:40');
      expect(dauer(tester), '20 Min');
    });

    testApp('„Aktualisieren“ im Kopf lädt neu', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.server.server.start(beginn: dez(2, 14, 40));

      await app.tippe(tester, find.byTooltip('Aktualisieren'));

      expect(zustand(tester), 'Schläft seit 14:40');
    });
  });

  group('Umschalter', () {
    testApp('„Verlauf“ zeigt den Verlauf, „Eintragen“ wieder die Eingabe', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      expect(find.byType(EintragenAnsicht), findsOneWidget);
      expect(find.byType(VerlaufScreen), findsNothing);

      await app.tippe(tester, find.text('Verlauf'));

      expect(find.byType(VerlaufScreen), findsOneWidget);
      expect(find.byType(EintragenAnsicht), findsNothing);
      expect(find.text('Schläft jetzt'), findsNothing);
      // Kopf und Umschalter bleiben stehen.
      expect(find.text('Schläfchen-Tracker'), findsOneWidget);

      await app.tippe(tester, find.text('Eintragen'));
      expect(find.text('Schläft jetzt'), findsOneWidget);
    });

    testApp('Betriebsart „Server“: kein Hinweis auf Beispieldaten', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      await app.tippe(tester, find.text('Verlauf'));

      expect(find.textContaining('Beispieldaten'), findsNothing);
    });

    testApp('Betriebsart „Lokal“: Der Verlauf nennt die Beispieldaten', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      await app.tippe(tester, find.text('Verlauf'));
      // Die Beispieldatei wird wirklich von der Platte gelesen.
      await app.warteAuf(
        tester,
        () => find.textContaining('Beispieldaten').evaluate().isNotEmpty,
      );

      expect(find.textContaining('Beispieldaten'), findsOneWidget);
    }, lokal: true);

    testApp('im Verlauf zählt „Aktualisieren“ für den Verlauf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = (String zeitraum) async =>
          '{"version": 1, "zeitraum": "$zeitraum", "diagramme": []}';
      await app.starten(tester);
      await app.tippe(tester, find.text('Verlauf'));
      final List<String> vorher = List<String>.of(app.server.aufrufe);
      expect(vorher.last, 'verlauf 30t');
      expect(
        tester.widget<VerlaufScreen>(find.byType(VerlaufScreen)).neuLaden,
        0,
      );

      await app.tippe(tester, find.byTooltip('Aktualisieren'));

      expect(
        tester.widget<VerlaufScreen>(find.byType(VerlaufScreen)).neuLaden,
        1,
      );
      // Nur der Verlauf wird neu geholt, nicht Stand und Liste.
      expect(app.server.aufrufe, <String>[...vorher, 'verlauf 30t']);
    });
  });

  group('Einstellungen', () {
    testApp('der Knopf im Kopf öffnet sie, „Zurück“ schließt sie', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      await app.tippe(tester, find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();
      expect(find.byType(EinstellungenScreen), findsOneWidget);

      await app.tippe(tester, find.text('Zurück'));
      await tester.pumpAndSettle();
      expect(find.byType(EinstellungenScreen), findsNothing);
      expect(find.text('Schläft jetzt'), findsOneWidget);
    });
  });

  group('Darstellung', () {
    /// Bringt die Startseite in einen Zustand und liefert seinen Namen.
    final Map<String, Future<void> Function(TestApp app)> zustaende =
        <String, Future<void> Function(TestApp app)>{
          'unbekannt': (TestApp app) async {
            app.server.fehler = const SchlafFehler(
              'Die Anmeldung wurde abgelehnt (401). Bitte Schlüssel oder '
              'Zertifikat in den Einstellungen prüfen.',
              401,
            );
          },
          'wach': (TestApp app) async {
            await app.nacht();
            await app.server.server.add(
              EintragEingabe(
                beginn: dez(2, 10),
                ende: dez(2, 11, 15),
                unterbrSonstiges: 20,
                notiz:
                    'Eine lange Notiz, die über mehrere Zeilen geht und '
                    'nirgends abgeschnitten werden darf.',
              ),
            );
          },
          'schläft': (TestApp app) async {
            await app.nacht();
            final Eintrag e = await app.server.server.start(
              beginn: dez(2, 12, 20),
            );
            for (final Grund g in Grund.values) {
              for (int i = 0; i < 12; i++) {
                await app.server.server.unterbrechung(g, 1, id: e.id);
              }
            }
          },
          'überfällig': (TestApp app) => app.ueberfaelliger(),
        };

    for (final Brightness modus in Brightness.values) {
      for (final double schrift in <double>[1, 2]) {
        for (final String name in zustaende.keys) {
          testApp('$name, ${modus.name}, Schrift $schrift: kein Überlauf', (
            WidgetTester tester,
            TestApp app,
          ) async {
            handy(tester);
            tester.platformDispatcher.platformBrightnessTestValue = modus;
            tester.platformDispatcher.textScaleFactorTestValue = schrift;
            addTearDown(tester.platformDispatcher.clearAllTestValues);
            await zustaende[name]!(app);

            await app.starten(tester);
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(
              Theme.of(tester.element(find.byType(EintragenAnsicht)))
                  .brightness,
              modus,
            );
            expect(
              MediaQuery.textScalerOf(
                tester.element(find.byType(EintragenAnsicht)),
              ).scale(10),
              10 * schrift,
            );

            // Die ganze Seite einmal durchscrollen.
            for (int i = 0; i < 12; i++) {
              await tester.drag(find.byType(ListView), const Offset(0, -500));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Schritt $i');
            }
          });
        }
      }
    }

    testApp('große Schrift: die Tippflächen bleiben mindestens 48 hoch', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester, const Size(360, 3000));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await app.nacht();
      await app.server.server.start(beginn: dez(2, 12, 20));
      await app.starten(tester);

      for (final Finder knopf in <Finder>[
        find.byKey(const Key('hauptknopf')),
        find.byTooltip('Stillen: eine mehr'),
        find.byTooltip('Stillen: eine weniger'),
        find.byTooltip('Aktualisieren'),
        find.byTooltip('Einstellungen'),
        find.byTooltip('Bearbeiten').first,
        find.widgetWithText(OutlinedButton, 'Nachtragen'),
      ]) {
        final Size groesse = tester.getSize(knopf);
        expect(groesse.height, greaterThanOrEqualTo(48), reason: '$knopf');
        expect(groesse.width, greaterThanOrEqualTo(48), reason: '$knopf');
      }
      expect(tester.takeException(), isNull);
    });
  });
}
