/// Wo die Einträge liegen.
enum Betriebsart {
  /// Datenbank auf diesem Gerät, ohne Server.
  lokal('lokal', 'Lokal (auf diesem Gerät)'),

  /// Die `api.php` eines Servers.
  server('server', 'Server');

  const Betriebsart(this.schluessel, this.anzeige);

  /// So steht die Betriebsart in den gespeicherten Einstellungen.
  final String schluessel;

  /// Bezeichnung in der Oberfläche.
  final String anzeige;

  /// Unbekanntes ergibt [lokal]: Beim ersten Start gibt es keinen Server.
  static Betriebsart ausSchluessel(String? schluessel) =>
      Betriebsart.values.firstWhere(
        (Betriebsart b) => b.schluessel == schluessel,
        orElse: () => Betriebsart.lokal,
      );
}

/// Womit sich die App am Server ausweist. Schlüssel und Bezeichnungen wie in
/// den Schwester-Apps.
enum Anmeldeart {
  /// Kopfzeile `X-API-Key`.
  apiKey('apiKey', 'API - API-Key'),

  /// Client-Zertifikat; der API-Key darf zusätzlich gesetzt sein.
  mtls('api', 'API - mTLS (optional +API-Key)'),

  /// Service-Token von Cloudflare Access (`CF-Access-Client-Id` und
  /// `CF-Access-Client-Secret`); der API-Key darf zusätzlich gesetzt sein.
  cloudflare('cloudflare', 'Cloudflare Access Header');

  const Anmeldeart(this.schluessel, this.anzeige);

  final String schluessel;
  final String anzeige;

  static Anmeldeart ausSchluessel(String? schluessel) =>
      Anmeldeart.values.firstWhere(
        (Anmeldeart a) => a.schluessel == schluessel,
        orElse: () => Anmeldeart.apiKey,
      );
}
