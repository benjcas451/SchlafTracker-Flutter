import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/services/api_service.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:schlaf/services/offline_service.dart';
import 'package:schlaf/services/schlaf_service.dart';
import 'package:schlaf/services/service_factory.dart';
import 'package:schlaf/settings/app_settings.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../hilfen/test_speicher.dart';

const String adresse = 'https://a.invalid/schlaf-tracker/api.php';

void main() {
  late AppSettings einstellungen;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    einstellungen = await AppSettings.laden(
      prefs: await SharedPreferences.getInstance(),
      geheim: TestSpeicher(),
    );
  });

  ApiService api(SchlafService dienst) =>
      (dienst as OfflineService).server as ApiService;

  test('lokal: Datenbank auf dem Gerät, ohne Warteschlange', () {
    final SchlafService dienst = ServiceFactory.erzeugen(einstellungen);
    expect(dienst, isA<LokalService>());
  });

  test('Server mit API-Key: Warteschlange vor der Schnittstelle', () async {
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, adresse);
    await einstellungen.setzeApiKey(Anmeldeart.apiKey, 'schluessel-a');
    // Angaben anderer Anmeldearten dürfen nicht mitgehen.
    await einstellungen.setzeCfClientId('kennung.access');
    await einstellungen.setzeCfClientSecret('geheim');

    final SchlafService dienst = ServiceFactory.erzeugen(einstellungen);

    expect(dienst, isA<OfflineService>());
    expect(
      (dienst as OfflineService).kennung,
      einstellungen.warteschlangenKennung,
    );
    expect(api(dienst).basisUrl, adresse);
    expect(api(dienst).apiKey, 'schluessel-a');
    expect(api(dienst).certSource, isNull);
    expect(api(dienst).cfClientId, isNull);
    expect(api(dienst).cfClientSecret, isNull);
  });

  test('Server mit mTLS: Zertifikat, Schlüssel nur wenn eingetragen', () async {
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeAnmeldeart(Anmeldeart.mtls);
    await einstellungen.setzeBasisUrl(Anmeldeart.mtls, adresse);

    final SchlafService ohne = ServiceFactory.erzeugen(einstellungen);
    expect(api(ohne).certSource, same(einstellungen.certSource));
    expect(api(ohne).apiKey, isNull);
    expect(api(ohne).cfClientId, isNull);

    await einstellungen.setzeApiKey(Anmeldeart.mtls, 'schluessel-m');
    final SchlafService mit = ServiceFactory.erzeugen(einstellungen);
    expect(api(mit).apiKey, 'schluessel-m');
  });

  test('Server hinter Cloudflare Access: beide Kopfzeilen', () async {
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeAnmeldeart(Anmeldeart.cloudflare);
    await einstellungen.setzeBasisUrl(Anmeldeart.cloudflare, adresse);
    await einstellungen.setzeCfClientId('kennung.access');
    await einstellungen.setzeCfClientSecret('geheim');

    final SchlafService dienst = ServiceFactory.erzeugen(einstellungen);

    expect(api(dienst).cfClientId, 'kennung.access');
    expect(api(dienst).cfClientSecret, 'geheim');
    expect(api(dienst).apiKey, isNull);
    expect(api(dienst).certSource, isNull);
  });

  test('„Verbindung testen“: die Schnittstelle ohne Warteschlange', () async {
    await einstellungen.setzeBetriebsart(Betriebsart.server);
    await einstellungen.setzeBasisUrl(Anmeldeart.apiKey, adresse);

    final SchlafService dienst = ServiceFactory.erzeugen(
      einstellungen,
      mitWarteschlange: false,
    );

    expect(dienst, isA<ApiService>());
  });
}
