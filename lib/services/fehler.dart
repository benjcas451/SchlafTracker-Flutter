/// Die eine Ausnahme aller Dienste. [text] ist für die Anzeige gedacht: beim
/// Server der Text aus `{"error": "…"}`, sonst ein eigener deutscher Satz.
class SchlafFehler implements Exception {
  /// Fehler mit HTTP-Status (400, 401, 404, 409 …). Der lokale Dienst nutzt
  /// dieselben Codes und Texte wie der Server.
  const SchlafFehler(this.text, this.status)
    : istNetzfehler = false,
      nieGesendet = false,
      istEinstellung = false;

  /// Keine Verbindung oder Verbindung abgerissen. [nieGesendet] ist nur dann
  /// `true`, wenn die Anfrage den Server nachweislich nicht erreicht hat; nur
  /// solche Tipps merkt sich die Warteschlange (sonst drohen doppelte Einträge).
  const SchlafFehler.netz(this.text, {this.nieGesendet = false})
    : status = null,
      istNetzfehler = true,
      istEinstellung = false;

  /// Die Einstellungen reichen nicht aus (Adresse fehlt, Zertifikat fehlt).
  const SchlafFehler.einstellung(this.text)
    : status = null,
      istNetzfehler = false,
      nieGesendet = false,
      istEinstellung = true;

  /// Sonstiger Fehler ohne HTTP-Status (zum Beispiel: geht nur mit Verbindung).
  const SchlafFehler.hinweis(this.text)
    : status = null,
      istNetzfehler = false,
      nieGesendet = false,
      istEinstellung = false;

  final String text;

  /// HTTP-Status oder `null` (Netzfehler, Einstellungen, Hinweis).
  final int? status;

  final bool istNetzfehler;
  final bool nieGesendet;
  final bool istEinstellung;

  /// Der Weg führt in die Einstellungen: 401 (auch 403) oder unvollständige
  /// Einstellungen.
  bool get anmeldungNoetig => status == 401 || status == 403 || istEinstellung;

  /// 409: läuft schon einer, läuft keiner, Überschneidung, nicht der neueste.
  bool get istKonflikt => status == 409;

  /// Der Server (oder der lokale Dienst) hat die Eingabe inhaltlich
  /// abgelehnt: 400, 404 oder 409. Ein gemerkter Tipp wird dann verworfen.
  bool get istAblehnung => status == 400 || status == 404 || status == 409;

  @override
  String toString() => text;
}
