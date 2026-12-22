import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Eine Anfrage, wie sie beim nachgestellten Server ankam.
class Anfrage {
  Anfrage({
    required this.methode,
    required this.uri,
    required this.kopf,
    required this.koerper,
  });

  final String methode;
  final Uri uri;
  final Map<String, String> kopf;
  final String koerper;

  String get aktion => uri.queryParameters['action'] ?? '';

  Object? get json => koerper.isEmpty ? null : jsonDecode(koerper);
}

/// Was der nachgestellte Server antworten soll.
class Antwort {
  const Antwort(
    this.status,
    this.koerper, {
    this.kopf = const <String, String>{},
    this.inhaltstyp = 'application/json; charset=utf-8',
  });

  const Antwort.json(String koerper) : this(200, koerper);

  const Antwort.fehler(int status, String text)
    : this(status, '{"error": "$text"}');

  final int status;
  final String koerper;
  final Map<String, String> kopf;
  final String inhaltstyp;
}

/// Kleiner Server auf 127.0.0.1 für die Tests der API-Schicht. Er merkt sich
/// jede Anfrage und antwortet, was [antworten] liefert.
class TestServer {
  TestServer._(this._server);

  final HttpServer _server;
  final List<Anfrage> anfragen = <Anfrage>[];

  /// Antwort je Anfrage. `null` heißt: Verbindung ohne Antwort kappen.
  FutureOr<Antwort?> Function(Anfrage anfrage) antworten = (Anfrage _) =>
      const Antwort.json('{}');

  static Future<TestServer> starten({HttpServer? server}) async {
    final TestServer test = TestServer._(
      server ?? await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    test._server.listen(test._bedienen);
    return test;
  }

  int get port => _server.port;

  /// Adresse der nachgestellten `api.php`.
  String get adresse => 'http://127.0.0.1:$port/schlaf-tracker/api.php';

  String get adresseHttps => 'https://127.0.0.1:$port/schlaf-tracker/api.php';

  Anfrage get letzte => anfragen.last;

  Future<void> _bedienen(HttpRequest request) async {
    final String koerper = await utf8.decoder.bind(request).join();
    final Map<String, String> kopf = <String, String>{};
    request.headers.forEach((String name, List<String> werte) {
      kopf[name.toLowerCase()] = werte.join(', ');
    });
    final Anfrage anfrage = Anfrage(
      methode: request.method,
      uri: request.uri,
      kopf: kopf,
      koerper: koerper,
    );
    anfragen.add(anfrage);
    final Antwort? antwort = await antworten(anfrage);
    if (antwort == null) {
      // Verbindung kappen, ohne zu antworten.
      final Socket socket = await request.response.detachSocket(
        writeHeaders: false,
      );
      socket.destroy();
      return;
    }
    request.response.statusCode = antwort.status;
    request.response.headers.set(
      HttpHeaders.contentTypeHeader,
      antwort.inhaltstyp,
    );
    antwort.kopf.forEach(request.response.headers.set);
    request.response.add(utf8.encode(antwort.koerper));
    await request.response.close();
  }

  Future<void> beenden() => _server.close(force: true);
}

/// Ein Eintrag in der Form des Servers (erfundene Werte).
String eintragJson({
  int id = 12,
  String beginn = '2026-12-01T20:05:00+01:00',
  String? ende = '2026-12-02T06:40:00+01:00',
  int dauer = 635,
  String art = 'nacht',
  int stillen = 0,
  int windel = 0,
  int sonstiges = 0,
  bool ueberfaellig = false,
  String? notiz,
}) => jsonEncode(<String, dynamic>{
  'id': id,
  'beginn': beginn,
  'ende': ende,
  'laeuft': ende == null,
  'ueberfaellig': ueberfaellig,
  'dauer_minuten': dauer,
  'art': art,
  'unterbr_stillen': stillen,
  'unterbr_windel': windel,
  'unterbr_sonstiges': sonstiges,
  'unterbrechungen': stillen + windel + sonstiges,
  'notiz': notiz,
});
