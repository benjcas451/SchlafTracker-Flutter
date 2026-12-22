import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:schlaf/app.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/screens/app_uhr.dart';
import 'package:schlaf/screens/datei_dienst.dart';
import 'package:schlaf/services/cert_source.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/services/schlaf_service.dart';
import 'package:schlaf/settings/app_settings.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_dienst.dart';
import 'test_speicher.dart';
import 'widget_hilfen.dart';

/// Erfundene Adresse für Tests; `.invalid` gibt es nicht.
const String testAdresse = 'https://test.invalid/schlaf-tracker/api.php';

/// Nachgestellte Dateidialoge.
class FakeDateien implements DateiDienst {
  /// Was die nächste Auswahl liefert; `null` heißt abgebrochen.
  GewaehlteDatei? auswahl;

  /// Wird bei der nächsten Auswahl geworfen.
  SchlafFehler? fehler;

  /// `false`: „Speichern unter“ wird abgebrochen.
  bool speichernGelingt = true;

  /// Titel der geöffneten Auswahldialoge.
  final List<String?> gefragt = <String?>[];

  /// Gespeicherte Dateien: Name → Inhalt.
  final Map<String, String> gespeichert = <String, String>{};

  @override
  Future<GewaehlteDatei?> waehlen({String? titel, int maxBytes = 0}) async {
    gefragt.add(titel);
    final SchlafFehler? f = fehler;
    if (f != null) throw f;
    return auswahl;
  }

  @override
  Future<bool> speichern({
    required String name,
    required Uint8List bytes,
    String mimeType = '',
  }) async {
    if (!speichernGelingt) return false;
    gespeichert[name] = utf8.decode(bytes);
    return true;
  }
}

/// Alles, was ein Widget-Test der App braucht: stellbare Uhr, nachgestellter
/// Server, Einstellungen, Zustand und Dateidialoge.
///
/// Die Datenbank des nachgestellten Servers läuft ohne zweites Isolate, weil
/// Widget-Tests die Zeit anhalten.
class TestApp {
  TestApp._(
    this.uhr,
    this.server,
    this.prefs,
    this.einstellungen,
    this.state,
    this.zertifikatOrdner,
  );

  final Uhr uhr;
  final FakeDienst server;
  final SharedPreferences prefs;
  final AppSettings einstellungen;
  final AppState state;
  final Directory? zertifikatOrdner;
  final FakeDateien dateien = FakeDateien();

  /// Wie oft ein Dienst gebaut wurde: `true` mit Warteschlange, `false` ohne
  /// („Verbindung testen“).
  final List<bool> gebaut = <bool>[];

  /// Baut die Umgebung. [lokal]: Betriebsart „Lokal“, der Zustand spricht
  /// direkt mit der Datenbank. Sonst Betriebsart „Server“ mit [testAdresse];
  /// [warteschlange] stellt die Warteschlange davor wie in der App.
  ///
  /// [zertifikatOrdner]: Ablage für das Client-Zertifikat (sonst ungenutzt).
  static Future<TestApp> bauen({
    DateTime? jetzt,
    bool lokal = false,
    bool warteschlange = false,
    Directory? zertifikatOrdner,
    TestSpeicher? geheim,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final AppSettings einstellungen = await AppSettings.laden(
      prefs: prefs,
      geheim: geheim ?? TestSpeicher(),
      certSource: CertSource(
        ordner: () async =>
            zertifikatOrdner ?? Directory('/nicht/vorhanden/schlaf-test'),
      ),
    );
    if (!lokal) {
      await einstellungen.setzeBetriebsart(Betriebsart.server);
      await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, testAdresse);
    }
    final Uhr uhr = Uhr(jetzt ?? dez(2, 15));
    final FakeDienst server = FakeDienst(
      uhr.call,
      fabrik: databaseFactoryFfiNoIsolate,
    );
    late final TestApp app;
    final AppState state = AppState(
      einstellungen,
      jetzt: uhr.call,
      wiederholung: null,
      dienstBauen: (AppSettings e, {required bool mitWarteschlange}) {
        app.gebaut.add(mitWarteschlange);
        // Lokal: die Datenbank selbst (sie kann auch die Sicherung).
        if (e.istLokal) return _LokalImTest(server.server);
        if (!mitWarteschlange || !warteschlange) return server;
        return OfflineService(
          server: server,
          kennung: e.warteschlangenKennung,
          prefs: prefs,
          jetzt: uhr.call,
        );
      },
    );
    return app = TestApp._(
      uhr,
      server,
      prefs,
      einstellungen,
      state,
      zertifikatOrdner,
    );
  }

  /// Die App mit Startseite, wie `main()` sie startet.
  Widget get widget => SchlafApp(
    einstellungen: einstellungen,
    state: state,
    dateien: dateien,
    uhr: AppUhr(uhr.call),
  );

  /// Eine einzelne Seite mit allem, was die App bereitstellt (Einstellungen,
  /// Zustand, Dateidialoge, Uhr), für Tests ohne Startseite.
  Widget seite(
    Widget home, {
    Brightness modus = Brightness.light,
    double schrift = 1,
  }) => MultiProvider(
    providers: <SingleChildWidget>[
      ChangeNotifierProvider<AppSettings>.value(value: einstellungen),
      ChangeNotifierProvider<AppState>.value(value: state),
      Provider<DateiDienst>.value(value: dateien),
      Provider<AppUhr>.value(value: AppUhr(uhr.call)),
    ],
    child: mhRahmen(home, modus: modus, schrift: schrift),
  );

  /// Startet die App und lädt den Stand.
  Future<void> starten(WidgetTester tester) async {
    await tester.pumpWidget(widget);
    await state.laden();
    await tester.pump();
  }

  /// Wartet, bis alle begonnenen Aktionen durch sind, und zeichnet neu.
  Future<void> ruhe(WidgetTester tester) async {
    await tester.pump();
    await state.bereit;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Wartet auf etwas, das echte Zeit braucht (Dateien des Zertifikats):
  /// lässt die echte Uhr kurz laufen und zeichnet neu, bis [fertig] zutrifft.
  Future<void> warteAuf(WidgetTester tester, bool Function() fertig) async {
    for (int i = 0; i < 200 && !fertig(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(fertig(), isTrue, reason: 'nicht rechtzeitig fertig geworden');
  }

  /// Lässt die echte Uhr kurz laufen, ohne auf etwas Bestimmtes zu warten
  /// (der Stand des Zertifikats steht vielleicht außerhalb des Bildes).
  Future<void> echteZeit(WidgetTester tester) async {
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
  }

  /// Tippt und wartet auf das Ergebnis. Liegt das Ziel weiter unten in einer
  /// Liste und ist noch nicht gebaut, wird dorthin gescrollt.
  Future<void> tippe(WidgetTester tester, Finder ziel) async {
    if (ziel.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        ziel,
        300,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 100,
      );
    }
    await tester.ensureVisible(ziel);
    await tester.pump();
    await tester.tap(ziel);
    await ruhe(tester);
  }

  /// Eine Nacht von 20:05 bis 06:40 „auf dem Server“.
  Future<Eintrag> nacht() => server.server.add(
    EintragEingabe(
      beginn: dez(1, 20, 5),
      ende: dez(2, 6, 40),
      unterbrStillen: 3,
      unterbrWindel: 1,
      notiz: 'Zähne',
    ),
  );

  /// Ein Schlaf, der seit gestern 10:00 läuft und damit überfällig ist.
  Future<Eintrag> ueberfaelliger() async {
    final DateTime jetzt = uhr.jetzt;
    uhr.jetzt = dez(1, 10);
    final Eintrag e = await server.server.start();
    uhr.jetzt = jetzt;
    return e;
  }

  Future<void> schliessen() async {
    state.dispose();
    await server.server.schliessen();
  }
}

/// Widget-Test mit einer [TestApp].
///
/// Die Umgebung entsteht und endet **im Test selbst**, nicht in `setUp` und
/// `tearDown`: Widget-Tests laufen mit angehaltener Zeit in einer eigenen
/// Zone. Was dort begonnen wurde (etwa die geöffnete Datenbank), lässt sich
/// von außerhalb nicht mehr abwarten; der Test bliebe hängen.
void testApp(
  String beschreibung,
  Future<void> Function(WidgetTester tester, TestApp app) ablauf, {
  DateTime? jetzt,
  bool lokal = false,
  bool warteschlange = false,
  Directory? zertifikatOrdner,
  TestSpeicher? geheim,
  Size flaeche = const Size(400, 1800),
}) {
  testWidgets(beschreibung, (WidgetTester tester) async {
    // Hohes Fenster: Die ganze Seite ist gebaut, ohne zu scrollen. Tests zur
    // Darstellung stellen selbst die Größe eines Handys ein.
    tester.view.physicalSize = flaeche;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final TestApp app = await TestApp.bauen(
      jetzt: jetzt,
      lokal: lokal,
      warteschlange: warteschlange,
      zertifikatOrdner: zertifikatOrdner,
      geheim: geheim,
    );
    try {
      await ablauf(tester, app);
    } finally {
      // Erst die Oberfläche abbauen (Zeitgeber, Zuhörer), dann schließen.
      await tester.pumpWidget(const SizedBox.shrink());
      await app.schliessen();
    }
  });
}

/// Betriebsart „Lokal“ im Test: die Datenbank des nachgestellten Servers als
/// Dienst der App, samt Sicherung. `dispose` lässt sie offen, damit der Test
/// den Bestand auch nach einem Wechsel der Betriebsart ansehen kann.
class _LokalImTest implements SchlafService, LokalSicherung {
  _LokalImTest(this._db);

  final LokalService _db;

  @override
  Future<Status> status() => _db.status();

  @override
  Future<Liste> liste({int limit = 30, int? vor}) =>
      _db.liste(limit: limit, vor: vor);

  @override
  Future<Eintrag> start({DateTime? beginn}) => _db.start(beginn: beginn);

  @override
  Future<Eintrag> stop({DateTime? ende}) => _db.stop(ende: ende);

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) =>
      _db.unterbrechung(grund, schritt, id: id);

  @override
  Future<Eintrag> add(EintragEingabe eingabe) => _db.add(eingabe);

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) =>
      _db.update(id, aenderung);

  @override
  Future<void> delete(int id) => _db.delete(id);

  @override
  Future<String> verlauf(String zeitraum) => _db.verlauf(zeitraum);

  @override
  Future<String> sicherungExportieren() => _db.sicherungExportieren();

  @override
  Future<int> sicherungImportieren(String text) =>
      _db.sicherungImportieren(text);

  @override
  void dispose() {}
}
