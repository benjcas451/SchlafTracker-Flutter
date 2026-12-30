import 'dart:convert';
import 'dart:io' show Platform;

import '../models/eintrag.dart';
import '../services/cert_source.dart';
import '../settings/app_settings.dart';
import '../settings/verbindung.dart';
import '../state/app_state.dart';

/// Gegenstück der Uhr-Apps (Wear OS und watchOS) in der Handy-App.
///
/// Die Uhr hat keine eigene Datenbank. Solange sie keine Server-Verbindung
/// übernommen hat, schickt sie jede Anfrage an das Handy; die Brücke führt
/// sie über [AppState] aus, also auf der dort eingestellten Betriebsart und
/// mit denselben Regeln wie ein Tipp in der App (Warteschlange, Rückgängig,
/// neu geladener Stand nach einem 409).
///
/// Protokoll (JSON, UTF-8), wie bei den Schwester-Apps:
///
/// * Anfrage: `{"action": "…", "arguments": {…}}`
/// * Antwort: `{"ok": true, "data": {…}}` oder
///   `{"ok": false, "error": "…", "data": {…}}`
///
/// Aufrufe ([aktionen]): `status`, `start`, `stop`, `unterbrechung`
/// (`grund`, `schritt`), `rueckgaengig` (`art`, `id`) und `verbindung`. Bis
/// auf `verbindung` antworten alle mit dem Stand ([_stand]); bei einem
/// Fehler steht der zuletzt bekannte Stand neben dem Fehlertext. Jeder
/// Aufruf darf zusätzlich `server` nennen ([_gleicheQuelle]).
class UhrBruecke {
  UhrBruecke(this.state, {this.ohneOberflaeche = false, String? geraet})
    : geraet = geraet ?? (Platform.isIOS ? 'iPhone' : 'Handy');

  /// Version des Protokolls; steht in jeder Antwort.
  static const int version = 1;

  static const String aktionStatus = 'status';
  static const String aktionStart = 'start';
  static const String aktionStop = 'stop';
  static const String aktionUnterbrechung = 'unterbrechung';
  static const String aktionRueckgaengig = 'rueckgaengig';
  static const String aktionVerbindung = 'verbindung';

  /// Alle Aufrufe, die die Brücke kennt.
  static const List<String> aktionen = <String>[
    aktionStatus,
    aktionStart,
    aktionStop,
    aktionUnterbrechung,
    aktionRueckgaengig,
    aktionVerbindung,
  ];

  final AppState state;

  /// Die App läuft ohne Oberfläche, nur für die Uhr. Meldungen und Fehler
  /// des Zustands holt dann niemand sonst ab; die Brücke räumt sie selbst weg.
  final bool ohneOberflaeche;

  /// So heißt das Gerät in Fehlertexten: „Handy“ oder „iPhone“.
  final String geraet;

  AppSettings get _einstellungen => state.einstellungen;

  /// Beantwortet eine Anfrage als JSON-Text. Wirft nie; auch Unlesbares
  /// bekommt eine Antwort mit `"ok": false`.
  Future<String> beantworteText(String anfrage) async {
    Object? roh;
    try {
      roh = jsonDecode(anfrage);
    } on FormatException {
      roh = null;
    }
    if (roh is! Map) {
      return jsonEncode(_fehler('Die Anfrage der Uhr ist nicht lesbar.'));
    }
    return jsonEncode(await beantworten(roh.cast<String, dynamic>()));
  }

  /// Beantwortet eine Anfrage. Wirft nie.
  Future<Map<String, dynamic>> beantworten(Map<String, dynamic> anfrage) async {
    final Object? aktion = anfrage['action'];
    final Object? roh = anfrage['arguments'];
    final Map<String, dynamic> argumente = roh is Map
        ? roh.cast<String, dynamic>()
        : const <String, dynamic>{};
    try {
      if (aktion != aktionVerbindung && !_gleicheQuelle(argumente['server'])) {
        return _fehler(
          'Das $geraet nutzt eine andere Verbindung als die Uhr. Bitte auf '
          'der Uhr die Verbindung neu übernehmen oder entfernen.',
        );
      }
      switch (aktion) {
        case aktionStatus:
          return await _mitStand(state.auffrischen);
        case aktionStart:
          return await _mitStand(state.schlaeftJetzt);
        case aktionStop:
          return await _mitStand(state.aufgewacht);
        case aktionUnterbrechung:
          return await _unterbrechung(argumente);
        case aktionRueckgaengig:
          return await _rueckgaengig(argumente);
        case aktionVerbindung:
          return _ok(await _verbindung());
        default:
          return _fehler(
            'Die App auf dem $geraet kennt diese Anfrage der Uhr noch nicht. '
            'Bitte beide Apps aktualisieren.',
          );
      }
    } on _Abbruch catch (abbruch) {
      return _fehler(abbruch.text);
    } on Object {
      // Die Dienste melden Fehler als Text; was hier ankommt, ist unerwartet.
      _aufraeumen();
      return _fehler(
        'Die App auf dem $geraet konnte die Anfrage nicht ausführen.',
        daten: _stand(null),
      );
    }
  }

  /// Eine Uhr mit übernommener Verbindung, die ausnahmsweise über das Handy
  /// geht, nennt die Adresse ihres Servers ([server]). Nutzt das Handy eine
  /// andere Datenquelle, soll der Tipp nicht dort landen.
  bool _gleicheQuelle(Object? server) {
    if (server is! String || server.trim().isEmpty) return true;
    return !_einstellungen.istLokal &&
        _einstellungen.basisUrl.trim() == server.trim();
  }

  // ── Aufrufe ────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _unterbrechung(
    Map<String, dynamic> argumente,
  ) async {
    final Grund? grund = Grund.ausSchluessel(_text(argumente['grund']));
    final int? schritt = _zahl(argumente['schritt']);
    if (grund == null || (schritt != 1 && schritt != -1)) {
      return _fehler('Die Anfrage der Uhr ist unvollständig.');
    }
    if (state.laufender == null) {
      // Der Stand der Uhr ist älter als der des Handys: neu laden und sagen.
      return _mitStand(
        () async => await state.auffrischen() ?? 'Es läuft kein Schlaf.',
      );
    }
    return _mitStand(() => state.zaehler(grund, schritt!));
  }

  Future<Map<String, dynamic>> _rueckgaengig(
    Map<String, dynamic> argumente,
  ) async {
    final RueckgaengigArt? art = switch (_text(argumente['art'])) {
      'start' => RueckgaengigArt.start,
      'stop' => RueckgaengigArt.stop,
      _ => null,
    };
    final int? id = _zahl(argumente['id']);
    if (art == null || id == null) {
      return _fehler('Die Anfrage der Uhr ist unvollständig.');
    }
    return _mitStand(() => state.zuruecknehmen(Rueckgaengig(art, id)));
  }

  /// Die Verbindung zum Server, damit die Uhr danach selbst mit ihm sprechen
  /// kann. In der Betriebsart „Lokal“ gibt es nichts zu übernehmen. Wirft
  /// [_Abbruch], wenn die Einstellungen nicht reichen.
  Future<Map<String, dynamic>> _verbindung() async {
    final AppSettings e = _einstellungen;
    if (e.istLokal) {
      return <String, dynamic>{'mode': Betriebsart.lokal.schluessel};
    }

    final String adresse = e.basisUrl;
    if (basisUrlPruefen(adresse) != null) {
      return _abbruch(
        'Auf dem $geraet ist keine Adresse des Servers eingetragen.',
      );
    }
    final Map<String, dynamic> daten = <String, dynamic>{
      'mode': e.anmeldeart.schluessel,
      'base_url': adresse,
      'api_key': e.apiKey,
    };
    switch (e.anmeldeart) {
      case Anmeldeart.apiKey:
        if (e.apiKey.isEmpty) {
          return _abbruch('Auf dem $geraet ist kein API-Key eingetragen.');
        }
      case Anmeldeart.mtls:
        final CertSource quelle = e.certSource;
        final ({List<int> zertifikat, List<int> schluessel})? paar =
            await quelle.lesen();
        if (paar == null) {
          return _abbruch('Auf dem $geraet fehlt das Client-Zertifikat.');
        }
        daten['client_cert'] = base64Encode(paar.zertifikat);
        daten['client_key'] = base64Encode(paar.schluessel);
      case Anmeldeart.cloudflare:
        if (e.cfClientId.isEmpty || e.cfClientSecret.isEmpty) {
          return _abbruch(
            'Auf dem $geraet fehlen Client-ID oder Client-Secret von '
            'Cloudflare Access.',
          );
        }
        daten['cf_access_client_id'] = e.cfClientId;
        daten['cf_access_client_secret'] = e.cfClientSecret;
    }
    return daten;
  }

  // ── Antworten ──────────────────────────────────────────────────────────────

  /// Führt eine Aktion des Zustands aus (sie liefert `null` oder den
  /// Fehlertext) und antwortet mit dem Stand danach.
  Future<Map<String, dynamic>> _mitStand(
    Future<String?> Function() aktion,
  ) async {
    // Eine offene Oberfläche zeigt die Meldung und nimmt sie gleich wieder
    // aus dem Zustand. Deshalb hier mithören, statt danach nachzusehen.
    String? meldung;
    void mithoeren() => meldung = state.meldung ?? meldung;
    state.addListener(mithoeren);
    final String? fehler;
    try {
      fehler = await aktion();
    } finally {
      state.removeListener(mithoeren);
    }
    meldung = state.meldung ?? meldung;
    _aufraeumen();
    final Map<String, dynamic> stand = _stand(meldung);
    return fehler == null ? _ok(stand) : _fehler(fehler, daten: stand);
  }

  void _aufraeumen() {
    if (!ohneOberflaeche) return;
    state.meldungGelesen();
    state.fehlerGelesen();
  }

  /// Der Stand, wie die Uhr ihn zeigt: `status` wie in `action=status` der
  /// Schnittstelle, dazu der Tipp, der sich zurücknehmen lässt, die Zahl der
  /// Tipps, die auf die Verbindung warten, und eine kurze Meldung.
  Map<String, dynamic> _stand(String? meldung) {
    final Rueckgaengig? r = state.rueckgaengig;
    return <String, dynamic>{
      'status': state.status?.toJson(),
      'rueckgaengig': r == null
          ? null
          : <String, dynamic>{
              'art': r.art == RueckgaengigArt.start ? 'start' : 'stop',
              'id': r.id,
            },
      'wartend': state.wartend,
      'meldung': meldung,
    };
  }

  static Map<String, dynamic> _ok(Map<String, dynamic> daten) =>
      <String, dynamic>{'ok': true, 'version': version, 'data': daten};

  static Map<String, dynamic> _fehler(
    String text, {
    Map<String, dynamic>? daten,
  }) => <String, dynamic>{
    'ok': false,
    'version': version,
    'error': text,
    'data': ?daten,
  };

  static Never _abbruch(String text) => throw _Abbruch(text);

  static String? _text(Object? roh) => roh is String ? roh : null;

  static int? _zahl(Object? roh) => roh is int
      ? roh
      : roh is num && roh == roh.roundToDouble()
      ? roh.toInt()
      : null;
}

/// Die Anfrage lässt sich mit den Einstellungen des Handys nicht erfüllen.
class _Abbruch implements Exception {
  const _Abbruch(this.text);

  final String text;
}
