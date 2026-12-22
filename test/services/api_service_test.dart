import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/api_service.dart';
import 'package:schlaf/services/fehler.dart';

import '../hilfen/test_server.dart';

Matcher fehler({
  Object? text,
  Object? status = anything,
  bool? netz,
  bool? nieGesendet,
}) {
  TypeMatcher<SchlafFehler> m = isA<SchlafFehler>();
  if (text != null) {
    m = m.having((SchlafFehler e) => e.text, 'text', text);
  }
  m = m.having((SchlafFehler e) => e.status, 'status', status);
  if (netz != null) {
    m = m.having((SchlafFehler e) => e.istNetzfehler, 'istNetzfehler', netz);
  }
  if (nieGesendet != null) {
    m = m.having((SchlafFehler e) => e.nieGesendet, 'nieGesendet', nieGesendet);
  }
  return throwsA(m);
}

void main() {
  late TestServer server;
  late ApiService api;

  setUp(() async {
    server = await TestServer.starten();
    api = ApiService.fuerTests(basisUrl: server.adresse, apiKey: 'test-key');
  });

  tearDown(() async {
    api.dispose();
    await server.beenden();
  });

  group('Aufrufe', () {
    test('status: GET mit Schlüssel im Kopf', () async {
      server.antworten = (_) => const Antwort.json(
        '{"laeuft": false, "eintrag": null, "wach_seit": "2026-12-02T06:40:00+01:00", '
        '"heute": {"minuten": 580, "tag_minuten": 125, "schlaefchen": 2}}',
      );

      final Status status = await api.status();

      expect(status.laeuft, isFalse);
      expect(status.wachSeit, DateTime.utc(2026, 12, 2, 5, 40));
      expect(status.heute.minuten, 580);

      final Anfrage a = server.letzte;
      expect(a.methode, 'GET');
      expect(a.uri.path, '/schlaf-tracker/api.php');
      expect(a.uri.queryParameters, <String, String>{'action': 'status'});
      expect(a.kopf['x-api-key'], 'test-key');
      expect(a.kopf['accept'], 'application/json');
      expect(a.koerper, isEmpty);
    });

    test('last', () async {
      server.antworten = (_) =>
          Antwort.json('{"eintrag": ${eintragJson(id: 5)}}');
      expect((await api.letzter())!.id, 5);
      expect(server.letzte.methode, 'GET');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'last',
      });

      server.antworten = (_) => const Antwort.json('{"eintrag": null}');
      expect(await api.letzter(), isNull);
    });

    test('list: limit und vor', () async {
      server.antworten = (_) => Antwort.json(
        '{"eintraege": [${eintragJson(id: 9)}, ${eintragJson(id: 8)}], "weitere": true}',
      );

      final Liste liste = await api.liste();
      expect(liste.eintraege.map((Eintrag e) => e.id), <int>[9, 8]);
      expect(liste.weitere, isTrue);
      expect(server.letzte.methode, 'GET');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'list',
        'limit': '30',
      });

      await api.liste(limit: 50, vor: 8);
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'list',
        'limit': '50',
        'vor': '8',
      });
    });

    test('start ohne Uhrzeit: POST mit leerem Körper', () async {
      server.antworten = (_) => Antwort.json(
        '{"ok": true, "eintrag": ${eintragJson(id: 13, ende: null, dauer: 0)}}',
      );

      final Eintrag e = await api.start();

      expect(e.id, 13);
      expect(e.laeuft, isTrue);
      final Anfrage a = server.letzte;
      expect(a.methode, 'POST');
      expect(a.uri.queryParameters, <String, String>{'action': 'start'});
      expect(a.koerper, isEmpty);
      expect(a.kopf['x-api-key'], 'test-key');
    });

    test('start mit Uhrzeit: Beginn als ISO 8601 in UTC', () async {
      server.antworten = (_) => Antwort.json(
        '{"ok": true, "eintrag": ${eintragJson(id: 13, ende: null)}}',
      );

      await api.start(beginn: DateTime.utc(2026, 12, 1, 19, 5, 42));

      final Anfrage a = server.letzte;
      expect(a.methode, 'POST');
      expect(a.kopf['content-type'], startsWith('application/json'));
      expect(a.json, <String, dynamic>{'beginn': '2026-12-01T19:05:00Z'});
    });

    test('stop ohne und mit Uhrzeit', () async {
      server.antworten = (_) =>
          Antwort.json('{"ok": true, "eintrag": ${eintragJson()}}');

      final Eintrag e = await api.stop();
      expect(e.dauerMinuten, 635);
      expect(server.letzte.methode, 'POST');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'stop',
      });
      expect(server.letzte.koerper, isEmpty);

      await api.stop(ende: DateTime.utc(2026, 12, 2, 5, 40));
      expect(server.letzte.json, <String, dynamic>{
        'ende': '2026-12-02T05:40:00Z',
      });
    });

    test('unterbrechung am laufenden Schlaf und an einem Eintrag', () async {
      server.antworten = (_) => Antwort.json(
        '{"ok": true, "eintrag": ${eintragJson(ende: null, stillen: 1)}}',
      );

      final Eintrag e = await api.unterbrechung(Grund.stillen, 1);
      expect(e.unterbrStillen, 1);
      expect(server.letzte.methode, 'POST');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'unterbrechung',
      });
      expect(server.letzte.json, <String, dynamic>{
        'grund': 'stillen',
        'schritt': 1,
      });

      await api.unterbrechung(Grund.sonstiges, -1, id: 12);
      expect(server.letzte.json, <String, dynamic>{
        'grund': 'sonstiges',
        'schritt': -1,
        'id': 12,
      });
    });

    test('add', () async {
      server.antworten = (_) => Antwort.json(
        '{"ok": true, "eintrag": ${eintragJson(stillen: 3, windel: 1, notiz: 'unruhig')}}',
      );

      final Eintrag e = await api.add(
        EintragEingabe(
          beginn: DateTime.utc(2026, 12, 1, 19, 5),
          ende: DateTime.utc(2026, 12, 2, 5, 40),
          unterbrStillen: 3,
          unterbrWindel: 1,
          notiz: 'unruhig',
        ),
      );

      expect(e.notiz, 'unruhig');
      expect(server.letzte.methode, 'POST');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'add',
      });
      expect(server.letzte.json, <String, dynamic>{
        'beginn': '2026-12-01T19:05:00Z',
        'ende': '2026-12-02T05:40:00Z',
        'unterbr_stillen': 3,
        'unterbr_windel': 1,
        'notiz': 'unruhig',
      });
    });

    test('update: nur genannte Felder', () async {
      server.antworten = (_) =>
          Antwort.json('{"ok": true, "eintrag": ${eintragJson(windel: 2)}}');

      await api.update(12, const EintragAenderung(unterbrWindel: 2));

      expect(server.letzte.methode, 'POST');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'update',
      });
      expect(server.letzte.json, <String, dynamic>{
        'id': 12,
        'unterbr_windel': 2,
      });
    });

    test('update: „ende: null“ steht ausdrücklich im Körper', () async {
      server.antworten = (_) =>
          Antwort.json('{"ok": true, "eintrag": ${eintragJson(ende: null)}}');

      final Eintrag e = await api.update(
        12,
        const EintragAenderung.wiederOeffnen(),
      );

      expect(e.laeuft, isTrue);
      expect(server.letzte.koerper, '{"id":12,"ende":null}');
    });

    test('delete', () async {
      server.antworten = (_) =>
          const Antwort.json('{"ok": true, "removed": 12}');

      await api.delete(12);

      expect(server.letzte.methode, 'POST');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'delete',
      });
      expect(server.letzte.json, <String, dynamic>{'id': 12});
    });

    test('verlauf: liefert das rohe JSON des Servers', () async {
      const String roh =
          '{"version": 1, "app": "schlaf", "zeitraum": "30t", "achse": [], '
          '"zusammenfassung": [{"name": "Ø Schlaf pro Tag", "wert": 13.4, "einheit": "Std."}], '
          '"diagramme": []}';
      server.antworten = (_) => const Antwort.json(roh);

      expect(await api.verlauf('30t'), roh);
      expect(server.letzte.methode, 'GET');
      expect(server.letzte.uri.queryParameters, <String, String>{
        'action': 'verlauf',
        'zeitraum': '30t',
      });
    });
  });

  group('Anmeldung', () {
    test('ohne Schlüssel wird kein X-API-Key gesendet', () async {
      final ApiService ohne = ApiService.fuerTests(basisUrl: server.adresse);
      addTearDown(ohne.dispose);

      await ohne.liste();

      expect(server.letzte.kopf.containsKey('x-api-key'), isFalse);
      expect(server.letzte.kopf.containsKey('cf-access-client-id'), isFalse);
    });

    test('Cloudflare Access: beide Kopfzeilen, Schlüssel dazu', () async {
      final ApiService cf = ApiService.fuerTests(
        basisUrl: server.adresse,
        apiKey: ' test-key ',
        cfClientId: 'kennung.access',
        cfClientSecret: 'geheim',
      );
      addTearDown(cf.dispose);

      await cf.liste();

      expect(server.letzte.kopf['cf-access-client-id'], 'kennung.access');
      expect(server.letzte.kopf['cf-access-client-secret'], 'geheim');
      expect(server.letzte.kopf['x-api-key'], 'test-key');
    });

    test('Cloudflare Access: nur vollständig', () async {
      final ApiService cf = ApiService.fuerTests(
        basisUrl: server.adresse,
        cfClientId: 'kennung.access',
      );
      addTearDown(cf.dispose);

      await cf.liste();

      expect(server.letzte.kopf.containsKey('cf-access-client-id'), isFalse);
    });
  });

  group('Fehler des Servers', () {
    test('400 mit Text des Servers', () async {
      server.antworten = (_) =>
          const Antwort.fehler(400, 'Das Ende muss nach dem Beginn liegen.');

      await expectLater(
        api.stop(ende: DateTime.utc(2026, 12, 1)),
        fehler(
          text: 'Das Ende muss nach dem Beginn liegen.',
          status: 400,
          netz: false,
        ),
      );
    });

    test(
      '401 „Unauthorized“ wird deutsch erklärt statt wörtlich gezeigt',
      () async {
        server.antworten = (_) => const Antwort.fehler(401, 'Unauthorized');

        await expectLater(
          api.status(),
          throwsA(
            isA<SchlafFehler>()
                .having((SchlafFehler e) => e.status, 'status', 401)
                .having(
                  (SchlafFehler e) => e.text,
                  'text',
                  allOf(
                    contains('Die Anmeldung wurde abgelehnt'),
                    contains('Einstellungen'),
                    isNot(contains('Unauthorized')),
                  ),
                ),
          ),
        );
      },
    );

    test(
      '401 mit eigenem Text des Servers: Erklärung und Servertext',
      () async {
        server.antworten = (_) => const Antwort.fehler(401, 'Nicht angemeldet');

        await expectLater(
          api.status(),
          throwsA(
            isA<SchlafFehler>()
                .having((SchlafFehler e) => e.status, 'status', 401)
                .having(
                  (SchlafFehler e) => e.text,
                  'text',
                  allOf(
                    contains('Die Anmeldung wurde abgelehnt'),
                    contains('Nicht angemeldet'),
                  ),
                )
                .having(
                  (SchlafFehler e) => e.anmeldungNoetig,
                  'anmeldungNoetig',
                  isTrue,
                )
                .having(
                  (SchlafFehler e) => e.istAblehnung,
                  'istAblehnung',
                  false,
                ),
          ),
        );
      },
    );

    test('401 ohne JSON bekommt einen eigenen Text', () async {
      server.antworten = (_) => const Antwort(401, '');

      await expectLater(
        api.status(),
        fehler(text: contains('Einstellungen'), status: 401),
      );
    });

    test('404 mit Text des Servers', () async {
      server.antworten = (_) =>
          const Antwort.fehler(404, 'Diesen Eintrag gibt es nicht (mehr).');

      await expectLater(
        api.delete(99),
        throwsA(
          isA<SchlafFehler>()
              .having((SchlafFehler e) => e.status, 'status', 404)
              .having(
                (SchlafFehler e) => e.text,
                'text',
                'Diesen Eintrag gibt es nicht (mehr).',
              )
              .having((SchlafFehler e) => e.istAblehnung, 'istAblehnung', true),
        ),
      );
    });

    test('409 mit Text des Servers (Umlaute bleiben heil)', () async {
      server.antworten = (_) =>
          const Antwort.fehler(409, 'Es läuft bereits ein Schlaf.');

      await expectLater(
        api.start(),
        throwsA(
          isA<SchlafFehler>()
              .having((SchlafFehler e) => e.status, 'status', 409)
              .having(
                (SchlafFehler e) => e.text,
                'text',
                'Es läuft bereits ein Schlaf.',
              )
              .having((SchlafFehler e) => e.istKonflikt, 'istKonflikt', true),
        ),
      );
    });

    test('500 mit Text des Servers', () async {
      server.antworten = (_) => const Antwort.fehler(500, 'Interner Fehler');

      await expectLater(
        api.status(),
        fehler(text: 'Interner Fehler', status: 500, netz: false),
      );
    });

    test('Fehlercode ohne lesbaren Körper', () async {
      server.antworten = (_) => const Antwort(
        502,
        '<html>Bad Gateway</html>',
        inhaltstyp: 'text/html',
      );

      await expectLater(
        api.status(),
        fehler(text: contains('502'), status: 502),
      );
    });

    test('Antwort ohne JSON (vorgeschaltete Seite)', () async {
      server.antworten = (_) => const Antwort(
        200,
        '<html><body>Bitte anmelden</body></html>',
        inhaltstyp: 'text/html',
      );

      await expectLater(
        api.status(),
        fehler(text: contains('kein JSON'), status: 200, netz: false),
      );
      await expectLater(
        api.verlauf('7t'),
        fehler(text: contains('kein JSON'), status: 200),
      );
    });

    test('JSON, aber kein brauchbarer Eintrag', () async {
      server.antworten = (_) => const Antwort.json('{"ok": true}');

      await expectLater(
        api.start(),
        fehler(text: contains('nicht lesbar'), status: 200, netz: false),
      );
    });

    test('Weiterleitung zur Cloudflare-Anmeldung', () async {
      server.antworten = (_) => const Antwort(
        302,
        '',
        kopf: <String, String>{
          'location':
              'https://beispiel.cloudflareaccess.com/cdn-cgi/access/login',
        },
      );

      await expectLater(
        api.status(),
        throwsA(
          isA<SchlafFehler>()
              .having(
                (SchlafFehler e) => e.text,
                'text',
                contains('Cloudflare Access'),
              )
              .having(
                (SchlafFehler e) => e.anmeldungNoetig,
                'anmeldungNoetig',
                isTrue,
              ),
        ),
      );
      // Der Weiterleitung wird nicht gefolgt.
      expect(server.anfragen, hasLength(1));
    });

    test('403 von Cloudflare Access', () async {
      server.antworten = (_) => const Antwort(
        403,
        '<html>Forbidden</html>',
        kopf: <String, String>{'cf-ray': 'abc-FRA'},
        inhaltstyp: 'text/html',
      );

      await expectLater(
        api.status(),
        throwsA(
          isA<SchlafFehler>()
              .having((SchlafFehler e) => e.status, 'status', 403)
              .having(
                (SchlafFehler e) => e.anmeldungNoetig,
                'anmeldungNoetig',
                isTrue,
              ),
        ),
      );
    });
  });

  group('Netzfehler', () {
    test('niemand hört zu: nachweislich nicht gesendet', () async {
      final int port = server.port;
      await server.beenden();
      final ApiService tot = ApiService.fuerTests(
        basisUrl: 'http://127.0.0.1:$port/schlaf-tracker/api.php',
      );
      addTearDown(tot.dispose);

      await expectLater(
        tot.start(),
        fehler(status: isNull, netz: true, nieGesendet: true),
      );
      await expectLater(
        tot.status(),
        fehler(status: isNull, netz: true, nieGesendet: true),
      );
    });

    test('Verbindung reißt nach dem Senden ab: Ausgang unklar', () async {
      server.antworten = (_) => null;

      await expectLater(
        api.start(),
        fehler(status: isNull, netz: true, nieGesendet: false),
      );
      expect(server.anfragen, hasLength(1));
    });

    test('Server antwortet nicht rechtzeitig: Ausgang unklar', () async {
      server.antworten = (_) async {
        await Future<void>.delayed(const Duration(seconds: 2));
        return const Antwort.json('{}');
      };
      final ApiService ungeduldig = ApiService.fuerTests(
        basisUrl: server.adresse,
        wartezeit: const Duration(milliseconds: 200),
      );
      addTearDown(ungeduldig.dispose);

      await expectLater(
        ungeduldig.stop(),
        fehler(status: isNull, netz: true, nieGesendet: false),
      );
    });
  });

  group('Adresse', () {
    test('ohne Adresse', () async {
      final ApiService leer = ApiService(basisUrl: '  ');
      addTearDown(leer.dispose);

      await expectLater(
        leer.status(),
        throwsA(
          isA<SchlafFehler>()
              .having((SchlafFehler e) => e.status, 'status', isNull)
              .having((SchlafFehler e) => e.istNetzfehler, 'netz', isFalse)
              .having(
                (SchlafFehler e) => e.anmeldungNoetig,
                'anmeldungNoetig',
                isTrue,
              ),
        ),
      );
    });

    test('nur https: http wird außerhalb der Tests abgelehnt', () async {
      final ApiService unsicher = ApiService(basisUrl: server.adresse);
      addTearDown(unsicher.dispose);

      await expectLater(
        unsicher.status(),
        fehler(text: contains('https'), status: isNull, netz: false),
      );
      expect(server.anfragen, isEmpty);
    });

    test('Unsinn als Adresse', () async {
      final ApiService unsinn = ApiService(basisUrl: 'https:///api.php');
      addTearDown(unsinn.dispose);
      await expectLater(unsinn.status(), fehler(status: isNull, netz: false));
    });

    test('eigene Abfrageteile der Adresse bleiben erhalten', () async {
      final ApiService mit = ApiService.fuerTests(
        basisUrl: '${server.adresse}?familie=test',
      );
      addTearDown(mit.dispose);

      await mit.liste();

      expect(server.letzte.uri.queryParameters, <String, String>{
        'familie': 'test',
        'action': 'list',
        'limit': '30',
      });
    });
  });

  group('mTLS mit Client-Zertifikat', () {
    final bool hatOpenssl = _hatOpenssl();
    late Directory ordner;
    late _MtlsServer sicher;

    setUp(() async {
      if (!hatOpenssl) return;
      ordner = await Directory.systemTemp.createTemp('schlaf-mtls-');
      _zertifikateErzeugen(ordner);
      sicher = await _MtlsServer.starten(ordner);
    });

    tearDown(() async {
      if (!hatOpenssl) return;
      await sicher.beenden();
      await ordner.delete(recursive: true);
    });

    CertSource quelle(String unterordner) => CertSource(
      ordner: () async => Directory('${ordner.path}/$unterordner'),
      vertrauteWurzeln: File('${ordner.path}/ca.crt').readAsBytesSync(),
    );

    test('mit Zertifikat klappt der Aufruf', () async {
      final ApiService mtls = ApiService(
        basisUrl: sicher.adresse,
        certSource: quelle('geraet'),
      );
      addTearDown(mtls.dispose);

      final Status status = await mtls.status();

      expect(status.laeuft, isFalse);
      expect(status.heute.minuten, 42);
      expect(sicher.anfragen, hasLength(1));
      expect(
        sicher.anfragen.single,
        startsWith('GET /schlaf-tracker/api.php?action=status '),
      );
      expect(
        sicher.anfragen.single.toLowerCase(),
        isNot(contains('x-api-key')),
      );
      expect(sicher.geraete.single, contains('Testgeraet'));
    }, skip: hatOpenssl ? false : 'openssl fehlt');

    test('mit Zertifikat und zusätzlichem Schlüssel', () async {
      final ApiService mtls = ApiService(
        basisUrl: sicher.adresse,
        apiKey: 'test-key',
        certSource: quelle('geraet'),
      );
      addTearDown(mtls.dispose);

      await mtls.status();

      expect(
        sicher.anfragen.single.toLowerCase(),
        contains('x-api-key: test-key'),
      );
    }, skip: hatOpenssl ? false : 'openssl fehlt');

    test('ohne Zertifikat lehnt der Server ab', () async {
      final SecurityContext nurVertrauen = SecurityContext(
        withTrustedRoots: false,
      )..setTrustedCertificates('${ordner.path}/ca.crt');
      final ApiService ohne = ApiService.fuerTests(
        basisUrl: sicher.adresse,
        kontext: nurVertrauen,
      );
      addTearDown(ohne.dispose);

      await expectLater(ohne.status(), fehler(status: isNull, netz: true));
      expect(sicher.anfragen, isEmpty);
    }, skip: hatOpenssl ? false : 'openssl fehlt');

    test('mit fremdem Zertifikat lehnt der Server ab', () async {
      final ApiService fremd = ApiService(
        basisUrl: sicher.adresse,
        certSource: quelle('fremd'),
      );
      addTearDown(fremd.dispose);

      await expectLater(fremd.status(), fehler(status: isNull, netz: true));
      expect(sicher.anfragen, isEmpty);
    }, skip: hatOpenssl ? false : 'openssl fehlt');

    test(
      'Zertifikat nicht hinterlegt: verständlicher Fehler, kein Aufruf',
      () async {
        final ApiService leer = ApiService(
          basisUrl: sicher.adresse,
          certSource: quelle('leer'),
        );
        addTearDown(leer.dispose);

        await expectLater(
          leer.status(),
          throwsA(
            isA<SchlafFehler>()
                .having(
                  (SchlafFehler e) => e.text,
                  'text',
                  contains('Zertifikat'),
                )
                .having((SchlafFehler e) => e.istNetzfehler, 'netz', isFalse)
                .having(
                  (SchlafFehler e) => e.anmeldungNoetig,
                  'anmeldungNoetig',
                  isTrue,
                ),
          ),
        );
        expect(sicher.anfragen, isEmpty);
      },
      skip: hatOpenssl ? false : 'openssl fehlt',
    );
  });
}

/// Server auf 127.0.0.1, der beim TLS-Handschlag ein Client-Zertifikat der
/// Test-CA verlangt. `HttpServer.bindSecure` kann es nur erbitten, deshalb
/// spricht dieser Server das bisschen HTTP selbst.
class _MtlsServer {
  _MtlsServer._(this._socket);

  final SecureServerSocket _socket;

  /// Kopf jeder Anfrage, die den Handschlag überstanden hat.
  final List<String> anfragen = <String>[];

  /// Inhaber der vorgelegten Client-Zertifikate.
  final List<String> geraete = <String>[];

  static const String _status =
      '{"laeuft": false, "eintrag": null, "wach_seit": null, '
      '"heute": {"minuten": 42, "tag_minuten": 0, "schlaefchen": 0}}';

  static Future<_MtlsServer> starten(Directory ordner) async {
    final SecurityContext kontext = SecurityContext(withTrustedRoots: false)
      ..useCertificateChain('${ordner.path}/server.crt')
      ..usePrivateKey('${ordner.path}/server.key')
      ..setTrustedCertificates('${ordner.path}/ca.crt')
      ..setClientAuthorities('${ordner.path}/ca.crt');
    final _MtlsServer server = _MtlsServer._(
      await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        kontext,
        requireClientCertificate: true,
      ),
    );
    // Ein abgelehnter Handschlag kommt hier als Fehler an und zählt nicht.
    server._socket.listen(server._bedienen, onError: (Object _) {});
    return server;
  }

  String get adresse =>
      'https://127.0.0.1:${_socket.port}/schlaf-tracker/api.php';

  void _bedienen(SecureSocket socket) {
    final StringBuffer kopf = StringBuffer();
    bool beantwortet = false;
    socket.listen(
      (List<int> daten) {
        kopf.write(String.fromCharCodes(daten));
        if (beantwortet || !kopf.toString().contains('\r\n\r\n')) return;
        beantwortet = true;
        anfragen.add(kopf.toString());
        geraete.add(socket.peerCertificate?.subject ?? '');
        socket.write(
          'HTTP/1.1 200 OK\r\n'
          'Content-Type: application/json; charset=utf-8\r\n'
          'Content-Length: ${_status.length}\r\n'
          'Connection: close\r\n\r\n'
          '$_status',
        );
        socket.close();
      },
      onError: (Object _) => socket.destroy(),
      cancelOnError: true,
    );
  }

  Future<void> beenden() => _socket.close();
}

bool _hatOpenssl() {
  try {
    return Process.runSync('openssl', <String>['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void _openssl(Directory ordner, List<String> argumente) {
  final ProcessResult lauf = Process.runSync(
    'openssl',
    argumente,
    workingDirectory: ordner.path,
  );
  if (lauf.exitCode != 0) {
    fail('openssl ${argumente.join(' ')}: ${lauf.stderr}');
  }
}

/// Erzeugt zur Laufzeit eine Test-CA, ein Server-Zertifikat für 127.0.0.1,
/// ein Client-Zertifikat (`geraet/`) und ein Client-Zertifikat einer fremden
/// CA (`fremd/`). Nichts davon liegt im Repo.
void _zertifikateErzeugen(Directory ordner) {
  const List<String> schluessel = <String>[
    '-newkey',
    'ec',
    '-pkeyopt',
    'ec_paramgen_curve:prime256v1',
    '-nodes',
  ];
  for (final String name in <String>['geraet', 'fremd', 'leer']) {
    Directory('${ordner.path}/$name').createSync();
  }
  File('${ordner.path}/server.ext').writeAsStringSync(
    'subjectAltName=IP:127.0.0.1\nextendedKeyUsage=serverAuth\n',
  );
  File('${ordner.path}/client.ext')
      .writeAsStringSync('extendedKeyUsage=clientAuth\n');

  void ca(String name) => _openssl(ordner, <String>[
    'req', '-x509', ...schluessel, //
    '-keyout', '$name.key', '-out', '$name.crt',
    '-subj', '/CN=Test-CA $name', '-days', '2',
  ]);
  void ausstellen(String ca, String pfad, String cn, String ext) {
    _openssl(ordner, <String>[
      'req', ...schluessel, //
      '-keyout', '$pfad.key', '-out', '$pfad.csr', '-subj', '/CN=$cn',
    ]);
    _openssl(ordner, <String>[
      'x509', '-req', '-in', '$pfad.csr', '-CA', '$ca.crt', '-CAkey', '$ca.key',
      '-CAcreateserial', '-out', '$pfad.crt', '-days', '2', '-extfile', ext, //
    ]);
  }

  ca('ca');
  ca('fremde-ca');
  ausstellen('ca', 'server', '127.0.0.1', 'server.ext');
  ausstellen('ca', 'geraet/client', 'Testgeraet', 'client.ext');
  ausstellen('fremde-ca', 'fremd/client', 'Fremdes Geraet', 'client.ext');
}
