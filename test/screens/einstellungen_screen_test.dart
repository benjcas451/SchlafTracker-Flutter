import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/screens/datei_dienst.dart';
import 'package:schlaf/screens/einstellungen_screen.dart';
import 'package:schlaf/screens/erklaerung_screen.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/texte/app_info.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/app_hilfen.dart';
import '../hilfen/fake_dienst.dart';
import '../hilfen/test_speicher.dart';
import '../hilfen/widget_hilfen.dart';

// Nur die Form einer PEM-Datei, kein Zertifikat und kein Schlüssel. Die
// Kopfzeile des Schlüssels ist zusammengesetzt, damit Suchläufe nach
// Geheimnissen hier nicht anschlagen.
const String _zertifikat =
    '-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n';
const String _art = 'PRIVATE KEY';
const String _schluessel = '-----BEGIN $_art-----\nAAAA\n-----END $_art-----\n';

GewaehlteDatei _datei(String name, String inhalt) =>
    GewaehlteDatei(name, Uint8List.fromList(utf8.encode(inhalt)));

void main() {
  setUpAll(schriftLaden);

  Future<void> oeffnen(WidgetTester tester, TestApp app) async {
    await tester.pumpWidget(app.seite(const EinstellungenScreen()));
    await tester.pump();
  }

  Finder feld(String schluessel) => find.descendant(
    of: find.byKey(Key(schluessel)),
    matching: find.byType(TextField),
  );

  String inhalt(WidgetTester tester, String schluessel) =>
      tester.widget<TextField>(feld(schluessel)).controller!.text;

  bool gewaehlt(WidgetTester tester, String schluessel) =>
      tester.widget<MhAuswahlZeile>(find.byKey(Key(schluessel))).gewaehlt;

  /// Tippt Text ein und schließt auf der Tastatur ab.
  Future<void> eingeben(
    WidgetTester tester,
    TestApp app,
    String schluessel,
    String text,
  ) async {
    await tester.ensureVisible(feld(schluessel));
    await tester.enterText(feld(schluessel), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await app.ruhe(tester);
  }

  group('Betriebsart', () {
    testApp('Lokal: Sicherung, keine Felder für den Server', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      expect(find.text('Einstellungen'), findsOneWidget);
      expect(find.text('BETRIEBSART'), findsOneWidget);
      expect(gewaehlt(tester, 'betriebsart-lokal'), isTrue);
      expect(gewaehlt(tester, 'betriebsart-server'), isFalse);
      expect(find.text('Lokal (auf diesem Gerät)'), findsWidgets);
      expect(find.text('SICHERUNG'), findsOneWidget);
      expect(find.text('Sicherung speichern'), findsOneWidget);
      expect(find.text('Sicherung einlesen'), findsOneWidget);
      expect(find.text('ANMELDUNG'), findsNothing);
      expect(find.byKey(const Key('feld-basis-url')), findsNothing);
      expect(find.text('Verbindung testen'), findsNothing);
      expect(find.text('ERKLÄRUNG'), findsOneWidget);
      expect(find.text('INFO'), findsOneWidget);
    }, lokal: true);

    testApp('Wechsel auf „Server“ zeigt Anmeldung und Felder, und zurück', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await app.tippe(tester, find.byKey(const Key('betriebsart-server')));

      expect(app.einstellungen.betriebsart, Betriebsart.server);
      expect(gewaehlt(tester, 'betriebsart-server'), isTrue);
      expect(find.text('ANMELDUNG'), findsOneWidget);
      for (final Anmeldeart art in Anmeldeart.values) {
        expect(find.text(art.anzeige), findsWidgets, reason: art.anzeige);
      }
      expect(gewaehlt(tester, 'anmeldung-apiKey'), isTrue);
      expect(find.byKey(const Key('feld-basis-url')), findsOneWidget);
      expect(find.text('Verbindung testen'), findsOneWidget);
      expect(find.text('SICHERUNG'), findsNothing);

      await app.tippe(tester, find.byKey(const Key('betriebsart-lokal')));

      expect(app.einstellungen.betriebsart, Betriebsart.lokal);
      expect(find.text('ANMELDUNG'), findsNothing);
      expect(find.text('SICHERUNG'), findsOneWidget);
    }, lokal: true);

    testApp('der Wechsel lädt die Startseite neu', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await app.starten(tester);
      expect(app.gebaut, <bool>[true]);
      await app.tippe(tester, find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.byKey(const Key('betriebsart-lokal')));
      await app.tippe(tester, find.text('Zurück'));
      await tester.pumpAndSettle();

      expect(app.gebaut, <bool>[true, true], reason: 'neuer Dienst');
      expect(app.state.istLokal, isTrue);
      expect(find.text('Wach seit 06:40'), findsOneWidget);
    });
  });

  group('Anmeldung', () {
    testApp('API-Key: Adresse und Schlüssel', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      expect(inhalt(tester, 'feld-basis-url'), testAdresse);
      expect(find.byKey(const Key('feld-api-key')), findsOneWidget);
      expect(find.text('Wird als Kopfzeile X-API-Key gesendet.'), findsOne);
      expect(find.byKey(const Key('feld-cf-id')), findsNothing);
      expect(find.byKey(const Key('feld-cf-secret')), findsNothing);
      expect(find.text('Client-Zertifikat'), findsNothing);
    });

    testApp('mTLS: Schlüssel freiwillig, dazu das Zertifikat', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await app.tippe(tester, find.byKey(const Key('anmeldung-api')));
      await app.warteAuf(
        tester,
        () => find.text('client.crt fehlt').evaluate().isNotEmpty,
      );

      expect(app.einstellungen.anmeldeart, Anmeldeart.mtls);
      expect(inhalt(tester, 'feld-basis-url'), '', reason: 'eigene Adresse');
      expect(find.byKey(const Key('feld-api-key')), findsOneWidget);
      expect(
        find.text('Leer lassen, wenn der Server keinen Key verlangt.'),
        findsOneWidget,
      );
      expect(find.text('Client-Zertifikat'), findsOneWidget);
      expect(find.text('client.crt fehlt'), findsOneWidget);
      expect(find.text('client.key fehlt'), findsOneWidget);
      expect(find.text('client.crt wählen'), findsOneWidget);
      expect(find.text('client.key wählen'), findsOneWidget);
      expect(find.text('Zertifikat entfernen'), findsNothing);
      expect(find.byKey(const Key('feld-cf-id')), findsNothing);
    });

    testApp('Cloudflare Access: Client-ID und Client-Secret', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await app.tippe(tester, find.byKey(const Key('anmeldung-cloudflare')));

      expect(app.einstellungen.anmeldeart, Anmeldeart.cloudflare);
      expect(find.byKey(const Key('feld-basis-url')), findsOneWidget);
      expect(find.byKey(const Key('feld-api-key')), findsOneWidget);
      expect(find.byKey(const Key('feld-cf-id')), findsOneWidget);
      expect(find.byKey(const Key('feld-cf-secret')), findsOneWidget);
      expect(find.text('Client-Zertifikat'), findsNothing);

      await eingeben(tester, app, 'feld-cf-id', 'beispiel.access');
      await eingeben(tester, app, 'feld-cf-secret', 'geheim');

      expect(app.einstellungen.cfClientId, 'beispiel.access');
      expect(app.einstellungen.cfClientSecret, 'geheim');
    });

    testApp('jede Anmeldung hat ihre eigene Adresse und ihren Schlüssel', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);
      await eingeben(tester, app, 'feld-api-key', 'schluessel-eins');

      await app.tippe(tester, find.byKey(const Key('anmeldung-cloudflare')));
      expect(inhalt(tester, 'feld-basis-url'), '');
      expect(inhalt(tester, 'feld-api-key'), '');
      await eingeben(
        tester,
        app,
        'feld-basis-url',
        'https://example.org/schlaf-tracker/api.php',
      );

      await app.tippe(tester, find.byKey(const Key('anmeldung-apiKey')));

      expect(inhalt(tester, 'feld-basis-url'), testAdresse);
      expect(inhalt(tester, 'feld-api-key'), 'schluessel-eins');
      expect(
        app.einstellungen.apiKeyFuer(Anmeldeart.apiKey),
        'schluessel-eins',
      );
      expect(
        app.einstellungen.basisUrlFuer(Anmeldeart.cloudflare),
        'https://example.org/schlaf-tracker/api.php',
      );
      expect(app.einstellungen.apiKeyFuer(Anmeldeart.cloudflare), '');
    });

    testApp('Schlüssel sind verdeckt; das Auge deckt sie auf', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);
      await eingeben(tester, app, 'feld-api-key', 'schluessel-eins');

      expect(
        tester.widget<TextField>(feld('feld-api-key')).obscureText,
        isTrue,
      );
      await app.tippe(tester, find.byTooltip('API-Key anzeigen'));
      expect(
        tester.widget<TextField>(feld('feld-api-key')).obscureText,
        isFalse,
      );
    });

    testApp('gestörter Schlüsselspeicher: Hinweis', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      expect(
        find.textContaining('Der Schlüsselspeicher des Geräts ist nicht'),
        findsOneWidget,
      );
    }, geheim: TestSpeicher()..gestoert = true);
  });

  group('Adresse', () {
    testApp('eine Adresse ohne https wird gemeldet und nicht übernommen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await eingeben(
        tester,
        app,
        'feld-basis-url',
        'http://example.org/schlaf-tracker/api.php',
      );

      expect(find.text('Nur Adressen mit https:// sind erlaubt.'), findsOne);
      expect(app.einstellungen.basisUrl, testAdresse, reason: 'bleibt');

      await eingeben(
        tester,
        app,
        'feld-basis-url',
        ' https://example.org/schlaf-tracker/api.php ',
      );

      expect(
        find.text('Nur Adressen mit https:// sind erlaubt.'),
        findsNothing,
      );
      expect(
        app.einstellungen.basisUrl,
        'https://example.org/schlaf-tracker/api.php',
      );
    });

    testApp('„Zurück“ übernimmt, was noch im Feld steht', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.starten(tester);
      await app.tippe(tester, find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await tester.enterText(feld('feld-api-key'), 'noch-nicht-bestaetigt');
      await app.tippe(tester, find.text('Zurück'));
      await tester.pumpAndSettle();

      expect(find.byType(EinstellungenScreen), findsNothing);
      expect(app.einstellungen.apiKey, 'noch-nicht-bestaetigt');
    });

    testApp('ein verlassenes Feld gilt als abgeschlossen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await tester.tap(feld('feld-api-key'));
      await tester.pump();
      await tester.enterText(feld('feld-api-key'), 'getippt');
      expect(app.einstellungen.apiKey, '', reason: 'nicht bei jedem Zeichen');

      // Tipp neben das Feld.
      await tester.tap(find.text('ANMELDUNG'));
      await app.ruhe(tester);

      expect(app.einstellungen.apiKey, 'getippt');
    });
  });

  group('Verbindung testen', () {
    testApp('klappt: „Die Verbindung steht.“', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Verbindung testen'));

      expect(
        find.descendant(
          of: find.byKey(const Key('testergebnis')),
          matching: find.text('Die Verbindung steht.'),
        ),
        findsOneWidget,
      );
      expect(app.gebaut, <bool>[false], reason: 'ohne Warteschlange');
      expect(app.server.aufrufe, <String>['status']);
    });

    testApp('scheitert: Der Text des Servers steht da', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.fehler = const SchlafFehler('Zugriff verweigert', 401);
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Verbindung testen'));

      expect(
        find.descendant(
          of: find.byKey(const Key('testergebnis')),
          matching: find.text('Zugriff verweigert'),
        ),
        findsOneWidget,
      );
      expect(find.text('Die Verbindung steht.'), findsNothing);
    });

    testApp('ohne Verbindung: Der Grund steht da', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.server.erreichbar = false;
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Verbindung testen'));

      expect(find.text('Keine Verbindung zu test.invalid.'), findsOneWidget);
    });

    testApp('der Test gilt den Eingaben, die gerade im Feld stehen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);
      await tester.enterText(feld('feld-api-key'), 'frisch-getippt');

      await app.tippe(tester, find.text('Verbindung testen'));

      expect(app.einstellungen.apiKey, 'frisch-getippt');
      expect(find.text('Die Verbindung steht.'), findsOneWidget);
    });

    testApp('mit ungültiger Adresse wird nicht getestet', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);
      await tester.enterText(feld('feld-basis-url'), 'example.org/api.php');

      await app.tippe(tester, find.text('Verbindung testen'));

      expect(app.server.aufrufe, isEmpty);
      expect(
        find.descendant(
          of: find.byKey(const Key('testergebnis')),
          matching: find.textContaining('keine vollständige Adresse'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Zertifikat', () {
    late Directory ordner;

    setUp(() {
      ordner = Directory.systemTemp.createTempSync('schlaf-zertifikat-test');
    });

    tearDown(() {
      if (ordner.existsSync()) ordner.deleteSync(recursive: true);
    });

    /// Die Einstellungen mit der Anmeldung mTLS und einer Ablage auf der
    /// Platte. Dateizugriffe brauchen echte Zeit; `warteAuf` lässt sie laufen.
    Future<TestApp> mtls(WidgetTester tester) async {
      final TestApp app = await TestApp.bauen(zertifikatOrdner: ordner);
      await app.einstellungen.setzeAnmeldeart(Anmeldeart.mtls);
      await oeffnen(tester, app);
      await app.warteAuf(
        tester,
        () => find.text('client.crt fehlt').evaluate().isNotEmpty,
      );
      return app;
    }

    Future<void> abbauen(WidgetTester tester, TestApp app) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await app.schliessen();
    }

    testWidgets('client.crt und client.key wählen, dann entfernen', (
      WidgetTester tester,
    ) async {
      handy(tester, const Size(400, 1800));
      final TestApp app = await mtls(tester);

      app.dateien.auswahl = _datei('irgendwas.pem', _zertifikat);
      await tester.tap(find.text('client.crt wählen'));
      await app.warteAuf(
        tester,
        () => find.text('client.crt vorhanden').evaluate().isNotEmpty,
      );
      expect(app.dateien.gefragt, <String?>['client.crt auswählen']);
      expect(find.text('client.crt übernommen'), findsOneWidget);
      expect(find.text('client.key fehlt'), findsOneWidget);
      expect(File('${ordner.path}/client.crt').readAsStringSync(), _zertifikat);

      app.dateien.auswahl = _datei('schluessel.pem', _schluessel);
      await tester.tap(find.text('client.key wählen'));
      await app.warteAuf(
        tester,
        () => find.text('client.key vorhanden').evaluate().isNotEmpty,
      );
      expect(app.dateien.gefragt.last, 'client.key auswählen');
      expect(File('${ordner.path}/client.key').existsSync(), isTrue);

      await tester.tap(find.text('Zertifikat entfernen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('werden von diesem Gerät gelöscht'), findsOne);
      await tester.tap(find.text('Entfernen'));
      await app.warteAuf(
        tester,
        () => find.text('client.crt fehlt').evaluate().isNotEmpty,
      );
      expect(find.text('client.key fehlt'), findsOneWidget);
      expect(find.text('Zertifikat entfernt'), findsOneWidget);
      expect(File('${ordner.path}/client.crt').existsSync(), isFalse);
      expect(File('${ordner.path}/client.key').existsSync(), isFalse);

      await abbauen(tester, app);
    });

    testWidgets('eine Datei ohne Zertifikat wird abgelehnt', (
      WidgetTester tester,
    ) async {
      handy(tester, const Size(400, 1800));
      final TestApp app = await mtls(tester);

      app.dateien.auswahl = _datei('notizen.txt', 'irgendein Text');
      await tester.tap(find.text('client.crt wählen'));
      await app.warteAuf(
        tester,
        () => find.byType(SnackBar).evaluate().isNotEmpty,
      );

      expect(
        find.text(
          'Die Datei enthält kein Zertifikat im PEM-Format (client.crt).',
        ),
        findsOneWidget,
      );
      expect(find.text('client.crt fehlt'), findsOneWidget);
      expect(File('${ordner.path}/client.crt').existsSync(), isFalse);

      await abbauen(tester, app);
    });

    testWidgets('abgebrochene Auswahl ändert nichts', (
      WidgetTester tester,
    ) async {
      handy(tester, const Size(400, 1800));
      final TestApp app = await mtls(tester);

      app.dateien.auswahl = null;
      await tester.tap(find.text('client.key wählen'));
      await app.ruhe(tester);

      expect(app.dateien.gefragt, <String?>['client.key auswählen']);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('client.key fehlt'), findsOneWidget);

      await abbauen(tester, app);
    });
  });

  group('Sicherung', () {
    testApp('„Sicherung speichern“ legt alle Einträge als Datei ab', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Sicherung speichern'));

      expect(app.dateien.gespeichert.keys, <String>[
        'schlaf-sicherung-2026-12-02.json',
      ]);
      final Map<String, dynamic> datei = (jsonDecode(
        app.dateien.gespeichert.values.single,
      ) as Map).cast<String, dynamic>();
      expect(datei['app'], 'schlaf');
      expect(datei['eintraege'], hasLength(1));
      expect(find.text('Sicherung gespeichert'), findsOneWidget);
    }, lokal: true);

    testApp('abgebrochenes Speichern meldet nichts', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.dateien.speichernGelingt = false;
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Sicherung speichern'));

      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const Key('sicherungfehler')), findsNothing);
    }, lokal: true);

    testApp('„Sicherung einlesen“ fragt nach, weil es den Bestand ersetzt', (
      WidgetTester tester,
      TestApp app,
    ) async {
      // Eine Sicherung mit zwei Einträgen, danach ein anderer Bestand.
      await app.nacht();
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 10), ende: dez(2, 11)),
      );
      final String sicherung = await app.server.server.sicherungExportieren();
      for (final Eintrag e in (await app.server.server.liste()).eintraege) {
        await app.server.server.delete(e.id);
      }
      await app.server.server.add(
        EintragEingabe(beginn: dez(2, 13), ende: dez(2, 14)),
      );
      app.dateien.auswahl = _datei('sicherung.json', sicherung);
      await app.starten(tester);
      expect(app.state.eintraege, hasLength(1));
      await app.tippe(tester, find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await app.tippe(tester, find.text('Sicherung einlesen'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('werden durch den Inhalt der Sicherung ersetzt'),
        findsOneWidget,
      );
      await app.tippe(tester, find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(app.dateien.gefragt, isEmpty);
      expect(app.state.eintraege, hasLength(1));

      await app.tippe(tester, find.text('Sicherung einlesen'));
      await tester.pumpAndSettle();
      await app.tippe(tester, find.text('Datei auswählen'));
      await tester.pumpAndSettle();

      expect(app.dateien.gefragt, <String?>['Sicherung auswählen']);
      expect(app.state.eintraege, hasLength(2));
      expect(find.text('Sicherung eingelesen: 2 Einträge.'), findsOneWidget);
      expect(find.byKey(const Key('sicherungfehler')), findsNothing);
    }, lokal: true);

    testApp('eine unpassende Datei wird gemeldet; der Bestand bleibt', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await app.nacht();
      app.dateien.auswahl = _datei('falsch.json', '{"app": "anders"}');
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Sicherung einlesen'));
      await tester.pumpAndSettle();
      await app.tippe(tester, find.text('Datei auswählen'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sicherungfehler')), findsOneWidget);
      expect((await app.server.server.liste()).eintraege, hasLength(1));
    }, lokal: true);

    testApp('zu große oder unlesbare Datei: Meldung des Dateidialogs', (
      WidgetTester tester,
      TestApp app,
    ) async {
      app.dateien.fehler = const SchlafFehler.hinweis('Die Datei ist zu groß.');
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Sicherung einlesen'));
      await tester.pumpAndSettle();
      await app.tippe(tester, find.text('Datei auswählen'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('sicherungfehler')),
          matching: find.text('Die Datei ist zu groß.'),
        ),
        findsOneWidget,
      );
    }, lokal: true);
  });

  group('Erklärung', () {
    testApp('„Aufbau API“ öffnet den Text, markierbar und scrollbar', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester);
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Aufbau API'));
      await tester.pumpAndSettle();

      expect(find.byType(ErklaerungScreen), findsOneWidget);
      expect(find.text('Aufbau API'), findsOneWidget);
      expect(find.text('Kurz gesagt'), findsOneWidget);
      expect(find.byType(SelectionArea), findsOneWidget);

      final Finder liste = find.descendant(
        of: find.byType(ErklaerungScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.textContaining('GET <Basis-URL>?action=status'),
        400,
        scrollable: liste.first,
      );
      await tester.scrollUntilVisible(
        find.text('Anmeldung'),
        800,
        scrollable: liste.first,
        maxScrolls: 200,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Zurück'));
      await tester.pumpAndSettle();
      expect(find.byType(ErklaerungScreen), findsNothing);
      expect(find.byType(EinstellungenScreen), findsOneWidget);
    });

    testApp('„Aufbau Datenbank“ zeigt beide Tabellen', (
      WidgetTester tester,
      TestApp app,
    ) async {
      handy(tester);
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Aufbau Datenbank'));
      await tester.pumpAndSettle();

      expect(find.byType(ErklaerungScreen), findsOneWidget);
      final Finder liste = find.descendant(
        of: find.byType(ErklaerungScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.textContaining('Tabelle "schlaf_entries"'),
        400,
        scrollable: liste.first,
      );
      final Finder befehl = find.textContaining(
        'CREATE TABLE schlaf_entries (',
      );
      await tester.scrollUntilVisible(
        befehl,
        400,
        scrollable: liste.first,
        maxScrolls: 200,
      );
      expect(tester.takeException(), isNull);

      // Der Befehl bricht nicht um (die Spalten bleiben untereinander),
      // sondern lässt sich zur Seite schieben.
      final Text text = tester.widget<Text>(befehl);
      expect(text.softWrap, isFalse);
      expect(text.style!.fontFamily, 'monospace');
      expect(text.style!.fontFamilyFallback, contains('Menlo'));
      final SingleChildScrollView quer = tester.widget<SingleChildScrollView>(
        find.ancestor(of: befehl, matching: find.byType(SingleChildScrollView)),
      );
      expect(quer.scrollDirection, Axis.horizontal);
    });

    for (final double schrift in <double>[1, 2]) {
      testApp('Schrift $schrift: der ganze Text ohne Überlauf', (
        WidgetTester tester,
        TestApp app,
      ) async {
        handy(tester);
        tester.platformDispatcher.textScaleFactorTestValue = schrift;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await app.starten(tester);
        await app.tippe(tester, find.byTooltip('Einstellungen'));
        await tester.pumpAndSettle();
        await app.tippe(tester, find.text('Aufbau Datenbank'));
        await tester.pumpAndSettle();

        final Finder liste = find.descendant(
          of: find.byType(ErklaerungScreen),
          matching: find.byType(ListView),
        );
        for (int i = 0; i < 40; i++) {
          await tester.drag(liste, const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Schritt $i');
        }
        expect(find.textContaining('"Aufbau API"'), findsWidgets);
      });
    }
  });

  group('Info', () {
    testApp('Version und Betriebsart', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      MhListenZeile zeile(String titel) => tester.widget<MhListenZeile>(
        find.byWidgetPredicate(
          (Widget w) => w is MhListenZeile && w.titel == titel,
        ),
      );
      expect(zeile('Version').wert, appVersion);
      expect(zeile('Betriebsart').wert, 'Server');
      expect(zeile('Anmeldung').wert, 'API - API-Key');
      expect(zeile('Zeitzone').wert, 'Europe/Berlin');
    });

    testApp('„Lizenzen“ öffnet die Lizenzseite', (
      WidgetTester tester,
      TestApp app,
    ) async {
      await oeffnen(tester, app);

      await app.tippe(tester, find.text('Lizenzen'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  group('Darstellung', () {
    final Map<String, Future<void> Function(TestApp app)> lagen =
        <String, Future<void> Function(TestApp app)>{
          'Lokal': (TestApp app) =>
              app.einstellungen.setzeBetriebsart(Betriebsart.lokal),
          for (final Anmeldeart art in Anmeldeart.values)
            art.anzeige: (TestApp app) async {
              await app.einstellungen.setzeAnmeldeart(art);
              await app.einstellungen.setzeApiKey(art, 'ein-langer-schluessel');
              await app.einstellungen.setzeBasisUrl(
                art,
                'https://example.org/ein/ziemlich/langer/pfad/schlaf-tracker/'
                'api.php',
              );
            },
        };

    for (final Brightness modus in Brightness.values) {
      for (final double schrift in <double>[1, 2]) {
        for (final String lage in lagen.keys) {
          testApp('$lage, ${modus.name}, Schrift $schrift: kein Überlauf', (
            WidgetTester tester,
            TestApp app,
          ) async {
            handy(tester);
            await lagen[lage]!(app);

            await tester.pumpWidget(
              app.seite(
                const EinstellungenScreen(),
                modus: modus,
                schrift: schrift,
              ),
            );
            await tester.pump();
            // Der Stand des Zertifikats kommt von der Platte.
            await app.echteZeit(tester);
            if (!app.einstellungen.istLokal) {
              app.server.fehler = const SchlafFehler(
                'Die Anmeldung wurde abgelehnt (401). Bitte Schlüssel oder '
                'Zertifikat in den Einstellungen prüfen.',
                401,
              );
              await app.tippe(tester, find.text('Verbindung testen'));
            }
            await tester.drag(find.byType(ListView), const Offset(0, 5000));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            for (int i = 0; i < 10; i++) {
              await tester.drag(find.byType(ListView), const Offset(0, -500));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Schritt $i');
            }
            expect(
              Theme.of(tester.element(find.byType(EinstellungenScreen)))
                  .brightness,
              modus,
            );
          });
        }
      }
    }
  });
}
