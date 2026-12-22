import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/screens/einstellungen_screen.dart';
import 'package:schlaf/screens/verlauf_screen.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/app_hilfen.dart';
import '../hilfen/fake_dienst.dart';
import '../hilfen/widget_hilfen.dart';

/// Die mitgelieferte Beispielantwort eines Zeitraums, als Antwort des Servers.
Future<String> ausDatei(String zeitraum) async =>
    File('assets/verlauf/schlaf-$zeitraum.json').readAsStringSync();

const String leereAntwort =
    '{"version": 1, "app": "schlaf", "zeitraum": "30t", "achse": ['
    '{"label": "1.12.", "lang": "Dienstag, 01.12.2026", "teilweise": false}], '
    '"zusammenfassung": [{"name": "Ø Schlaf pro Tag", "wert": 0, "einheit": "Std."}], '
    '"diagramme": [{"id": "schlaf", "art": "balken", "titel": "Schlaf pro Tag", '
    '"reihen": [{"id": "nacht", "name": "Nacht", "farbe": "data-3", "werte": [0]}]}, '
    '{"id": "gruende", "art": "kreis", "titel": "Gründe", "segmente": []}]}';

void main() {
  setUpAll(schriftLaden);

  Widget seite(
    TestApp app, {
    int neuLaden = 0,
    Brightness modus = Brightness.light,
    double schrift = 1,
  }) => app.seite(
    Scaffold(
      body: SafeArea(child: VerlaufScreen(neuLaden: neuLaden)),
    ),
    modus: modus,
    schrift: schrift,
  );

  /// Lässt angestoßene Abrufe fertig werden und zeichnet neu.
  Future<void> ruhe(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Zeigt den Verlauf, wie die Startseite ihn zeigt, mit den mitgelieferten
  /// Beispieldateien als Antwort des Servers.
  Future<void> oeffne(
    WidgetTester tester,
    TestApp app, {
    Brightness modus = Brightness.light,
    double schrift = 1,
  }) async {
    app.server.verlaufAntwort ??= ausDatei;
    await tester.pumpWidget(seite(app, modus: modus, schrift: schrift));
    await ruhe(tester);
  }

  Future<void> tippe(WidgetTester tester, Finder ziel) async {
    await tester.ensureVisible(ziel);
    await tester.pump();
    await tester.tap(ziel);
    await ruhe(tester);
  }

  /// Die Abrufe des Verlaufs, ohne `status` und `liste`.
  List<String> abrufe(TestApp app) =>
      app.server.aufrufe.where((String a) => a.startsWith('verlauf')).toList();

  /// Der Zeitraum der Antwort, die gerade gezeichnet ist.
  String? gezeigt(WidgetTester tester) {
    final Finder f = find.byType(MhVerlauf);
    return f.evaluate().isEmpty
        ? null
        : tester.widget<MhVerlauf>(f).verlauf.zeitraum;
  }

  String gewaehlt(WidgetTester tester) {
    final MhVerlaufSchalter schalter = tester.widget<MhVerlaufSchalter>(
      find.byType(MhVerlaufSchalter),
    );
    return schalter.gewaehlt;
  }

  group('Laden', () {
    testApp('beginnt mit 30 Tagen und zeichnet die Antwort des Servers', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);

      expect(abrufe(app), <String>['verlauf 30t']);
      expect(gewaehlt(tester), '30t');
      expect(gezeigt(tester), '30t');
      for (final String name in <String>['7 T', '30 T', '6 M', '1 J']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(find.byKey(const Key('kennzahlen')), findsOneWidget);
      expect(find.text('Ø Schlaf pro Tag'), findsOneWidget);
      expect(find.byType(MhDiagramm), findsNWidgets(4));
      expect(find.text('Schlaf pro Tag'), findsOneWidget);
      expect(find.text('Gründe der Unterbrechungen'), findsOneWidget);
      // Weder Beispiel noch alter Stand.
      expect(find.textContaining('Beispieldaten'), findsNothing);
      expect(find.textContaining('Stand:'), findsNothing);
      expect(find.text('Erneut versuchen'), findsNothing);
    });

    testApp('solange die Antwort aussteht: Ladeanzeige unter dem Schalter', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Completer<String> antwort = Completer<String>();
      app.server.verlaufAntwort = (_) => antwort.future;

      await tester.pumpWidget(seite(app));
      await tester.pump();

      expect(find.bySemanticsLabel('Verlauf wird geladen'), findsOneWidget);
      expect(find.byType(MhVerlaufSchalter), findsOneWidget);
      expect(find.byType(MhVerlauf), findsNothing);

      antwort.complete(ausDatei('30t'));
      await ruhe(tester);

      expect(find.bySemanticsLabel('Verlauf wird geladen'), findsNothing);
      expect(gezeigt(tester), '30t');
    });

    testApp('Zeitraumwechsel lädt neu', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);

      await tippe(tester, find.text('7 T'));
      expect(abrufe(app), <String>['verlauf 30t', 'verlauf 7t']);
      expect(gewaehlt(tester), '7t');
      expect(gezeigt(tester), '7t');
      expect(
        tester
            .widget<CustomPaint>(
              find.byKey(const ValueKey<String>('diagramm-schlaf')),
            )
            .painter,
        isA<GebuendeltMaler>().having(
          (GebuendeltMaler m) => m.plan.anzahl,
          'Bündel',
          7,
        ),
      );

      await tippe(tester, find.text('6 M'));
      await tippe(tester, find.text('1 J'));
      await tippe(tester, find.text('30 T'));
      expect(abrufe(app), <String>[
        'verlauf 30t',
        'verlauf 7t',
        'verlauf 6m',
        'verlauf 1j',
        'verlauf 30t',
      ]);
      expect(gezeigt(tester), '30t');
    });

    testApp('ein Tipp auf den gewählten Zeitraum lädt nicht noch einmal', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);

      await tippe(tester, find.text('30 T'));

      expect(abrufe(app), <String>['verlauf 30t']);
    });

    testApp('eine überholte Antwort wird verworfen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      final Completer<String> langsam = Completer<String>();
      app.server.verlaufAntwort = (String z) =>
          z == '30t' ? langsam.future : ausDatei(z);
      await tester.pumpWidget(seite(app));
      await tester.pump();

      await tippe(tester, find.text('7 T'));
      expect(gezeigt(tester), '7t');

      langsam.complete(ausDatei('30t'));
      await ruhe(tester);

      expect(gewaehlt(tester), '7t');
      expect(gezeigt(tester), '7t');
    });

    testApp('„Aktualisieren“ lädt den gewählten Zeitraum neu', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      await tippe(tester, find.text('6 M'));

      await tester.pumpWidget(seite(app, neuLaden: 1));
      await ruhe(tester);

      expect(abrufe(app), <String>['verlauf 30t', 'verlauf 6m', 'verlauf 6m']);
      expect(gezeigt(tester), '6m');

      // Derselbe Zähler noch einmal: kein neuer Abruf.
      await tester.pumpWidget(seite(app, neuLaden: 1));
      await ruhe(tester);
      expect(abrufe(app), hasLength(3));
    });

    testApp('über die Startseite: Knopf im Kopf, Zeitraum bleibt gemerkt', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = ausDatei;
      await app.starten(tester);

      await app.tippe(tester, find.text('Verlauf'));
      await ruhe(tester);
      expect(gezeigt(tester), '30t');

      await tippe(tester, find.text('7 T'));
      await app.tippe(tester, find.byTooltip('Aktualisieren'));
      await ruhe(tester);
      expect(abrufe(app), <String>['verlauf 30t', 'verlauf 7t', 'verlauf 7t']);

      // Zur Eingabe und zurück: Es bleibt bei 7 Tagen.
      await app.tippe(tester, find.text('Eintragen'));
      expect(find.byType(VerlaufScreen), findsNothing);
      await app.tippe(tester, find.text('Verlauf'));
      await ruhe(tester);

      expect(gewaehlt(tester), '7t');
      expect(gezeigt(tester), '7t');
      expect(abrufe(app).last, 'verlauf 7t');
    });
  });

  group('Fehler', () {
    testApp('Fehler des Servers: Text und „Erneut versuchen“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler('Interner Fehler', 500);
      await oeffne(tester, app);

      expect(
        find.text('Der Verlauf konnte nicht geladen werden. Interner Fehler'),
        findsOneWidget,
      );
      expect(find.byType(MhVerlauf), findsNothing);
      expect(find.text('Einstellungen öffnen'), findsNothing);
      // Der Schalter bleibt bedienbar.
      expect(find.byType(MhVerlaufSchalter), findsOneWidget);

      app.server.fehler = null;
      await tippe(tester, find.text('Erneut versuchen'));

      expect(find.textContaining('konnte nicht geladen werden'), findsNothing);
      expect(gezeigt(tester), '30t');
      expect(abrufe(app), <String>['verlauf 30t', 'verlauf 30t']);
    });

    testApp('der Server kennt den Aufruf nicht: nur der Verlauf meldet es', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = (_) =>
          throw const SchlafFehler('Unbekannte Aktion', 404);
      await oeffne(tester, app);

      expect(
        find.text('Der Verlauf konnte nicht geladen werden. Unbekannte Aktion'),
        findsOneWidget,
      );
      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(app.state.fehler, isNull);
    });

    testApp('401: zusätzlich der Weg in die Einstellungen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler('Unauthorized', 401);
      await oeffne(tester, app);

      expect(find.textContaining('Unauthorized'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);

      await tester.tap(find.text('Einstellungen öffnen'));
      await tester.pumpAndSettle();

      expect(find.byType(EinstellungenScreen), findsOneWidget);
    });

    testApp('unlesbare Antwort: Hinweis statt Diagrammen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = (_) async => '<html>Wartung</html>';
      await oeffne(tester, app);

      expect(
        find.text('Die Antwort des Servers ließ sich nicht lesen.'),
        findsOneWidget,
      );
      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(find.byType(MhVerlauf), findsNothing);
    });

    testApp('andere Version des Vertrags: Hinweis auf ein Update', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = (_) async =>
          '{"version": 2, "app": "schlaf", "diagramme": []}';
      await oeffne(tester, app);

      expect(find.text('App-Update nötig'), findsOneWidget);
      expect(
        find.textContaining('Der Server liefert ein neueres Format.'),
        findsOneWidget,
      );
      expect(find.byType(MhVerlauf), findsNothing);
      expect(find.byType(MhDiagramm), findsNothing);
    });
  });

  group('ohne Verbindung', () {
    testApp('der zuletzt geladene Stand mit „Stand: …“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      expect(find.textContaining('Stand:'), findsNothing);

      // Am nächsten Morgen ist die Verbindung weg.
      app.uhr.jetzt = dez(3, 9, 30);
      app.server.erreichbar = false;
      await tester.pumpWidget(seite(app, neuLaden: 1));
      await ruhe(tester);

      expect(find.text('Stand: 02.12.2026, 15:00'), findsOneWidget);
      expect(
        find.text(
          'Keine Verbindung. Angezeigt wird der zuletzt geladene Stand.',
        ),
        findsOneWidget,
      );
      expect(gezeigt(tester), '30t');
      expect(find.byType(MhDiagramm), findsNWidgets(4));
      expect(find.text('Erneut versuchen'), findsNothing);
    });

    testApp('ohne gespeicherten Stand: ein Satz statt leerer Diagramme', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      app.server.erreichbar = false;

      await tippe(tester, find.text('6 M'));

      expect(
        find.text(
          'Keine Verbindung. Für diesen Zeitraum ist noch kein Stand '
          'gespeichert.',
        ),
        findsOneWidget,
      );
      expect(find.byType(MhVerlauf), findsNothing);
      expect(find.textContaining('Stand:'), findsNothing);

      // Der Zeitraum mit Stand ist weiter zu sehen.
      await tippe(tester, find.text('30 T'));
      expect(find.textContaining('Stand: '), findsOneWidget);
      expect(gezeigt(tester), '30t');

      // Verbindung wieder da: „Erneut versuchen“ lädt frisch.
      await tippe(tester, find.text('6 M'));
      app.server.erreichbar = true;
      await tippe(tester, find.text('Erneut versuchen'));
      expect(gezeigt(tester), '6m');
      expect(find.textContaining('Stand:'), findsNothing);
      expect(find.textContaining('Keine Verbindung'), findsNothing);
    });

    testApp('mit Warteschlange davor, wie in der App', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      app.server.erreichbar = false;

      await tester.pumpWidget(seite(app, neuLaden: 1));
      await ruhe(tester);

      expect(find.text('Stand: 02.12.2026, 15:00'), findsOneWidget);
      expect(gezeigt(tester), '30t');
      expect(app.state.offline, isTrue);
    }, warteschlange: true);

    testApp('eine andere Verbindung sieht den Stand nicht', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      app.server.erreichbar = false;

      await app.einstellungen.setzeBasisUrl(
        Anmeldeart.apiKey,
        'https://anderer.invalid/schlaf-tracker/api.php',
      );
      await ruhe(tester);
      await app.state.bereit;
      await ruhe(tester);

      expect(find.textContaining('Stand:'), findsNothing);
      expect(find.byType(MhVerlauf), findsNothing);
      expect(
        find.textContaining('noch kein Stand gespeichert'),
        findsOneWidget,
      );
    });
  });

  group('Einstellungen geändert', () {
    testApp('eine andere Verbindung lädt den Verlauf neu', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);
      expect(abrufe(app), hasLength(1));

      await app.einstellungen.setzeBasisUrl(
        Anmeldeart.apiKey,
        'https://anderer.invalid/schlaf-tracker/api.php',
      );
      await ruhe(tester);
      await app.state.bereit;
      await ruhe(tester);

      expect(abrufe(app), <String>['verlauf 30t', 'verlauf 30t']);
      expect(gezeigt(tester), '30t');
    });

    testApp('solange die Einstellungen offen sind, wird nicht geladen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = ausDatei;
      await app.starten(tester);
      await app.tippe(tester, find.text('Verlauf'));
      await ruhe(tester);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();
      expect(find.byType(EinstellungenScreen), findsOneWidget);
      expect(abrufe(app), hasLength(1));

      // Eine neue Adresse und ein neuer Schlüssel: zwei Änderungen der
      // Verbindung, während die Einstellungen offen sind.
      for (final (String feld, String text) in <(String, String)>[
        ('feld-basis-url', 'https://anderer.invalid/api.php'),
        ('feld-api-key', 'erfundener-schluessel'),
      ]) {
        final Finder eingabe = find.descendant(
          of: find.byKey(Key(feld)),
          matching: find.byType(TextField),
        );
        await tester.ensureVisible(eingabe);
        await tester.enterText(eingabe, text);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await app.ruhe(tester);
      }
      expect(app.einstellungen.basisUrl, 'https://anderer.invalid/api.php');
      await app.state.bereit;
      expect(abrufe(app), hasLength(1));

      // Zurück im Verlauf: einmal neu laden.
      await tester.tap(find.text('Zurück'));
      await tester.pumpAndSettle();
      await app.state.bereit;
      await ruhe(tester);

      expect(find.byType(EinstellungenScreen), findsNothing);
      expect(abrufe(app), hasLength(2));
      expect(gezeigt(tester), '30t');
    });
  });

  group('Betriebsart „Lokal“', () {
    testApp('zeigt die Beispieldaten, deutlich gekennzeichnet', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await tester.pumpWidget(seite(app));
      // Die Beispieldatei wird wirklich von der Platte gelesen.
      await app.warteAuf(
        tester,
        () => find.byType(MhVerlauf).evaluate().isNotEmpty,
      );

      expect(find.text('Beispieldaten'), findsOneWidget);
      expect(find.textContaining('Erfundene Zahlen'), findsOneWidget);
      expect(find.textContaining('Stand:'), findsNothing);
      expect(find.byType(MhDiagramm), findsNWidgets(4));
      // Der Hinweis steht über den Diagrammen.
      expect(
        tester.getTopLeft(find.text('Beispieldaten')).dy,
        lessThan(tester.getTopLeft(find.byType(MhVerlauf)).dy),
      );
      // Nichts davon kommt in den Zwischenspeicher.
      expect(
        app.prefs.getKeys().where(
          (String k) => k.startsWith('schlaf.verlauf.'),
        ),
        isEmpty,
      );
    }, lokal: true);

    testApp('auch nach einem Zeitraumwechsel', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await tester.pumpWidget(seite(app));
      await app.warteAuf(
        tester,
        () => find.byType(MhVerlauf).evaluate().isNotEmpty,
      );

      await tester.tap(find.text('1 J'));
      await tester.pump();
      expect(find.byType(MhVerlauf), findsNothing);
      await app.warteAuf(
        tester,
        () => find.byType(MhVerlauf).evaluate().isNotEmpty,
      );

      expect(gewaehlt(tester), '1j');
      expect(find.text('Beispieldaten'), findsOneWidget);
    }, lokal: true);
  });

  group('leer', () {
    testApp('noch keine Daten: ein Satz für die ganze Ansicht', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.verlaufAntwort = (_) async => leereAntwort;
      await oeffne(tester, app);

      expect(
        find.text('In diesem Zeitraum gibt es noch keine Daten.'),
        findsOneWidget,
      );
      expect(find.byType(MhDiagramm), findsNothing);
      expect(find.text('Erneut versuchen'), findsNothing);
      expect(find.byType(MhVerlaufSchalter), findsOneWidget);
    });
  });

  group('alle vier Beispieldateien', () {
    testApp('werden über die Ansicht vollständig gezeichnet', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffne(tester, app);

      for (final String zeitraum in <String>['7t', '6m', '1j', '30t']) {
        await tippe(tester, find.text(mhZeitraumName(zeitraum)));

        final Verlauf erwartet = Verlauf.ausText(await ausDatei(zeitraum));
        expect(gezeigt(tester), zeitraum);
        expect(
          find.byType(MhDiagramm),
          findsNWidgets(erwartet.diagramme.length),
          reason: zeitraum,
        );
        for (final VerlaufDiagramm d in erwartet.diagramme) {
          expect(find.text(d.titel), findsOneWidget, reason: d.titel);
          expect(
            find.byKey(ValueKey<String>('diagramm-${d.id}')),
            findsOneWidget,
            reason: '$zeitraum ${d.id}',
          );
        }
        expect(tester.takeException(), isNull, reason: zeitraum);
      }
    }, flaeche: const Size(400, 4000));
  });

  group('Darstellung', () {
    for (final Brightness modus in Brightness.values) {
      testApp('${modus.name}: Schrift 2,0 auf einem kleinen Handy', (
        WidgetTester tester,
        TestApp app,
      ) async {
        await oeffne(tester, app, modus: modus, schrift: 2);
        expect(tester.takeException(), isNull);
        expect(gezeigt(tester), '30t');

        // Jede Tippfläche des Schalters ist mindestens 48 hoch.
        expect(
          tester.getSize(find.byType(MhVerlaufSchalter)).height,
          greaterThanOrEqualTo(48),
        );

        // Bis ans Ende scrollen: nichts läuft über.
        await tester.drag(find.byType(ListView), const Offset(0, -6000));
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Alter Stand ohne Verbindung.
        app.server.erreichbar = false;
        await tester.pumpWidget(
          seite(app, neuLaden: 1, modus: modus, schrift: 2),
        );
        await ruhe(tester);
        expect(find.textContaining('Stand: '), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Fehler mit beiden Knöpfen.
        app.server.erreichbar = true;
        app.server.fehler = const SchlafFehler('Unauthorized', 401);
        await tester.pumpWidget(
          seite(app, neuLaden: 2, modus: modus, schrift: 2),
        );
        await ruhe(tester);
        expect(find.text('Einstellungen öffnen'), findsOneWidget);
        for (final String knopf in <String>[
          'Erneut versuchen',
          'Einstellungen öffnen',
        ]) {
          final Size groesse = tester.getSize(
            find.ancestor(
              of: find.text(knopf),
              matching: find.byType(OutlinedButton),
            ),
          );
          expect(groesse.height, greaterThanOrEqualTo(48), reason: knopf);
          expect(groesse.width, lessThanOrEqualTo(360), reason: knopf);
        }
        expect(tester.takeException(), isNull);

        // Hinweis auf ein Update.
        app.server.fehler = null;
        app.server.verlaufAntwort = (_) async => '{"version": 3}';
        await tester.pumpWidget(
          seite(app, neuLaden: 3, modus: modus, schrift: 2),
        );
        await ruhe(tester);
        expect(find.text('App-Update nötig'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, flaeche: handyKlein);
    }

    testApp(
      'Beispieldaten mit großer Schrift, dunkel',
      (WidgetTester tester, TestApp app) async {
        await tester.pumpWidget(seite(app, modus: Brightness.dark, schrift: 2));
        await app.warteAuf(
          tester,
          () => find.byType(MhVerlauf).evaluate().isNotEmpty,
        );

        expect(find.text('Beispieldaten'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      lokal: true,
      flaeche: handyKlein,
    );
  });
}
