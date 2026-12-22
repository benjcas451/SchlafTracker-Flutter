import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/screens/bearbeiten_screen.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/app_hilfen.dart';
import '../hilfen/fake_dienst.dart';
import '../hilfen/widget_hilfen.dart';

/// Öffnet den Dialog über einen Knopf und merkt sich, womit er schließt.
class _Wirt extends StatefulWidget {
  const _Wirt({this.eintrag, this.datum, this.zeit});

  final Eintrag? eintrag;
  final DateTime? datum;
  final TimeOfDay? zeit;

  @override
  State<_Wirt> createState() => _WirtState();
}

class _WirtState extends State<_Wirt> {
  String ergebnis = 'offen';

  /// Was die nachgestellte Auswahl als Vorgabe bekam.
  final List<String> gefragt = <String>[];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: MhNebenKnopf(
        'öffnen',
        onPressed: () async {
          final String? meldung = await Navigator.of(context).push<String>(
            MaterialPageRoute<String>(
              builder: (BuildContext _) => BearbeitenScreen(
                eintrag: widget.eintrag,
                datumWaehlen:
                    (BuildContext _, DateTime start, DateTime letzter) async {
                      gefragt.add(
                        'datum ${datumText(start)} bis ${datumText(letzter)}',
                      );
                      return widget.datum;
                    },
                zeitWaehlen: (BuildContext _, TimeOfDay start) async {
                  gefragt.add('zeit ${start.hour}:${start.minute}');
                  return widget.zeit;
                },
              ),
            ),
          );
          setState(() => ergebnis = meldung ?? 'abgebrochen');
        },
      ),
    ),
  );
}

void main() {
  setUpAll(schriftLaden);

  String knopf(WidgetTester tester, String schluessel) =>
      tester.widget<MhNebenKnopf>(find.byKey(Key(schluessel))).text;

  int zaehler(WidgetTester tester, String name) => tester
      .widget<MhZaehler>(
        find.byWidgetPredicate((Widget w) => w is MhZaehler && w.name == name),
      )
      .wert;

  Finder fehler() => find.byKey(const Key('dialogfehler'));

  Future<void> oeffnen(WidgetTester tester, TestApp app, _Wirt wirt) async {
    await tester.pumpWidget(app.seite(wirt));
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();
  }

  String ergebnis(WidgetTester tester) => tester
      .state<_WirtState>(find.byType(_Wirt, skipOffstage: false))
      .ergebnis;

  group('Nachtragen von der Startseite', () {
    testApp('Vorschlag ist die letzte Stunde; Speichern trägt ein', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);

      await app.tippe(tester, find.text('Nachtragen'));
      await tester.pumpAndSettle();

      expect(find.text('Schlaf nachtragen'), findsOneWidget);
      expect(knopf(tester, 'Beginn-datum'), 'Mi., 02.12.2026');
      expect(knopf(tester, 'Beginn-uhrzeit'), '14:00');
      expect(knopf(tester, 'Ende-datum'), 'Mi., 02.12.2026');
      expect(knopf(tester, 'Ende-uhrzeit'), '15:00');
      expect(zaehler(tester, 'Stillen'), 0);
      expect(find.text('Löschen'), findsNothing, reason: 'nur beim Bearbeiten');
      expect(
        find.text('Leer lassen, solange der Schlaf noch läuft.'),
        findsNothing,
      );

      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>[
        'add 2026-12-02T13:00:00Z 2026-12-02T14:00:00Z',
      ]);
      expect(find.byType(BearbeitenScreen), findsNothing);
      expect(find.text('Gespeichert'), findsOneWidget);
      expect(find.text('Mi., 02.12. · 14:00–15:00'), findsOneWidget);
      expect(find.text('Wach seit 15:00'), findsOneWidget);
    });

    testApp('Überschneidung: Der Text des Servers steht im Dialog', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 14, 30), ende: dez(2, 14, 50)),
      );
      await app.starten(tester);
      await app.tippe(tester, find.text('Nachtragen'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.byType(BearbeitenScreen), findsOneWidget, reason: 'bleibt');
      expect(
        find.descendant(
          of: fehler(),
          matching: find.textContaining(
            'Der Zeitraum überschneidet sich mit einem anderen Eintrag',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Gespeichert'), findsNothing);
      expect(app.state.fehler, isNull, reason: 'nur im Dialog gezeigt');
      expect(app.state.eintraege, hasLength(1));

      // Abbrechen schließt ohne weiteren Aufruf.
      final int aufrufe = app.server.aufrufe.length;
      await app.tippe(
        tester,
        find.widgetWithText(TextButton, 'Abbrechen').last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BearbeitenScreen), findsNothing);
      expect(app.server.aufrufe, hasLength(aufrufe));
    });

    testApp('Zähler und Notiz gehen mit', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.text('Nachtragen'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.byTooltip('Windel: eine mehr'));
      await app.tippe(tester, find.byTooltip('Windel: eine mehr'));
      await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
      await app.tippe(tester, find.byTooltip('Stillen: eine weniger'));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('notiz')),
          matching: find.byType(TextField),
        ),
        '  im Kinderwagen  ',
      );
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      final Eintrag e = app.state.eintraege.single;
      expect(e.unterbrWindel, 2);
      expect(e.unterbrStillen, 0);
      expect(e.unterbrSonstiges, 0);
      expect(e.notiz, 'im Kinderwagen');
      expect(find.text('2× Windel'), findsOneWidget);
    });

    testApp('ohne Verbindung geht Nachtragen nicht; der Dialog sagt es', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      app.server.erreichbar = false;
      await app.tippe(tester, find.text('Nachtragen'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: fehler(),
          matching: find.text(OfflineService.nurMitVerbindung),
        ),
        findsOneWidget,
      );
      expect(app.server.geschrieben, isEmpty);
    }, warteschlange: true);
  });

  group('Bearbeiten von der Startseite', () {
    testApp('zeigt den Eintrag; nur Geändertes geht an den Server', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Eintrag nacht = await app.nacht();
      await app.starten(tester);

      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      expect(find.text('Schlaf bearbeiten'), findsOneWidget);
      expect(knopf(tester, 'Beginn-datum'), 'Di., 01.12.2026');
      expect(knopf(tester, 'Beginn-uhrzeit'), '20:05');
      expect(knopf(tester, 'Ende-datum'), 'Mi., 02.12.2026');
      expect(knopf(tester, 'Ende-uhrzeit'), '06:40');
      expect(zaehler(tester, 'Stillen'), 3);
      expect(zaehler(tester, 'Windel'), 1);
      expect(zaehler(tester, 'Sonstiges'), 0);
      expect(find.widgetWithText(TextField, 'Zähne'), findsOneWidget);
      expect(find.byTooltip('Ende leeren'), findsNothing);

      await app.tippe(tester, find.byTooltip('Sonstiges: eine mehr'));
      await tester.enterText(find.widgetWithText(TextField, 'Zähne'), '');
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>[
        'update {id: ${nacht.id}, unterbr_sonstiges: 1, notiz: null}',
      ]);
      expect(find.text('Gespeichert'), findsOneWidget);
      expect(find.text('1× Sonstiges'), findsOneWidget);
      expect(find.text('Zähne'), findsNothing);
    });

    testApp('ohne Änderung schließt „Speichern“ ohne Aufruf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.byType(BearbeitenScreen), findsNothing);
      expect(app.server.geschrieben, isEmpty);
      expect(find.text('Gespeichert'), findsNothing);
    });

    testApp('Löschen fragt nach', (WidgetTester tester, TestApp app) async {
      final Eintrag nacht = await app.nacht();
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Diesen Eintrag wirklich löschen?'), findsOneWidget);
      await app.tippe(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Abbrechen'),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.server.geschrieben, isEmpty);
      expect(find.byType(BearbeitenScreen), findsOneWidget);

      await app.tippe(tester, find.text('Löschen'));
      await tester.pumpAndSettle();
      await app.tippe(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Löschen'),
        ),
      );
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>['delete ${nacht.id}']);
      expect(find.byType(BearbeitenScreen), findsNothing);
      expect(find.text('Gelöscht'), findsOneWidget);
      expect(find.text('Noch kein Schlaf eingetragen.'), findsOneWidget);
    });

    testApp('Löschen scheitert: Der Text des Servers steht im Dialog', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Eintrag nacht = await app.nacht();
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();
      // Das andere Gerät hat den Eintrag schon gelöscht.
      await app.server.server.delete(nacht.id);

      await app.tippe(tester, find.text('Löschen'));
      await tester.pumpAndSettle();
      await app.tippe(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Löschen'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: fehler(),
          matching: find.text('Diesen Eintrag gibt es nicht (mehr).'),
        ),
        findsOneWidget,
      );
      expect(find.byType(BearbeitenScreen), findsOneWidget);
    });
  });

  group('laufender Schlaf', () {
    testApp('das Ende bleibt leer; Zähler lassen sich trotzdem ändern', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Eintrag laufend = await app.server.server.start(
        beginn: dez(2, 13, 10),
      );
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      expect(knopf(tester, 'Beginn-uhrzeit'), '13:10');
      expect(find.byKey(const Key('Ende-datum')), findsNothing);
      expect(find.byKey(const Key('Ende-uhrzeit')), findsNothing);
      expect(find.text('Ende eintragen'), findsOneWidget);
      expect(
        find.text('Leer lassen, solange der Schlaf noch läuft.'),
        findsOneWidget,
      );

      await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>[
        'update {id: ${laufend.id}, unterbr_stillen: 1}',
      ]);
      expect(app.state.laufender, isNotNull, reason: 'läuft weiter');
      expect(find.text('Schläft seit 13:10'), findsOneWidget);
    });

    testApp('„Ende eintragen“ schlägt jetzt vor und lässt sich leeren', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.server.server.start(beginn: dez(2, 13, 10));
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Ende eintragen'));
      expect(knopf(tester, 'Ende-datum'), 'Mi., 02.12.2026');
      expect(knopf(tester, 'Ende-uhrzeit'), '15:00');

      await app.tippe(tester, find.byTooltip('Ende leeren'));
      expect(find.byKey(const Key('Ende-uhrzeit')), findsNothing);
      expect(find.text('Ende eintragen'), findsOneWidget);

      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(app.server.geschrieben, isEmpty);
    });

    testApp('nur das Ende gesetzt: Das ist „Aufgewacht“ mit Uhrzeit', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.server.server.start(beginn: dez(2, 13, 10));
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Ende eintragen'));
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>['stop 2026-12-02T14:00:00Z']);
      expect(find.text('Gespeichert'), findsOneWidget);
      expect(find.text('Wach seit 15:00'), findsOneWidget);
    });

    testApp('Ende und Zähler zusammen gehen als eine Änderung', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Eintrag laufend = await app.server.server.start(
        beginn: dez(2, 13, 10),
      );
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Bearbeiten'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Ende eintragen'));
      await app.tippe(tester, find.byTooltip('Windel: eine mehr'));
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>[
        'update {id: ${laufend.id}, ende: 2026-12-02T14:00:00Z, '
            'unterbr_windel: 1}',
      ]);
    });

    testApp('überfällig: „Ende eintragen“ der Startseite trägt das Ende nach', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.ueberfaelliger();
      await app.starten(tester);
      await app.tippe(tester, find.text('Ende eintragen'));
      await tester.pumpAndSettle();
      expect(find.byType(BearbeitenScreen), findsOneWidget);

      // Im Dialog: Ende auf jetzt gesetzt wäre über 24 Stunden.
      await app.tippe(tester, find.text('Ende eintragen'));
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: fehler(),
          matching: find.text('Ein Schlaf kann höchstens 24 Stunden dauern.'),
        ),
        findsOneWidget,
      );
      expect(find.byType(BearbeitenScreen), findsOneWidget);
    });
  });

  group('Datum und Uhrzeit', () {
    testApp('die Auswahl bekommt den bisherigen Wert und setzt den neuen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(
        tester,
        app,
        _Wirt(
          datum: DateTime(2026, 11, 30),
          zeit: const TimeOfDay(hour: 21, minute: 15),
        ),
      );
      final _WirtState wirt = tester.state<_WirtState>(
        find.byType(_Wirt, skipOffstage: false),
      );

      await app.tippe(tester, find.byKey(const Key('Beginn-datum')));
      expect(knopf(tester, 'Beginn-datum'), 'Mo., 30.11.2026');
      expect(knopf(tester, 'Beginn-uhrzeit'), '14:00', reason: 'bleibt');
      await app.tippe(tester, find.byKey(const Key('Beginn-uhrzeit')));
      expect(knopf(tester, 'Beginn-uhrzeit'), '21:15');
      expect(wirt.gefragt, <String>[
        'datum Mi., 02.12.2026 bis Mi., 02.12.2026',
        'zeit 14:0',
      ]);

      await app.tippe(tester, find.byKey(const Key('Ende-datum')));
      await app.tippe(tester, find.byKey(const Key('Ende-uhrzeit')));
      expect(knopf(tester, 'Ende-datum'), 'Mo., 30.11.2026');
      expect(knopf(tester, 'Ende-uhrzeit'), '21:15');

      // Ende gleich Beginn: Der Server lehnt ab, der Dialog zeigt es.
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: fehler(),
          matching: find.text('Das Ende muss nach dem Beginn liegen.'),
        ),
        findsOneWidget,
      );
      expect(ergebnis(tester), 'offen');
    });

    testApp('Berliner Zeit geht als UTC an den Server', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(
        tester,
        app,
        _Wirt(
          datum: DateTime(2026, 12, 1),
          zeit: const TimeOfDay(hour: 12, minute: 30),
        ),
      );

      // Beginn 01.12., 12:30; Ende bleibt beim Vorschlag am 02.12. …
      await app.tippe(tester, find.byKey(const Key('Beginn-datum')));
      await app.tippe(tester, find.byKey(const Key('Beginn-uhrzeit')));
      // … und rückt auf den 01.12., 15:00.
      await app.tippe(tester, find.byKey(const Key('Ende-datum')));
      await app.tippe(tester, find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(app.server.geschrieben, <String>[
        'add 2026-12-01T11:30:00Z 2026-12-01T14:00:00Z',
      ]);
      expect(ergebnis(tester), 'Gespeichert');
    });

    testApp('abgebrochene Auswahl ändert nichts', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app, const _Wirt());

      await app.tippe(tester, find.byKey(const Key('Beginn-datum')));
      await app.tippe(tester, find.byKey(const Key('Ende-uhrzeit')));

      expect(knopf(tester, 'Beginn-datum'), 'Mi., 02.12.2026');
      expect(knopf(tester, 'Ende-uhrzeit'), '15:00');
    });

    testApp('„Abbrechen“ im Kopf schließt ohne Aufruf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app, const _Wirt());

      await app.tippe(
        tester,
        find.widgetWithText(TextButton, 'Abbrechen').first,
      );
      await tester.pumpAndSettle();

      expect(ergebnis(tester), 'abgebrochen');
      expect(app.server.geschrieben, isEmpty);
    });

    testApp('die Auswahl der Plattform öffnet sich auf Deutsch', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await tester.pumpWidget(app.seite(const BearbeitenScreen()));

      await tester.tap(find.byKey(const Key('Beginn-datum')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(find.text('Dezember 2026'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);

      await tester.tap(find.byKey(const Key('Beginn-uhrzeit')));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      expect(find.text('Uhrzeit auswählen'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsNothing);
    });
  });

  group('Zeitumstellung', () {
    testApp(
      '25.10.2026, 02:30 gibt es doppelt: verständliche Meldung, kein Aufruf',
      (WidgetTester tester, TestApp app) async {
        await oeffnen(
          tester,
          app,
          _Wirt(
            datum: DateTime(2026, 10, 25),
            zeit: const TimeOfDay(hour: 2, minute: 30),
          ),
        );

        await app.tippe(tester, find.byKey(const Key('Beginn-datum')));
        await app.tippe(tester, find.byKey(const Key('Beginn-uhrzeit')));
        await app.tippe(tester, find.text('Speichern'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: fehler(),
            matching: find.text(
              'Beginn: Diese Uhrzeit gibt es wegen der Zeitumstellung nicht '
              'eindeutig. Bitte eine andere Uhrzeit wählen.',
            ),
          ),
          findsOneWidget,
        );
        expect(app.server.geschrieben, isEmpty);
        expect(ergebnis(tester), 'offen');
      },
      // 25.10.2026, 12:00 Berliner Zeit (schon Winterzeit).
      jetzt: DateTime.utc(2026, 10, 25, 11),
    );

    testApp(
      '28.03.2027, 02:30 gibt es nicht: Meldung am Ende',
      (WidgetTester tester, TestApp app) async {
        await oeffnen(
          tester,
          app,
          _Wirt(
            datum: DateTime(2027, 3, 28),
            zeit: const TimeOfDay(hour: 2, minute: 30),
          ),
        );

        await app.tippe(tester, find.byKey(const Key('Ende-uhrzeit')));
        await app.tippe(tester, find.text('Speichern'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: fehler(),
            matching: find.textContaining('Ende: Diese Uhrzeit gibt es wegen'),
          ),
          findsOneWidget,
        );
        expect(app.server.geschrieben, isEmpty);
      },
      // 28.03.2027, 12:00 Berliner Zeit (schon Sommerzeit).
      jetzt: DateTime.utc(2027, 3, 28, 10),
    );

    testApp(
      'ein Eintrag in der doppelten Stunde bleibt beim Bearbeiten, wie er ist',
      (WidgetTester tester, TestApp app) async {
        // 02:30 zum zweiten Mal (Winterzeit) bis 03:30.
        final Eintrag e = await app.server.server.add(
          EintragEingabe(
            beginn: DateTime.utc(2026, 10, 25, 1, 30),
            ende: DateTime.utc(2026, 10, 25, 2, 30),
          ),
        );
        await app.state.laden();
        await oeffnen(tester, app, _Wirt(eintrag: app.state.eintraege.single));
        expect(knopf(tester, 'Beginn-uhrzeit'), '02:30');

        await app.tippe(tester, find.byTooltip('Stillen: eine mehr'));
        await app.tippe(tester, find.text('Speichern'));
        await tester.pumpAndSettle();

        expect(app.server.geschrieben, <String>[
          'update {id: ${e.id}, unterbr_stillen: 1}',
        ]);
        expect(ergebnis(tester), 'Gespeichert');
      },
      jetzt: DateTime.utc(2026, 10, 25, 11),
    );
  });

  group('Notiz', () {
    testApp('höchstens 200 Zeichen', (WidgetTester tester, TestApp app) async {
      await oeffnen(tester, app, const _Wirt());
      final Finder feld = find.descendant(
        of: find.byKey(const Key('notiz')),
        matching: find.byType(TextField),
      );

      await tester.enterText(feld, 'x' * 250);
      await tester.pump();

      expect(tester.widget<TextField>(feld).controller!.text, hasLength(200));
      expect(find.text('200/200'), findsOneWidget);
    });
  });

  group('Darstellung', () {
    for (final Brightness modus in Brightness.values) {
      for (final double schrift in <double>[1, 2]) {
        testApp('${modus.name}, Schrift $schrift: kein Überlauf', (
          WidgetTester tester,
          TestApp app,
        ) async {
          handy(tester);
          final Eintrag e = await app.server.server.add(
            EintragEingabe(
              beginn: dez(1, 20, 5),
              ende: dez(2, 6, 40),
              unterbrStillen: 20,
              unterbrWindel: 20,
              unterbrSonstiges: 20,
              notiz: 'Eine Notiz, die lang genug ist, um umzubrechen.',
            ),
          );

          await tester.pumpWidget(
            app.seite(
              BearbeitenScreen(eintrag: e),
              modus: modus,
              schrift: schrift,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Der Eintrag verschwindet „auf dem Server“: Speichern meldet
          // dann einen Fehler, und auch der muss Platz haben.
          await app.server.server.delete(e.id);
          await app.tippe(tester, find.byTooltip('Stillen: eine weniger'));
          for (int i = 0; i < 8; i++) {
            await tester.drag(find.byType(ListView), const Offset(0, -400));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Schritt $i');
          }
          await app.tippe(tester, find.text('Speichern'));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('dialogfehler')), findsOneWidget);
          await tester.drag(find.byType(ListView), const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            Theme.of(tester.element(find.byType(BearbeitenScreen))).brightness,
            modus,
          );

          await tester.drag(find.byType(ListView), const Offset(0, 5000));
          await tester.pumpAndSettle();
          for (final String schluessel in <String>[
            'Beginn-datum',
            'Beginn-uhrzeit',
          ]) {
            await tester.ensureVisible(find.byKey(Key(schluessel)));
            expect(
              tester.getSize(find.byKey(Key(schluessel))).height,
              greaterThanOrEqualTo(48),
            );
          }
        });
      }
    }
  });
}
