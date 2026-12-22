import '../settings/app_settings.dart';
import '../settings/verbindung.dart';
import 'api_service.dart';
import 'lokal_service.dart';
import 'offline_service.dart';
import 'schlaf_service.dart';

/// Baut aus den Einstellungen den passenden Dienst.
abstract final class ServiceFactory {
  /// * Betriebsart „Lokal“: [LokalService].
  /// * Betriebsart „Server“: [ApiService] mit der eingestellten Anmeldung,
  ///   davor die Warteschlange ([OfflineService]).
  ///
  /// [mitWarteschlange] `false` liefert die nackte Schnittstelle, etwa für
  /// „Verbindung testen“. [jetzt] stellt in Tests die Uhr.
  static SchlafService erzeugen(
    AppSettings einstellungen, {
    bool mitWarteschlange = true,
    DateTime Function()? jetzt,
  }) {
    if (einstellungen.istLokal) return LokalService(jetzt: jetzt);

    final Anmeldeart art = einstellungen.anmeldeart;
    final String schluessel = einstellungen.apiKey;
    final ApiService api = ApiService(
      basisUrl: einstellungen.basisUrl,
      // Bei mTLS und Cloudflare ist der Schlüssel freiwillig: leer = keine Kopfzeile.
      apiKey: schluessel.isEmpty ? null : schluessel,
      certSource: art == Anmeldeart.mtls ? einstellungen.certSource : null,
      cfClientId: art == Anmeldeart.cloudflare
          ? einstellungen.cfClientId
          : null,
      cfClientSecret: art == Anmeldeart.cloudflare
          ? einstellungen.cfClientSecret
          : null,
    );
    if (!mitWarteschlange) return api;
    return OfflineService(
      server: api,
      kennung: einstellungen.warteschlangenKennung,
      prefs: einstellungen.prefs,
      jetzt: jetzt,
    );
  }
}
