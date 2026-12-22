import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/eintrag.dart';
import '../util/berlin_zeit.dart';
import 'cert_source.dart';
import 'fehler.dart';
import 'schlaf_service.dart';

export 'cert_source.dart' show CertSource;

/// Anbindung an die `api.php` des Schläfchen-Trackers.
///
/// Anmeldung je nach Einstellung: `X-API-Key`, Client-Zertifikat (mTLS, über
/// [CertSource]) oder die beiden Kopfzeilen von Cloudflare Access; der
/// Schlüssel darf mit den beiden anderen kombiniert werden. Die Adresse kommt
/// immer aus den Einstellungen und muss mit `https://` beginnen.
class ApiService implements SchlafService {
  ApiService({
    required this.basisUrl,
    this.apiKey,
    this.certSource,
    this.cfClientId,
    this.cfClientSecret,
    this.wartezeit = const Duration(seconds: 20),
  }) : _httpErlaubt = false,
       _kontext = null;

  /// Nur für Tests: erlaubt `http://` (eigener Server auf 127.0.0.1) und
  /// einen eigenen [SecurityContext].
  @visibleForTesting
  ApiService.fuerTests({
    required this.basisUrl,
    this.apiKey,
    this.certSource,
    this.cfClientId,
    this.cfClientSecret,
    this.wartezeit = const Duration(seconds: 20),
    this._kontext,
  }) : _httpErlaubt = true;

  /// Vollständige Adresse der `api.php`.
  final String basisUrl;

  /// Leer oder `null`: Es wird kein `X-API-Key` gesendet.
  final String? apiKey;

  /// Gesetzt bei der Anmeldeart mTLS.
  final CertSource? certSource;

  final String? cfClientId;
  final String? cfClientSecret;
  final Duration wartezeit;

  final bool _httpErlaubt;
  final SecurityContext? _kontext;
  HttpClient? _client;

  // ── Aufrufe ────────────────────────────────────────────────────────────────

  @override
  Future<Status> status() async =>
      _lesen(await _senden('GET', 'status'), Status.fromJson);

  /// Der neueste Eintrag (`action=last`) oder `null`.
  Future<Eintrag?> letzter() async =>
      _lesen(await _senden('GET', 'last'), letzterAusAntwort);

  @override
  Future<Liste> liste({int limit = 30, int? vor}) async => _lesen(
    await _senden(
      'GET',
      'list',
      abfrage: <String, String>{'limit': '$limit', 'vor': ?vor?.toString()},
    ),
    Liste.fromJson,
  );

  @override
  Future<Eintrag> start({DateTime? beginn}) => _schreiben(
    'start',
    beginn == null ? null : <String, dynamic>{'beginn': utcIso(beginn)},
  );

  @override
  Future<Eintrag> stop({DateTime? ende}) => _schreiben(
    'stop',
    ende == null ? null : <String, dynamic>{'ende': utcIso(ende)},
  );

  @override
  Future<Eintrag> unterbrechung(Grund grund, int schritt, {int? id}) =>
      _schreiben('unterbrechung', <String, dynamic>{
        'grund': grund.schluessel,
        'schritt': schritt,
        'id': ?id,
      });

  @override
  Future<Eintrag> add(EintragEingabe eingabe) =>
      _schreiben('add', eingabe.toJson());

  @override
  Future<Eintrag> update(int id, EintragAenderung aenderung) =>
      _schreiben('update', aenderung.toJson(id));

  @override
  Future<void> delete(int id) async {
    await _senden('POST', 'delete', koerper: <String, dynamic>{'id': id});
  }

  @override
  Future<String> verlauf(String zeitraum) async => (await _senden(
    'GET',
    'verlauf',
    abfrage: <String, String>{'zeitraum': zeitraum},
  )).text;

  @override
  void dispose() {
    _client?.close(force: true);
    _client = null;
  }

  Future<Eintrag> _schreiben(
    String aktion,
    Map<String, dynamic>? koerper,
  ) async => _lesen(
    await _senden('POST', aktion, koerper: koerper),
    eintragAusAntwort,
  );

  T _lesen<T>(_Antwort antwort, T Function(Map<String, dynamic> json) lesen) {
    try {
      return lesen(antwort.json);
    } on FormatException {
      throw SchlafFehler(
        'Die Antwort des Servers ist nicht lesbar.',
        antwort.status,
      );
    }
  }

  // ── Transport ──────────────────────────────────────────────────────────────

  Uri _adresse(String aktion, Map<String, String> abfrage) {
    final String roh = basisUrl.trim();
    if (roh.isEmpty) {
      throw const SchlafFehler.einstellung(
        'Die Adresse des Servers fehlt. Bitte in den Einstellungen eintragen.',
      );
    }
    final Uri? uri = Uri.tryParse(roh);
    final bool schemaPasst =
        uri != null &&
        (uri.scheme == 'https' || (_httpErlaubt && uri.scheme == 'http'));
    if (uri == null || !schemaPasst || uri.host.isEmpty) {
      throw const SchlafFehler.einstellung(
        'Die Adresse des Servers ist ungültig. Erwartet wird die vollständige '
        'Adresse der api.php, beginnend mit https://',
      );
    }
    return uri.replace(
      queryParameters: <String, String>{
        ...uri.queryParameters,
        'action': aktion,
        ...abfrage,
      },
    );
  }

  Future<HttpClient> _httpClient() async {
    final HttpClient? bekannt = _client;
    if (bekannt != null) return bekannt;
    final SecurityContext? kontext =
        await certSource?.securityContext() ?? _kontext;
    final HttpClient client = kontext == null
        ? HttpClient()
        : HttpClient(context: kontext);
    client.connectionTimeout = wartezeit;
    return _client = client;
  }

  Map<String, String> _kopf() {
    final String schluessel = (apiKey ?? '').trim();
    final String cfId = (cfClientId ?? '').trim();
    final String cfSecret = (cfClientSecret ?? '').trim();
    return <String, String>{
      'Accept': 'application/json',
      if (schluessel.isNotEmpty) 'X-API-Key': schluessel,
      if (cfId.isNotEmpty && cfSecret.isNotEmpty) ...<String, String>{
        'CF-Access-Client-Id': cfId,
        'CF-Access-Client-Secret': cfSecret,
      },
    };
  }

  Future<_Antwort> _senden(
    String methode,
    String aktion, {
    Map<String, String> abfrage = const <String, String>{},
    Map<String, dynamic>? koerper,
  }) async {
    final Uri uri = _adresse(aktion, abfrage);
    final HttpClient client = await _httpClient();

    // Bis hierher und beim Verbindungsaufbau hat der Server nichts gesehen.
    final HttpClientRequest anfrage;
    try {
      anfrage = await client.openUrl(methode, uri).timeout(wartezeit);
    } on TimeoutException {
      throw SchlafFehler.netz(
        'Der Server ${uri.host} antwortet nicht.',
        nieGesendet: true,
      );
    } on TlsException {
      throw SchlafFehler.netz(
        'Die sichere Verbindung zu ${uri.host} kam nicht zustande. '
        'Bitte Adresse und Zertifikat prüfen.',
        nieGesendet: true,
      );
    } on IOException {
      throw SchlafFehler.netz(
        'Keine Verbindung zu ${uri.host}.',
        nieGesendet: true,
      );
    }

    // Weiterleitungen selbst auswerten: Sonst landet die Anmeldeseite von
    // Cloudflare Access als HTML im JSON-Leser.
    anfrage.followRedirects = false;
    _kopf().forEach(anfrage.headers.set);

    // Ab dem Absenden ist offen, ob der Server die Anfrage gesehen hat.
    final String unklar = methode == 'GET'
        ? ''
        : ' Ob die Eingabe angekommen ist, ist unklar.';
    final int status;
    final String text;
    final HttpHeaders kopf;
    try {
      if (koerper != null) {
        anfrage.headers.contentType = ContentType.json;
        anfrage.add(utf8.encode(jsonEncode(koerper)));
      }
      final HttpClientResponse antwort = await anfrage.close().timeout(
        wartezeit,
      );
      status = antwort.statusCode;
      kopf = antwort.headers;
      text = await utf8.decoder.bind(antwort).join().timeout(wartezeit);
    } on TimeoutException {
      anfrage.abort();
      throw SchlafFehler.netz(
        'Der Server hat nicht rechtzeitig geantwortet.$unklar',
      );
    } on TlsException {
      throw SchlafFehler.netz(
        'Die sichere Verbindung zu ${uri.host} wurde abgelehnt. '
        'Bitte Adresse und Zertifikat prüfen.',
      );
    } on IOException {
      throw SchlafFehler.netz('Die Verbindung wurde unterbrochen.$unklar');
    } on FormatException {
      throw const SchlafFehler(
        'Die Antwort des Servers ist nicht lesbar.',
        null,
      );
    }
    return _auswerten(status, kopf, text, uri);
  }

  _Antwort _auswerten(int status, HttpHeaders kopf, String text, Uri uri) {
    if (status >= 300 && status < 400) {
      final String ziel = kopf.value(HttpHeaders.locationHeader) ?? '';
      if (ziel.contains('cloudflareaccess.com')) {
        throw const SchlafFehler.einstellung(
          'Cloudflare Access verlangt eine Anmeldung. Bitte Client-ID und '
          'Client-Secret in den Einstellungen prüfen.',
        );
      }
      throw SchlafFehler('Der Server leitet weiter ($status).', status);
    }

    Map<String, dynamic>? json;
    try {
      final Object? roh = text.trim().isEmpty ? null : jsonDecode(text);
      if (roh is Map) json = roh.cast<String, dynamic>();
    } on FormatException {
      json = null;
    }
    final Object? fehlertext = json?['error'];
    final String? vomServer =
        fehlertext is String && fehlertext.trim().isNotEmpty
        ? fehlertext.trim()
        : null;

    if (status == 403 && kopf.value('cf-ray') != null && vomServer == null) {
      throw const SchlafFehler(
        'Cloudflare Access hat den Zugriff abgelehnt. Bitte Client-ID und '
        'Client-Secret in den Einstellungen prüfen.',
        403,
      );
    }
    if (status == 401 || status == 403) {
      // Der Server antwortet hier nur mit dem englischen Wort „Unauthorized“.
      // Die App erklärt deshalb selbst, was zu tun ist, und hängt einen
      // anderen Text des Servers an, wenn er einen mitschickt.
      const String erklaerung =
          'Bitte Schlüssel oder Zertifikat in den Einstellungen prüfen.';
      final bool nichtssagend =
          vomServer == null ||
          vomServer.toLowerCase() == 'unauthorized' ||
          vomServer.toLowerCase() == 'forbidden';
      throw SchlafFehler(
        nichtssagend
            ? 'Die Anmeldung wurde abgelehnt ($status). $erklaerung'
            : 'Die Anmeldung wurde abgelehnt ($status): $vomServer '
                  '$erklaerung',
        status,
      );
    }
    if (status >= 400) {
      throw SchlafFehler(
        vomServer ?? 'Der Server meldet einen Fehler ($status).',
        status,
      );
    }
    if (json == null) {
      // 200 ohne JSON ist typisch für eine vorgeschaltete Anmelde- oder Fehlerseite.
      throw SchlafFehler(
        'Die Antwort von ${uri.host} war kein JSON. Vermutlich steht vor der '
        'Schnittstelle eine Anmelde- oder Fehlerseite.',
        status,
      );
    }
    return _Antwort(status, text, json);
  }
}

class _Antwort {
  const _Antwort(this.status, this.text, this.json);

  final int status;
  final String text;
  final Map<String, dynamic> json;
}
