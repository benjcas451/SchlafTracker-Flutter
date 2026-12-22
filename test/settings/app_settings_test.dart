import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/services/cert_source.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/settings/app_settings.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hilfen/test_speicher.dart';

const String adresseA = 'https://a.invalid/schlaf-tracker/api.php';
const String adresseB = 'https://b.invalid/schlaf-tracker/api.php';

void main() {
  late SharedPreferences prefs;
  late TestSpeicher geheim;

  Future<AppSettings> laden() =>
      AppSettings.laden(prefs: prefs, geheim: geheim);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    geheim = TestSpeicher();
  });

  group('erster Start', () {
    test('lokal, und keine Vorgabe für Adresse oder Schlüssel', () async {
      final AppSettings e = await laden();

      expect(e.betriebsart, Betriebsart.lokal);
      expect(e.anmeldeart, Anmeldeart.apiKey);
      for (final Anmeldeart art in Anmeldeart.values) {
        expect(e.basisUrlFuer(art), isEmpty, reason: art.name);
        expect(e.apiKeyFuer(art), isEmpty, reason: art.name);
      }
      expect(e.basisUrl, isEmpty);
      expect(e.apiKey, isEmpty);
      expect(e.cfClientId, isEmpty);
      expect(e.cfClientSecret, isEmpty);
      expect(e.geheimspeicherGestoert, isFalse);
      expect(prefs.getKeys(), isEmpty);
      expect(geheim.werte, isEmpty);
    });
  });

  group('Bezeichnungen', () {
    test('wie in den Schwester-Apps', () {
      expect(Betriebsart.server.anzeige, 'Server');
      expect(Betriebsart.lokal.anzeige, 'Lokal (auf diesem Gerät)');
      expect(Anmeldeart.apiKey.anzeige, 'API - API-Key');
      expect(Anmeldeart.mtls.anzeige, 'API - mTLS (optional +API-Key)');
      expect(Anmeldeart.cloudflare.anzeige, 'Cloudflare Access Header');
    });

    test('unbekannte gespeicherte Werte fallen auf die Vorgabe zurück', () {
      expect(Betriebsart.ausSchluessel('quatsch'), Betriebsart.lokal);
      expect(Betriebsart.ausSchluessel('server'), Betriebsart.server);
      expect(Anmeldeart.ausSchluessel(null), Anmeldeart.apiKey);
      expect(Anmeldeart.ausSchluessel('api'), Anmeldeart.mtls);
      expect(Anmeldeart.ausSchluessel('cloudflare'), Anmeldeart.cloudflare);
    });
  });

  group('ändern und wieder laden', () {
    test(
      'Adressen und Schlüssel je Anmeldeart überschreiben sich nicht',
      () async {
        final AppSettings e = await laden();

        await e.setzeBasisUrl(Anmeldeart.apiKey, '  $adresseA ');
        await e.setzeBasisUrl(Anmeldeart.cloudflare, adresseB);
        await e.setzeApiKey(Anmeldeart.apiKey, ' schluessel-a ');
        await e.setzeApiKey(Anmeldeart.mtls, 'schluessel-m');

        expect(e.basisUrlFuer(Anmeldeart.apiKey), adresseA);
        expect(e.basisUrlFuer(Anmeldeart.cloudflare), adresseB);
        expect(e.basisUrlFuer(Anmeldeart.mtls), isEmpty);
        expect(e.apiKeyFuer(Anmeldeart.apiKey), 'schluessel-a');
        expect(e.apiKeyFuer(Anmeldeart.mtls), 'schluessel-m');
        expect(e.apiKeyFuer(Anmeldeart.cloudflare), isEmpty);
      },
    );

    test('die aktive Adresse folgt der Anmeldeart', () async {
      final AppSettings e = await laden();
      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
      await e.setzeBasisUrl(Anmeldeart.mtls, adresseB);
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');

      expect(e.basisUrl, adresseA);
      expect(e.apiKey, 'schluessel-a');
      await e.setzeAnmeldeart(Anmeldeart.mtls);
      expect(e.basisUrl, adresseB);
      expect(e.apiKey, isEmpty);
    });

    test('alles überlebt einen Neustart', () async {
      final AppSettings erste = await laden();
      await erste.setzeBetriebsart(Betriebsart.server);
      await erste.setzeAnmeldeart(Anmeldeart.cloudflare);
      await erste.setzeBasisUrl(Anmeldeart.cloudflare, adresseB);
      await erste.setzeApiKey(Anmeldeart.cloudflare, 'schluessel-c');
      await erste.setzeCfClientId('kennung.access');
      await erste.setzeCfClientSecret('geheim');

      final AppSettings zweite = await laden();

      expect(zweite.betriebsart, Betriebsart.server);
      expect(zweite.anmeldeart, Anmeldeart.cloudflare);
      expect(zweite.basisUrl, adresseB);
      expect(zweite.apiKey, 'schluessel-c');
      expect(zweite.cfClientId, 'kennung.access');
      expect(zweite.cfClientSecret, 'geheim');
    });

    test('Schlüssel und Token liegen nur im Geheimspeicher', () async {
      final AppSettings e = await laden();
      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
      await e.setzeCfClientId('kennung.access');
      await e.setzeCfClientSecret('geheim');

      final String offen = prefs
          .getKeys()
          .map((String k) => '$k=${prefs.get(k)}')
          .join('\n');
      expect(offen, contains(adresseA));
      expect(offen, isNot(contains('schluessel-a')));
      expect(offen, isNot(contains('kennung.access')));
      expect(offen, isNot(contains('geheim')));
      expect(
        geheim.werte.values,
        containsAll(<String>['schluessel-a', 'kennung.access', 'geheim']),
      );
    });

    test(
      'ein geleerter Schlüssel wird aus dem Geheimspeicher entfernt',
      () async {
        final AppSettings e = await laden();
        await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
        expect(geheim.werte, hasLength(1));

        await e.setzeApiKey(Anmeldeart.apiKey, '  ');

        expect(e.apiKey, isEmpty);
        expect(geheim.werte, isEmpty);
      },
    );

    test('meldet Änderungen, aber nicht denselben Wert noch einmal', () async {
      final AppSettings e = await laden();
      int meldungen = 0;
      e.addListener(() => meldungen++);

      await e.setzeBetriebsart(Betriebsart.server);
      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
      expect(meldungen, 3);

      await e.setzeBetriebsart(Betriebsart.server);
      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
      expect(meldungen, 3);
    });
  });

  group('Geheimspeicher gestört', () {
    test('die App startet trotzdem, mit leeren Feldern und Hinweis', () async {
      geheim.werte['irgendwas'] = 'x';
      geheim.gestoert = true;

      final AppSettings e = await laden();

      expect(e.apiKey, isEmpty);
      expect(e.geheimspeicherGestoert, isTrue);
    });

    test('ein Schlüssel gilt dann nur für diese Sitzung', () async {
      final AppSettings e = await laden();
      geheim.gestoert = true;

      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');

      expect(e.apiKey, 'schluessel-a');
      expect(e.geheimspeicherGestoert, isTrue);
      expect(geheim.werte, isEmpty);
    });
  });

  group('Kennung der Warteschlange und Signatur', () {
    test('die Kennung folgt Anmeldeart und Adresse', () async {
      final AppSettings e = await laden();
      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
      expect(e.warteschlangenKennung, 'schlaf:apiKey|$adresseA');

      await e.setzeBasisUrl(Anmeldeart.apiKey, adresseB);
      expect(e.warteschlangenKennung, 'schlaf:apiKey|$adresseB');

      await e.setzeBasisUrl(Anmeldeart.mtls, adresseB);
      await e.setzeAnmeldeart(Anmeldeart.mtls);
      expect(e.warteschlangenKennung, 'schlaf:api|$adresseB');
    });

    test('die Kennung enthält keinen Schlüssel', () async {
      final AppSettings e = await laden();
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
      expect(e.warteschlangenKennung, isNot(contains('schluessel-a')));
    });

    test(
      'die Signatur ändert sich mit allem, was den Dienst betrifft',
      () async {
        final AppSettings e = await laden();
        final Set<String> gesehen = <String>{e.signatur};

        await e.setzeBetriebsart(Betriebsart.server);
        expect(gesehen.add(e.signatur), isTrue);
        await e.setzeBasisUrl(Anmeldeart.apiKey, adresseA);
        expect(gesehen.add(e.signatur), isTrue);
        await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
        expect(gesehen.add(e.signatur), isTrue);
        await e.setzeAnmeldeart(Anmeldeart.cloudflare);
        expect(gesehen.add(e.signatur), isTrue);
        await e.setzeCfClientId('kennung.access');
        expect(gesehen.add(e.signatur), isTrue);
        await e.setzeCfClientSecret('geheim');
        expect(gesehen.add(e.signatur), isTrue);

        // Felder einer anderen Anmeldeart betreffen den aktiven Dienst nicht.
        final String vorher = e.signatur;
        await e.setzeBasisUrl(Anmeldeart.mtls, adresseB);
        expect(e.signatur, vorher);
        // Im lokalen Modus spielt die Verbindung keine Rolle.
        await e.setzeBetriebsart(Betriebsart.lokal);
        final String lokal = e.signatur;
        await e.setzeBasisUrl(Anmeldeart.cloudflare, adresseA);
        expect(e.signatur, lokal);
      },
    );

    test('die Signatur verrät keine Geheimnisse', () async {
      final AppSettings e = await laden();
      await e.setzeBetriebsart(Betriebsart.server);
      await e.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
      expect(e.signatur, isNot(contains('schluessel-a')));
    });
  });

  group('Adresse prüfen', () {
    test('https mit Host ist in Ordnung', () {
      expect(basisUrlPruefen(adresseA), isNull);
      expect(basisUrlPruefen('  $adresseA  '), isNull);
    });

    test('leer, http und Unsinn werden abgelehnt', () {
      expect(basisUrlPruefen(''), 'Die Adresse fehlt.');
      expect(
        basisUrlPruefen('http://a.invalid/schlaf-tracker/api.php'),
        'Nur Adressen mit https:// sind erlaubt.',
      );
      expect(basisUrlPruefen('a.invalid/api.php'), isNotNull);
      expect(basisUrlPruefen('https:///api.php'), isNotNull);
    });
  });

  group('Zertifikat im App-Speicher', () {
    late Directory ordner;

    setUp(() async {
      ordner = await Directory.systemTemp.createTemp('schlaf-zert-');
    });

    tearDown(() => ordner.delete(recursive: true));

    Future<AppSettings> mitOrdner() => AppSettings.laden(
      prefs: prefs,
      geheim: geheim,
      certSource: CertSource(
        ordner: () async => Directory('${ordner.path}/zertifikat'),
      ),
    );

    const String zertifikat =
        '-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n';
    // Nur die Form einer PEM-Datei, kein Schlüssel. Die Kopfzeile ist
    // zusammengesetzt, damit Suchläufe nach Geheimnissen hier nicht anschlagen.
    const String art = 'PRIVATE KEY';
    const String schluessel =
        '-----BEGIN $art-----\nAAAA\n-----END $art-----\n';

    test('übernehmen, Stand abfragen, löschen', () async {
      final AppSettings e = await mitOrdner();
      expect(await e.zertifikatVorhanden(), (
        zertifikat: false,
        schluessel: false,
      ));
      int meldungen = 0;
      e.addListener(() => meldungen++);
      final String vorher = e.signatur;

      await e.zertifikatImportieren(zertifikat.codeUnits, schluessel: false);
      expect(await e.zertifikatVorhanden(), (
        zertifikat: true,
        schluessel: false,
      ));
      await e.zertifikatImportieren(schluessel.codeUnits, schluessel: true);
      expect(await e.zertifikatVorhanden(), (
        zertifikat: true,
        schluessel: true,
      ));
      expect(meldungen, 2);
      expect(
        File('${ordner.path}/zertifikat/client.crt').readAsStringSync(),
        zertifikat,
      );
      expect(
        File('${ordner.path}/zertifikat/client.key').readAsStringSync(),
        schluessel,
      );

      // Im Server-Modus mit mTLS baut ein neues Zertifikat den Dienst neu.
      await e.setzeBetriebsart(Betriebsart.server);
      await e.setzeAnmeldeart(Anmeldeart.mtls);
      final String mitAltem = e.signatur;
      await e.zertifikatImportieren(zertifikat.codeUnits, schluessel: false);
      expect(e.signatur, isNot(mitAltem));
      expect(e.signatur, isNot(vorher));

      await e.zertifikatLoeschen();
      expect(await e.zertifikatVorhanden(), (
        zertifikat: false,
        schluessel: false,
      ));
    });

    test('falsche Dateien werden abgelehnt und nicht abgelegt', () async {
      final AppSettings e = await mitOrdner();

      await expectLater(
        e.zertifikatImportieren('irgendein Text'.codeUnits, schluessel: false),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler f) => f.text,
            'text',
            contains('kein Zertifikat'),
          ),
        ),
      );
      await expectLater(
        e.zertifikatImportieren(zertifikat.codeUnits, schluessel: true),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler f) => f.text,
            'text',
            contains('keinen Schlüssel'),
          ),
        ),
      );
      await expectLater(
        e.zertifikatImportieren(
          '-----BEGIN ENCRYPTED $art-----\nAAAA\n'.codeUnits,
          schluessel: true,
        ),
        throwsA(
          isA<SchlafFehler>().having(
            (SchlafFehler f) => f.text,
            'text',
            contains('Passwort'),
          ),
        ),
      );
      expect(await e.zertifikatVorhanden(), (
        zertifikat: false,
        schluessel: false,
      ));
    });

    test(
      'unbrauchbares Paar: Prüfen meldet einen verständlichen Fehler',
      () async {
        final AppSettings e = await mitOrdner();
        await e.zertifikatImportieren(zertifikat.codeUnits, schluessel: false);
        await e.zertifikatImportieren(schluessel.codeUnits, schluessel: true);

        await expectLater(
          e.certSource.pruefen(),
          throwsA(
            isA<SchlafFehler>().having(
              (SchlafFehler f) => f.text,
              'text',
              contains('lässt sich nicht laden'),
            ),
          ),
        );
      },
    );

    test('ein echtes Paar lässt sich laden', () async {
      final ProcessResult lauf = Process.runSync('openssl', <String>[
        'req', '-x509', '-newkey', 'ec', '-pkeyopt', //
        'ec_paramgen_curve:prime256v1', '-nodes', '-days', '2',
        '-subj', '/CN=Testgeraet',
        '-keyout', '${ordner.path}/k.pem', '-out', '${ordner.path}/c.pem',
      ]);
      expect(lauf.exitCode, 0, reason: '${lauf.stderr}');
      final AppSettings e = await mitOrdner();
      await e.zertifikatImportieren(
        File('${ordner.path}/c.pem').readAsBytesSync(),
        schluessel: false,
      );
      await e.zertifikatImportieren(
        File('${ordner.path}/k.pem').readAsBytesSync(),
        schluessel: true,
      );

      await e.certSource.pruefen();
    }, skip: _hatOpenssl() ? false : 'openssl fehlt');
  });
}

bool _hatOpenssl() {
  try {
    return Process.runSync('openssl', <String>['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}
