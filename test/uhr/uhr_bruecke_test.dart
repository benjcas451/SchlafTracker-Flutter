import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/cert_source.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/settings/app_settings.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/state/app_state.dart';
import 'package:schlaf/uhr/uhr_bruecke.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hilfen/fake_dienst.dart';
import '../hilfen/test_speicher.dart';

const String adresse = 'https://test.invalid/schlaf-tracker/api.php';

/// Erfundenes PEM; die Brücke reicht die Bytes nur weiter.
const String zertifikatPem =
    '-----BEGIN CERTIFICATE-----\nZXJmdW5kZW4=\n-----END CERTIFICATE-----\n';
const String schluesselPem =
    '-----BEGIN PRIVATE KEY-----\nZXJmdW5kZW4=\n-----END PRIVATE KEY-----\n';

void main() {
  late Uhr uhr;
  late FakeDienst server;
  late SharedPreferences prefs;
  late AppSettings einstellungen;
  late AppState state;
  late UhrBruecke bruecke;
  late Directory ordner;

  /// Wie in der App: Warteschlange vor dem nachgestellten Server.
  AppState zustand() => AppState(
    einstellungen,
    jetzt: uhr.call,
    wiederholung: null,
    dienstBauen: (AppSettings e, {required bool mitWarteschlange}) {
      if (!mitWarteschlange) return server;
      return OfflineService(
        server: server,
        kennung: e.warteschlangenKennung,
        prefs: prefs,
        jetzt: uhr.call,
      );
    },
  );

  Future<Map<String, dynamic>> frage(
    String aktion, [
    Map<String, dynamic>? argumente,
  ]) => bruecke.beantworten(<String, dynamic>{
    'action': aktion,
    'arguments': ?argumente,
  });

  Map<String, dynamic> daten(Map<String, dynamic> antwort) =>
      (antwort['data'] as Map).cast<String, dynamic>();

  Map<String, dynamic>? status(Map<String, dynamic> antwort) =>
      (daten(antwort)['status'] as Map?)?.cast<String, dynamic>();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    ordner = await Directory.systemTemp.createTemp('schlaf-uhr-test');
    einstellungen = await AppSettings.laden(
      prefs: prefs,
      geheim: TestSpeicher(),
      certSource: CertSource(ordner: () async => ordner),
    );
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, adresse);
    await einstellungen.setzeApiKey(Anmeldeart.apiKey, 'erfundener-schluessel');
    uhr = Uhr(dez(2, 15));
    server = FakeDienst(uhr.call);
    state = zustand();
    bruecke = UhrBruecke(state, ohneOberflaeche: true, geraet: 'Handy');
  });

  tearDown(() async {
    state.dispose();
    await server.server.schliessen();
    await ordner.delete(recursive: true);
  });

  group('status', () {
    test('ohne Eintrag: wach, nichts zum Zurücknehmen', () async {
      final Map<String, dynamic> antwort = await frage('status');
      expect(antwort['ok'], isTrue);
      expect(antwort['version'], UhrBruecke.version);
      expect(status(antwort), <String, dynamic>{
        'laeuft': false,
        'eintrag': null,
        'wach_seit': null,
        'heute': <String, dynamic>{
          'minuten': 0,
          'tag_minuten': 0,
          'schlaefchen': 0,
        },
      });
      expect(daten(antwort)['rueckgaengig'], isNull);
      expect(daten(antwort)['wartend'], 0);
      expect(daten(antwort)['meldung'], isNull);
    });

    test('zeigt, was das andere Gerät getippt hat', () async {
      await server.server.start(beginn: dez(2, 14, 30));
      final Map<String, dynamic> antwort = await frage('status');
      expect(status(antwort)!['laeuft'], isTrue);
      final Map<String, dynamic> eintrag = (status(antwort)!['eintrag'] as Map)
          .cast<String, dynamic>();
      // So wie der Server: Berliner Zeit mit Versatz, auf die Minute.
      expect(eintrag['beginn'], '2026-12-02T14:30:00+01:00');
      expect(eintrag['dauer_minuten'], 30);
      expect(eintrag['art'], 'tag');
    });

    test('Fehler des Servers kommt als Text, nicht als Ausnahme', () async {
      server.fehler = const SchlafFehler('Unauthorized', 401);
      final Map<String, dynamic> antwort = await frage('status');
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], 'Unauthorized');
      expect(status(antwort), isNull);
      // Ohne Oberfläche bleibt der Fehler nicht im Zustand liegen.
      expect(state.fehler, isNull);
    });
  });

  group('start und stop', () {
    test(
      '„Schläft jetzt“ beginnt einen Schlaf und lässt sich zurücknehmen',
      () async {
        final Map<String, dynamic> antwort = await frage('start');
        expect(antwort['ok'], isTrue);
        expect(status(antwort)!['laeuft'], isTrue);
        expect(daten(antwort)['rueckgaengig'], <String, dynamic>{
          'art': 'start',
          'id': 1,
        });
        expect(server.geschrieben, <String>['start']);
      },
    );

    test('„Aufgewacht“ beendet ihn und sagt die Dauer', () async {
      await frage('start');
      uhr.jetzt = dez(2, 16, 10);
      final Map<String, dynamic> antwort = await frage('stop');
      expect(antwort['ok'], isTrue);
      expect(status(antwort)!['laeuft'], isFalse);
      expect(status(antwort)!['wach_seit'], '2026-12-02T16:10:00+01:00');
      expect(daten(antwort)['meldung'], 'Aufgewacht nach 1 Std 10 Min');
      expect(daten(antwort)['rueckgaengig'], <String, dynamic>{
        'art': 'stop',
        'id': 1,
      });
      // Die Meldung ist abgeholt; die nächste Antwort wiederholt sie nicht.
      expect(state.meldung, isNull);
      expect(daten(await frage('status'))['meldung'], isNull);
    });

    test(
      'läuft schon einer (409): Stand neu geladen, Hinweis statt Fehler',
      () async {
        await frage('status');
        await server.server.start(beginn: dez(2, 14, 30));
        final Map<String, dynamic> antwort = await frage('start');
        expect(antwort['ok'], isTrue);
        expect(status(antwort)!['laeuft'], isTrue);
        expect(
          daten(antwort)['meldung'],
          endsWith('Der Stand wurde neu geladen.'),
        );
        expect(daten(antwort)['rueckgaengig'], isNull);
      },
    );

    test('ohne Verbindung: Der Tipp wartet auf dem Handy', () async {
      await frage('status');
      server.erreichbar = false;
      final Map<String, dynamic> antwort = await frage('start');
      expect(antwort['ok'], isTrue);
      expect(status(antwort)!['laeuft'], isTrue);
      expect(daten(antwort)['wartend'], 1);

      server.erreichbar = true;
      final Map<String, dynamic> danach = await frage('status');
      expect(daten(danach)['wartend'], 0);
      expect(server.geschrieben, <String>['start 2026-12-02T14:00:00Z']);
    });
  });

  group('unterbrechung', () {
    test('zählt am laufenden Schlaf', () async {
      await frage('start');
      await frage('unterbrechung', <String, dynamic>{
        'grund': 'stillen',
        'schritt': 1,
      });
      final Map<String, dynamic> antwort = await frage(
        'unterbrechung',
        <String, dynamic>{'grund': 'windel', 'schritt': 1},
      );
      expect(antwort['ok'], isTrue);
      final Map<String, dynamic> eintrag = (status(antwort)!['eintrag'] as Map)
          .cast<String, dynamic>();
      expect(eintrag[Grund.stillen.spalte], 1);
      expect(eintrag[Grund.windel.spalte], 1);
      expect(eintrag['unterbrechungen'], 2);
    });

    test('anderswo beendet (409): Stand neu geladen, Hinweis', () async {
      await frage('start');
      uhr.jetzt = dez(2, 15, 30);
      // Das andere Gerät tippt „Aufgewacht“; Handy und Uhr wissen es noch nicht.
      await server.server.stop();
      final Map<String, dynamic> antwort = await frage(
        'unterbrechung',
        <String, dynamic>{'grund': 'stillen', 'schritt': 1},
      );
      expect(antwort['ok'], isTrue);
      expect(status(antwort)!['laeuft'], isFalse);
      expect(
        daten(antwort)['meldung'],
        endsWith('Der Stand wurde neu geladen.'),
      );
    });

    test('läuft keiner: Fehler mit dem Stand, nichts geschrieben', () async {
      await frage('status');
      final Map<String, dynamic> antwort = await frage(
        'unterbrechung',
        <String, dynamic>{'grund': 'stillen', 'schritt': 1},
      );
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], 'Es läuft kein Schlaf.');
      expect(status(antwort)!['laeuft'], isFalse);
      expect(server.geschrieben, isEmpty);
    });

    test('unvollständige Anfrage wird abgelehnt, nichts geschrieben', () async {
      await frage('start');
      for (final Map<String, dynamic> argumente in <Map<String, dynamic>>[
        <String, dynamic>{},
        <String, dynamic>{'grund': 'hunger', 'schritt': 1},
        <String, dynamic>{'grund': 'stillen', 'schritt': 2},
        <String, dynamic>{'grund': 'stillen', 'schritt': '1'},
      ]) {
        final Map<String, dynamic> antwort = await frage(
          'unterbrechung',
          argumente,
        );
        expect(antwort['ok'], isFalse, reason: '$argumente');
      }
      expect(server.geschrieben, <String>['start']);
    });
  });

  group('rueckgaengig', () {
    test('nach „Schläft jetzt“: Der Eintrag ist wieder weg', () async {
      final Map<String, dynamic> start = await frage('start');
      final Map<String, dynamic> antwort = await frage(
        'rueckgaengig',
        (daten(start)['rueckgaengig'] as Map).cast<String, dynamic>(),
      );
      expect(antwort['ok'], isTrue);
      expect(status(antwort)!['laeuft'], isFalse);
      expect(daten(antwort)['meldung'], 'Zurückgenommen');
      expect(daten(antwort)['rueckgaengig'], isNull);
      expect((await server.server.liste()).eintraege, isEmpty);
    });

    test('nach „Aufgewacht“: Der Schlaf läuft wieder', () async {
      await frage('start');
      uhr.jetzt = dez(2, 16);
      final Map<String, dynamic> stop = await frage('stop');
      final Map<String, dynamic> antwort = await frage(
        'rueckgaengig',
        (daten(stop)['rueckgaengig'] as Map).cast<String, dynamic>(),
      );
      expect(antwort['ok'], isTrue);
      expect(status(antwort)!['laeuft'], isTrue);
      expect(daten(antwort)['meldung'], 'Schläft weiter');
    });

    test(
      'trifft den genannten Tipp, auch wenn das Handy ihn vergessen hat',
      () async {
        final Map<String, dynamic> start = await frage('start');
        state.rueckgaengigVerwerfen();
        final Map<String, dynamic> antwort = await frage(
          'rueckgaengig',
          (daten(start)['rueckgaengig'] as Map).cast<String, dynamic>(),
        );
        expect(antwort['ok'], isTrue);
        expect(status(antwort)!['laeuft'], isFalse);
      },
    );

    test('ohne art oder id wird nichts gelöscht', () async {
      await frage('start');
      final Map<String, dynamic> antwort = await frage(
        'rueckgaengig',
        <String, dynamic>{'art': 'alles'},
      );
      expect(antwort['ok'], isFalse);
      expect(server.geschrieben, <String>['start']);
    });
  });

  group('verbindung', () {
    test('Betriebsart „Lokal“: nichts zu übernehmen', () async {
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(antwort['ok'], isTrue);
      expect(daten(antwort), <String, dynamic>{'mode': 'lokal'});
    });

    test('API-Key', () async {
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(daten(antwort), <String, dynamic>{
        'mode': 'apiKey',
        'base_url': adresse,
        'api_key': 'erfundener-schluessel',
      });
    });

    test('API-Key fehlt: Fehlertext statt halber Verbindung', () async {
      await einstellungen.setzeApiKey(Anmeldeart.apiKey, '');
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], 'Auf dem Handy ist kein API-Key eingetragen.');
      expect(antwort.containsKey('data'), isFalse);
    });

    test('mTLS: Zertifikat und Schlüssel als Base64, Key freiwillig', () async {
      await einstellungen.setzeAnmeldeart(Anmeldeart.mtls);
      await einstellungen.setzeBasisUrl(Anmeldeart.mtls, adresse);
      await einstellungen.zertifikatImportieren(
        utf8.encode(zertifikatPem),
        schluessel: false,
      );
      await einstellungen.zertifikatImportieren(
        utf8.encode(schluesselPem),
        schluessel: true,
      );
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(antwort['ok'], isTrue);
      expect(daten(antwort)['mode'], 'api');
      expect(daten(antwort)['api_key'], '');
      expect(
        utf8.decode(base64Decode(daten(antwort)['client_cert'] as String)),
        zertifikatPem,
      );
      expect(
        utf8.decode(base64Decode(daten(antwort)['client_key'] as String)),
        schluesselPem,
      );
    });

    test('mTLS ohne Zertifikat', () async {
      await einstellungen.setzeAnmeldeart(Anmeldeart.mtls);
      await einstellungen.setzeBasisUrl(Anmeldeart.mtls, adresse);
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], 'Auf dem Handy fehlt das Client-Zertifikat.');
    });

    test('Cloudflare Access: beide Kopfzeilen, sonst Fehler', () async {
      await einstellungen.setzeAnmeldeart(Anmeldeart.cloudflare);
      await einstellungen.setzeBasisUrl(Anmeldeart.cloudflare, adresse);
      await einstellungen.setzeCfClientId('erfundene-id.access');
      expect((await frage('verbindung'))['ok'], isFalse);

      await einstellungen.setzeCfClientSecret('erfundenes-secret');
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(daten(antwort), <String, dynamic>{
        'mode': 'cloudflare',
        'base_url': adresse,
        'api_key': '',
        'cf_access_client_id': 'erfundene-id.access',
        'cf_access_client_secret': 'erfundenes-secret',
      });
    });

    test('ohne Adresse', () async {
      await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, '');
      final Map<String, dynamic> antwort = await frage('verbindung');
      expect(antwort['ok'], isFalse);
      expect(
        antwort['error'],
        'Auf dem Handy ist keine Adresse des Servers eingetragen.',
      );
    });
  });

  group('Uhr mit eigener Verbindung weicht auf das Handy aus', () {
    test('gleiche Adresse: wird ausgeführt', () async {
      final Map<String, dynamic> antwort = await frage(
        'start',
        <String, dynamic>{'server': adresse},
      );
      expect(antwort['ok'], isTrue);
      expect(server.geschrieben, <String>['start']);
    });

    test('andere Adresse: abgelehnt, nichts geschrieben', () async {
      final Map<String, dynamic> antwort = await frage(
        'start',
        <String, dynamic>{'server': 'https://anders.invalid/api.php'},
      );
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], contains('andere Verbindung'));
      expect(server.aufrufe, isEmpty);
    });

    test('Handy inzwischen „Lokal“: abgelehnt', () async {
      await einstellungen.setzeBetriebsart(Betriebsart.lokal);
      final Map<String, dynamic> antwort = await frage(
        'status',
        <String, dynamic>{'server': adresse},
      );
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], contains('andere Verbindung'));
    });

    test('die Verbindung selbst lässt sich immer neu holen', () async {
      final Map<String, dynamic> antwort = await frage(
        'verbindung',
        <String, dynamic>{'server': 'https://anders.invalid/api.php'},
      );
      expect(antwort['ok'], isTrue);
    });
  });

  group('Protokoll', () {
    test('unbekannte Anfrage: Hinweis auf ein Update', () async {
      final Map<String, dynamic> antwort = await frage('tanzen');
      expect(antwort['ok'], isFalse);
      expect(antwort['error'], contains('aktualisieren'));
    });

    test('als Text: Anfrage und Antwort sind JSON', () async {
      final Object? antwort = jsonDecode(
        await bruecke.beantworteText('{"action": "start"}'),
      );
      expect(antwort, isA<Map<String, dynamic>>());
      expect((antwort! as Map<String, dynamic>)['ok'], isTrue);
    });

    test('Unlesbares bekommt eine Antwort statt einer Ausnahme', () async {
      for (final String text in <String>[
        '',
        'kein json',
        '[1, 2]',
        '"start"',
      ]) {
        final Map<String, dynamic> antwort = (jsonDecode(
          await bruecke.beantworteText(text),
        ) as Map).cast<String, dynamic>();
        expect(antwort['ok'], isFalse, reason: text);
        expect(antwort['error'], isNotEmpty);
      }
    });

    test('mit Oberfläche bleibt die Meldung für die App stehen', () async {
      final UhrBruecke mitApp = UhrBruecke(state, geraet: 'Handy');
      await mitApp.beantworten(<String, dynamic>{'action': 'start'});
      uhr.jetzt = dez(2, 15, 45);
      final Map<String, dynamic> antwort = await mitApp.beantworten(
        <String, dynamic>{'action': 'stop'},
      );
      expect(daten(antwort)['meldung'], 'Aufgewacht nach 45 Min');
      expect(state.meldung, 'Aufgewacht nach 45 Min');
    });

    test('holt die App die Meldung ab, hat die Uhr sie trotzdem', () async {
      // Wie die Startseite: zeigt die Meldung und nimmt sie aus dem Zustand.
      state.addListener(() {
        if (state.meldung != null) scheduleMicrotask(state.meldungGelesen);
      });
      final UhrBruecke mitApp = UhrBruecke(state, geraet: 'Handy');
      await mitApp.beantworten(<String, dynamic>{'action': 'start'});
      uhr.jetzt = dez(2, 15, 45);
      final Map<String, dynamic> antwort = await mitApp.beantworten(
        <String, dynamic>{'action': 'stop'},
      );
      await Future<void>.delayed(Duration.zero);
      expect(state.meldung, isNull);
      expect(daten(antwort)['meldung'], 'Aufgewacht nach 45 Min');
    });
  });
}
