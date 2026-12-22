import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cert_source.dart';
import 'geheimspeicher.dart';
import 'verbindung.dart';

/// Einstellungen der App.
///
/// Betriebsart, Anmeldeart und Adressen liegen in den `shared_preferences`,
/// Schlüssel und Token im [Geheimspeicher], das Client-Zertifikat im privaten
/// Speicher der App ([CertSource]). Jede Anmeldeart hat ihre eigene Adresse
/// und ihren eigenen Schlüssel, damit ein Wechsel nichts überschreibt.
///
/// **Es gibt keine Vorgaben:** Beim ersten Start ist die Betriebsart „Lokal“,
/// alle Felder sind leer. Im Programm steht keine Adresse und kein Schlüssel.
class AppSettings extends ChangeNotifier {
  AppSettings._(this.prefs, this._geheim, this.certSource);

  /// Lädt die gespeicherten Einstellungen. Ohne Angaben: die
  /// `shared_preferences` und der Schlüsselspeicher des Geräts.
  static Future<AppSettings> laden({
    SharedPreferences? prefs,
    Geheimspeicher? geheim,
    CertSource? certSource,
  }) async {
    final AppSettings einstellungen = AppSettings._(
      prefs ?? await SharedPreferences.getInstance(),
      geheim ?? const SichererSpeicher(),
      certSource ?? CertSource(),
    );
    await einstellungen._lesen();
    return einstellungen;
  }

  static const String _praefix = 'schlaf.einstellungen.';
  static const String _kBetriebsart = '${_praefix}betriebsart';
  static const String _kAnmeldeart = '${_praefix}anmeldeart';
  static const String _kBasisUrl = '${_praefix}basisUrl.';
  static const String _gApiKey = 'schlaf.apiKey.';
  static const String _gCfClientId = 'schlaf.cfClientId';
  static const String _gCfClientSecret = 'schlaf.cfClientSecret';

  /// Auch die Warteschlange und der letzte Stand des Servers liegen hier.
  final SharedPreferences prefs;

  final Geheimspeicher _geheim;

  /// Ablage des Client-Zertifikats für die Anmeldeart mTLS.
  final CertSource certSource;

  Betriebsart _betriebsart = Betriebsart.lokal;
  Anmeldeart _anmeldeart = Anmeldeart.apiKey;
  final Map<Anmeldeart, String> _basisUrl = <Anmeldeart, String>{};
  final Map<Anmeldeart, String> _apiKey = <Anmeldeart, String>{};
  String _cfClientId = '';
  String _cfClientSecret = '';
  bool _geheimspeicherGestoert = false;
  int _zertifikatStand = 0;

  Betriebsart get betriebsart => _betriebsart;
  Anmeldeart get anmeldeart => _anmeldeart;
  bool get istLokal => _betriebsart == Betriebsart.lokal;

  /// Vollständige Adresse der `api.php` für diese Anmeldeart; anfangs leer.
  String basisUrlFuer(Anmeldeart art) => _basisUrl[art] ?? '';

  /// API-Key für diese Anmeldeart; bei mTLS und Cloudflare freiwillig.
  String apiKeyFuer(Anmeldeart art) => _apiKey[art] ?? '';

  /// Adresse der eingestellten Anmeldeart.
  String get basisUrl => basisUrlFuer(_anmeldeart);

  /// API-Key der eingestellten Anmeldeart.
  String get apiKey => apiKeyFuer(_anmeldeart);

  String get cfClientId => _cfClientId;
  String get cfClientSecret => _cfClientSecret;

  /// Der Schlüsselspeicher des Geräts war nicht nutzbar: Schlüssel und Token
  /// gelten dann nur, bis die App beendet wird.
  bool get geheimspeicherGestoert => _geheimspeicherGestoert;

  /// Unterscheidet die Warteschlangen: je Anmeldeart und Adresse eine eigene.
  String get warteschlangenKennung =>
      'schlaf:${_anmeldeart.schluessel}|$basisUrl';

  /// Ändert sich genau dann, wenn der Dienst neu gebaut werden muss. Enthält
  /// keine Schlüssel im Klartext.
  String get signatur {
    if (istLokal) return Betriebsart.lokal.schluessel;
    return <Object>[
      Betriebsart.server.schluessel,
      _anmeldeart.schluessel,
      basisUrl,
      apiKey.hashCode,
      if (_anmeldeart == Anmeldeart.cloudflare)
        Object.hash(_cfClientId, _cfClientSecret),
      if (_anmeldeart == Anmeldeart.mtls) _zertifikatStand,
    ].join('|');
  }

  Future<void> _lesen() async {
    _betriebsart = Betriebsart.ausSchluessel(prefs.getString(_kBetriebsart));
    _anmeldeart = Anmeldeart.ausSchluessel(prefs.getString(_kAnmeldeart));
    for (final Anmeldeart art in Anmeldeart.values) {
      _basisUrl[art] = prefs.getString('$_kBasisUrl${art.schluessel}') ?? '';
    }
    Map<String, String> geheim = <String, String>{};
    try {
      geheim = await _geheim.alle();
    } on Object {
      // Lieber mit leeren Feldern starten als gar nicht.
      _geheimspeicherGestoert = true;
    }
    for (final Anmeldeart art in Anmeldeart.values) {
      _apiKey[art] = geheim['$_gApiKey${art.schluessel}'] ?? '';
    }
    _cfClientId = geheim[_gCfClientId] ?? '';
    _cfClientSecret = geheim[_gCfClientSecret] ?? '';
  }

  Future<void> _geheimSetzen(String name, String wert) async {
    try {
      if (wert.isEmpty) {
        await _geheim.loeschen(name);
      } else {
        await _geheim.schreiben(name, wert);
      }
    } on Object {
      // Der Wert bleibt für diese Sitzung im Arbeitsspeicher.
      _geheimspeicherGestoert = true;
    }
  }

  Future<void> setzeBetriebsart(Betriebsart wert) async {
    if (_betriebsart == wert) return;
    _betriebsart = wert;
    await prefs.setString(_kBetriebsart, wert.schluessel);
    notifyListeners();
  }

  Future<void> setzeAnmeldeart(Anmeldeart wert) async {
    if (_anmeldeart == wert) return;
    _anmeldeart = wert;
    await prefs.setString(_kAnmeldeart, wert.schluessel);
    notifyListeners();
  }

  Future<void> setzeBasisUrl(Anmeldeart art, String wert) async {
    final String url = wert.trim();
    if (basisUrlFuer(art) == url) return;
    _basisUrl[art] = url;
    await prefs.setString('$_kBasisUrl${art.schluessel}', url);
    notifyListeners();
  }

  Future<void> setzeApiKey(Anmeldeart art, String wert) async {
    final String schluessel = wert.trim();
    if (apiKeyFuer(art) == schluessel) return;
    _apiKey[art] = schluessel;
    await _geheimSetzen('$_gApiKey${art.schluessel}', schluessel);
    notifyListeners();
  }

  Future<void> setzeCfClientId(String wert) async {
    final String id = wert.trim();
    if (_cfClientId == id) return;
    _cfClientId = id;
    await _geheimSetzen(_gCfClientId, id);
    notifyListeners();
  }

  Future<void> setzeCfClientSecret(String wert) async {
    final String secret = wert.trim();
    if (_cfClientSecret == secret) return;
    _cfClientSecret = secret;
    await _geheimSetzen(_gCfClientSecret, secret);
    notifyListeners();
  }

  // ── Client-Zertifikat ──────────────────────────────────────────────────────

  /// Welche der beiden Dateien (`client.crt`, `client.key`) liegen vor?
  Future<({bool zertifikat, bool schluessel})> zertifikatVorhanden() =>
      certSource.vorhanden();

  /// Übernimmt eine ausgewählte PEM-Datei in den App-Speicher. Wirft
  /// `SchlafFehler`, wenn der Inhalt nicht passt.
  Future<void> zertifikatImportieren(
    List<int> bytes, {
    required bool schluessel,
  }) async {
    await certSource.importieren(bytes, schluessel: schluessel);
    _zertifikatStand++;
    notifyListeners();
  }

  /// Entfernt Zertifikat und Schlüssel vom Gerät.
  Future<void> zertifikatLoeschen() async {
    await certSource.loeschen();
    _zertifikatStand++;
    notifyListeners();
  }
}

/// Prüft eine eingegebene Adresse: nur `https://`, mit Host. Liefert `null`,
/// wenn sie brauchbar ist, sonst den Fehlertext.
String? basisUrlPruefen(String eingabe) {
  final String wert = eingabe.trim();
  if (wert.isEmpty) return 'Die Adresse fehlt.';
  final Uri? uri = Uri.tryParse(wert);
  if (uri == null || !uri.hasScheme) {
    return 'Das ist keine vollständige Adresse (https://…/api.php).';
  }
  if (uri.scheme != 'https') return 'Nur Adressen mit https:// sind erlaubt.';
  if (uri.host.isEmpty) return 'In der Adresse fehlt der Server.';
  return null;
}

/// Formathinweis für das Adressfeld; keine Vorgabe.
const String basisUrlHinweis = 'https://…/schlaf-tracker/api.php';
