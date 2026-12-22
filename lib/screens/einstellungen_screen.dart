import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/fehler.dart';
import '../settings/app_settings.dart';
import '../settings/verbindung.dart';
import '../state/app_state.dart';
import '../texte/app_info.dart';
import '../texte/aufbau_api.dart';
import '../texte/aufbau_datenbank.dart';
import '../util/berlin_zeit.dart';
import '../widgets/mh.dart';
import 'app_uhr.dart';
import 'datei_dienst.dart';
import 'wege.dart';

/// Einstellungen: Betriebsart, Anmeldung am Server mit ihren Feldern,
/// „Verbindung testen“, im lokalen Modus die Sicherung, dazu die Erklärtexte
/// und die Info. Immer erreichbar, auch ohne Verbindung.
///
/// Eingaben gelten, sobald ein Feld verlassen oder auf der Tastatur
/// abgeschlossen wird, spätestens beim Testen der Verbindung und beim
/// Verlassen der Seite. So lädt die App nicht bei jedem Tastendruck neu.
class EinstellungenScreen extends StatefulWidget {
  const EinstellungenScreen({super.key});

  @override
  State<EinstellungenScreen> createState() => _EinstellungenScreenState();
}

class _EinstellungenScreenState extends State<EinstellungenScreen> {
  late final AppSettings _e = context.read<AppSettings>();

  final TextEditingController _url = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _cfId = TextEditingController();
  final TextEditingController _cfSecret = TextEditingController();
  late final List<FocusNode> _fokus = <FocusNode>[
    for (int i = 0; i < 4; i++) FocusNode()..addListener(_fokusGewechselt),
  ];

  String? _urlFehler;
  bool _wechselt = false;

  bool _testet = false;
  String? _testText;
  bool _testOk = false;

  ({bool zertifikat, bool schluessel})? _zertifikat;

  bool _sichert = false;
  String? _sicherungFehler;

  @override
  void initState() {
    super.initState();
    _felderFuellen();
    unawaited(_zertifikatPruefen());
  }

  @override
  void dispose() {
    for (final FocusNode f in _fokus) {
      f.dispose();
    }
    _url.dispose();
    _apiKey.dispose();
    _cfId.dispose();
    _cfSecret.dispose();
    super.dispose();
  }

  // ── Felder ─────────────────────────────────────────────────────────────────

  void _felderFuellen() {
    final Anmeldeart art = _e.anmeldeart;
    _url.text = _e.basisUrlFuer(art);
    _apiKey.text = _e.apiKeyFuer(art);
    _cfId.text = _e.cfClientId;
    _cfSecret.text = _e.cfClientSecret;
    _urlFehler = null;
  }

  void _fokusGewechselt() {
    if (_fokus.every((FocusNode f) => !f.hasFocus)) unawaited(_uebernehmen());
  }

  /// Schreibt die Eingaben in die Einstellungen. Eine ungültige Adresse
  /// bleibt im Feld stehen und wird nicht übernommen.
  Future<void> _uebernehmen() async {
    if (_wechselt || _e.istLokal) return;
    final Anmeldeart art = _e.anmeldeart;
    final String url = _url.text.trim();
    final String schluessel = _apiKey.text;
    final String cfId = _cfId.text;
    final String cfSecret = _cfSecret.text;

    final String? problem = url.isEmpty ? null : basisUrlPruefen(url);
    if (mounted && problem != _urlFehler) {
      setState(() => _urlFehler = problem);
    }
    if (problem == null) await _e.setzeBasisUrl(art, url);
    await _e.setzeApiKey(art, schluessel);
    if (art == Anmeldeart.cloudflare) {
      await _e.setzeCfClientId(cfId);
      await _e.setzeCfClientSecret(cfSecret);
    }
  }

  Future<void> _wechseln(Future<void> Function() setzen) async {
    await _uebernehmen();
    _wechselt = true;
    try {
      await setzen();
    } finally {
      _wechselt = false;
    }
    if (!mounted) return;
    setState(() {
      _felderFuellen();
      _testText = null;
      _sicherungFehler = null;
    });
    unawaited(_zertifikatPruefen());
  }

  Future<void> _zurueck() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _uebernehmen();
    if (mounted) Navigator.of(context).pop();
  }

  // ── Verbindung ─────────────────────────────────────────────────────────────

  Future<void> _testen() async {
    final AppState state = context.read<AppState>();
    FocusManager.instance.primaryFocus?.unfocus();
    await _uebernehmen();
    if (!mounted) return;
    if (_urlFehler != null) {
      setState(() {
        _testOk = false;
        _testText = _urlFehler;
      });
      return;
    }
    setState(() {
      _testet = true;
      _testText = null;
    });
    final String? fehler = await state.verbindungTesten();
    if (!mounted) return;
    setState(() {
      _testet = false;
      _testOk = fehler == null;
      _testText = fehler ?? 'Die Verbindung steht.';
    });
  }

  // ── Zertifikat ─────────────────────────────────────────────────────────────

  Future<void> _zertifikatPruefen() async {
    if (_e.istLokal || _e.anmeldeart != Anmeldeart.mtls) return;
    final ({bool zertifikat, bool schluessel}) stand = await _e
        .zertifikatVorhanden();
    if (mounted) setState(() => _zertifikat = stand);
  }

  Future<void> _zertifikatWaehlen({required bool schluessel}) async {
    final DateiDienst dateien = context.read<DateiDienst>();
    final String name = schluessel ? 'client.key' : 'client.crt';
    try {
      final GewaehlteDatei? datei = await dateien.waehlen(
        titel: '$name auswählen',
      );
      if (datei == null) return;
      await _e.zertifikatImportieren(datei.bytes, schluessel: schluessel);
      if (mounted) mhToast(context, '$name übernommen');
    } on SchlafFehler catch (fehler) {
      if (mounted) mhToast(context, fehler.text);
    }
    await _zertifikatPruefen();
  }

  Future<void> _zertifikatEntfernen() async {
    final bool ja = await mhRueckfrage(
      context,
      titel: 'Zertifikat entfernen',
      text:
          'client.crt und client.key werden von diesem Gerät gelöscht. Die '
          'Dateien, aus denen sie stammen, bleiben unberührt.',
      bestaetigen: 'Entfernen',
      loeschen: true,
    );
    if (!ja) return;
    await _e.zertifikatLoeschen();
    if (mounted) mhToast(context, 'Zertifikat entfernt');
    await _zertifikatPruefen();
  }

  // ── Sicherung ──────────────────────────────────────────────────────────────

  Future<void> _sicherungSpeichern() async {
    final AppState state = context.read<AppState>();
    final DateiDienst dateien = context.read<DateiDienst>();
    final String tag = berlinTag(AppUhr.von(context).jetzt);
    setState(() {
      _sichert = true;
      _sicherungFehler = null;
    });
    String? fehler;
    bool gespeichert = false;
    try {
      final String text = await state.sicherungErstellen();
      gespeichert = await dateien.speichern(
        name: 'schlaf-sicherung-$tag.json',
        bytes: Uint8List.fromList(utf8.encode(text)),
        mimeType: 'application/json',
      );
    } on SchlafFehler catch (f) {
      fehler = f.text;
    }
    if (!mounted) return;
    setState(() {
      _sichert = false;
      _sicherungFehler = fehler;
    });
    if (gespeichert) mhToast(context, 'Sicherung gespeichert');
  }

  Future<void> _sicherungEinlesen() async {
    final AppState state = context.read<AppState>();
    final DateiDienst dateien = context.read<DateiDienst>();
    final bool ja = await mhRueckfrage(
      context,
      titel: 'Sicherung einlesen',
      text:
          'Alle Einträge auf diesem Gerät werden durch den Inhalt der '
          'Sicherung ersetzt. Das lässt sich nicht rückgängig machen.',
      bestaetigen: 'Datei auswählen',
      loeschen: true,
    );
    if (!ja || !mounted) return;
    setState(() {
      _sichert = true;
      _sicherungFehler = null;
    });
    String? fehler;
    try {
      final GewaehlteDatei? datei = await dateien.waehlen(
        titel: 'Sicherung auswählen',
      );
      if (datei != null) {
        // Die Meldung „Sicherung eingelesen: …“ kommt aus dem Zustand.
        fehler = await state.sicherungEinlesen(
          utf8.decode(datei.bytes, allowMalformed: true),
        );
      }
    } on SchlafFehler catch (f) {
      fehler = f.text;
    }
    if (!mounted) return;
    setState(() {
      _sichert = false;
      _sicherungFehler = fehler;
    });
  }

  // ── Aufbau ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final AppSettings e = context.watch<AppSettings>();
    return PopScope(
      // Auch die Zurück-Geste des Systems übernimmt die Eingaben.
      onPopInvokedWithResult: (bool verlassen, Object? _) {
        if (verlassen) unawaited(_uebernehmen());
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Mh.breiteApp),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  MhKopf(titel: 'Einstellungen', onZurueck: _zurueck),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Mh.rand,
                        0,
                        Mh.rand,
                        Mh.abstand8,
                      ),
                      children: <Widget>[
                        const MhGruppenLabel('Betriebsart', oben: false),
                        for (final Betriebsart b in Betriebsart.values)
                          MhAuswahlZeile(
                            key: Key('betriebsart-${b.schluessel}'),
                            titel: b.anzeige,
                            untertitel: b == Betriebsart.lokal
                                ? 'Einträge bleiben nur auf diesem Gerät.'
                                : 'Einträge liegen auf dem eigenen Server. '
                                      'Mehrere Geräte sehen denselben Stand.',
                            gewaehlt: e.betriebsart == b,
                            onWahl: e.betriebsart == b
                                ? null
                                : () => _wechseln(() => e.setzeBetriebsart(b)),
                          ),
                        if (e.istLokal)
                          ..._sicherung()
                        else ...<Widget>[..._anmeldung(e), ..._server(e)],
                        ..._erklaerung(),
                        ..._info(e),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _nebentext(Anmeldeart art) => switch (art) {
    Anmeldeart.apiKey => 'Der Key ist der einzige Schutz.',
    Anmeldeart.mtls => 'Client-Zertifikat. Der API-Key ist freiwillig.',
    Anmeldeart.cloudflare =>
      'Service-Token von Cloudflare Access. Der API-Key ist freiwillig.',
  };

  List<Widget> _anmeldung(AppSettings e) => <Widget>[
    const MhGruppenLabel('Anmeldung'),
    for (final Anmeldeart a in Anmeldeart.values)
      MhAuswahlZeile(
        key: Key('anmeldung-${a.schluessel}'),
        titel: a.anzeige,
        untertitel: _nebentext(a),
        gewaehlt: e.anmeldeart == a,
        onWahl: e.anmeldeart == a
            ? null
            : () => _wechseln(() => e.setzeAnmeldeart(a)),
      ),
  ];

  List<Widget> _server(AppSettings e) {
    final Anmeldeart art = e.anmeldeart;
    final bool keyPflicht = art == Anmeldeart.apiKey;
    return <Widget>[
      const MhGruppenLabel('Server'),
      if (e.geheimspeicherGestoert) ...<Widget>[
        const MhHinweis(
          'Der Schlüsselspeicher des Geräts ist nicht nutzbar. Schlüssel und '
          'Token gelten nur, bis die App beendet wird.',
          art: MhHinweisArt.warnung,
        ),
        const SizedBox(height: Mh.abstand4),
      ],
      MhTextFeld(
        key: const Key('feld-basis-url'),
        label: 'Basis-URL',
        hinweis: 'Vollständige Adresse der api.php, nur mit https://',
        platzhalter: basisUrlHinweis,
        fehler: _urlFehler,
        controller: _url,
        focusNode: _fokus[0],
        tastatur: TextInputType.url,
        eingabeAktion: TextInputAction.done,
        onAbschluss: (_) => _uebernehmen(),
      ),
      const SizedBox(height: Mh.abstand4),
      MhGeheimFeld(
        key: const Key('feld-api-key'),
        label: 'API-Key',
        zusatz: keyPflicht ? null : 'freiwillig',
        hinweis: keyPflicht
            ? 'Wird als Kopfzeile X-API-Key gesendet.'
            : 'Leer lassen, wenn der Server keinen Key verlangt.',
        controller: _apiKey,
        focusNode: _fokus[1],
        onAbschluss: (_) => _uebernehmen(),
      ),
      if (art == Anmeldeart.cloudflare) ...<Widget>[
        const SizedBox(height: Mh.abstand4),
        MhGeheimFeld(
          key: const Key('feld-cf-id'),
          label: 'Client-ID',
          hinweis:
              'Client-ID des Service-Tokens, endet üblicherweise auf '
              '„.access“.',
          controller: _cfId,
          focusNode: _fokus[2],
          onAbschluss: (_) => _uebernehmen(),
        ),
        const SizedBox(height: Mh.abstand4),
        MhGeheimFeld(
          key: const Key('feld-cf-secret'),
          label: 'Client-Secret',
          hinweis: 'Beide Teile sind nötig. Service-Tokens laufen ab.',
          controller: _cfSecret,
          focusNode: _fokus[3],
          onAbschluss: (_) => _uebernehmen(),
        ),
      ],
      if (art == Anmeldeart.mtls) ...<Widget>[
        const SizedBox(height: Mh.abstand5),
        _Zertifikat(
          stand: _zertifikat,
          onZertifikat: () => _zertifikatWaehlen(schluessel: false),
          onSchluessel: () => _zertifikatWaehlen(schluessel: true),
          onEntfernen: _zertifikatEntfernen,
        ),
      ],
      const SizedBox(height: Mh.abstand5),
      MhNebenKnopf(
        _testet ? 'Verbindung wird getestet …' : 'Verbindung testen',
        symbol: MhSymbole.refresh,
        voll: true,
        onPressed: _testet ? null : _testen,
      ),
      if (_testText != null) ...<Widget>[
        const SizedBox(height: Mh.abstand3),
        MhHinweis(
          _testText!,
          key: const Key('testergebnis'),
          art: _testOk ? MhHinweisArt.erfolg : MhHinweisArt.fehler,
        ),
      ],
      const SizedBox(height: Mh.abstand3),
      Text(
        'Adresse, Schlüssel und Zertifikat bleiben auf diesem Gerät. '
        'Schlüssel und Token liegen im Schlüsselspeicher des Systems.',
        style: MhTypo.small.copyWith(color: context.mh.textSecondary),
      ),
    ];
  }

  List<Widget> _sicherung() => <Widget>[
    const MhGruppenLabel('Sicherung'),
    Text(
      'Alle Einträge dieses Geräts als Datei ablegen oder aus einer Datei '
      'zurückholen, zum Beispiel beim Wechsel auf ein neues Gerät.',
      style: MhTypo.small.copyWith(color: context.mh.textSecondary),
    ),
    const SizedBox(height: Mh.abstand3),
    MhNebenKnopf(
      'Sicherung speichern',
      symbol: MhSymbole.upload,
      voll: true,
      onPressed: _sichert ? null : _sicherungSpeichern,
    ),
    const SizedBox(height: Mh.abstand2),
    MhNebenKnopf(
      'Sicherung einlesen',
      symbol: MhSymbole.download,
      voll: true,
      onPressed: _sichert ? null : _sicherungEinlesen,
    ),
    if (_sicherungFehler != null) ...<Widget>[
      const SizedBox(height: Mh.abstand3),
      MhHinweis(
        _sicherungFehler!,
        key: const Key('sicherungfehler'),
        art: MhHinweisArt.fehler,
      ),
    ],
  ];

  List<Widget> _erklaerung() => <Widget>[
    const MhGruppenLabel('Erklärung'),
    MhListenZeile(
      titel: 'Aufbau API',
      symbol: MhSymbole.cloud,
      pfeil: true,
      onTap: () =>
          oeffneErklaerung(context, titel: 'Aufbau API', abschnitte: aufbauApi),
    ),
    const MhTrennlinie(),
    MhListenZeile(
      titel: 'Aufbau Datenbank',
      symbol: MhSymbole.list,
      pfeil: true,
      onTap: () => oeffneErklaerung(
        context,
        titel: 'Aufbau Datenbank',
        abschnitte: aufbauDatenbank,
      ),
    ),
  ];

  List<Widget> _info(AppSettings e) => <Widget>[
    const MhGruppenLabel('Info'),
    const MhListenZeile(titel: 'Version', wert: appVersion),
    const MhTrennlinie(),
    MhListenZeile(titel: 'Betriebsart', wert: e.betriebsart.anzeige),
    if (!e.istLokal) ...<Widget>[
      const MhTrennlinie(),
      MhListenZeile(titel: 'Anmeldung', wert: e.anmeldeart.anzeige),
    ],
    const MhTrennlinie(),
    const MhListenZeile(
      titel: 'Zeitzone',
      untertitel: 'Tagesgrenzen und Uhrzeiten wie auf dem Server',
      wert: 'Europe/Berlin',
    ),
    const MhTrennlinie(),
    MhListenZeile(
      titel: 'Lizenzen',
      symbol: MhSymbole.file,
      pfeil: true,
      onTap: () => showLicensePage(
        context: context,
        applicationName: appTitel,
        applicationVersion: appVersion,
      ),
    ),
  ];
}

/// Stand und Auswahl des Client-Zertifikats für die Anmeldung mTLS.
class _Zertifikat extends StatelessWidget {
  const _Zertifikat({
    required this.stand,
    required this.onZertifikat,
    required this.onSchluessel,
    required this.onEntfernen,
  });

  final ({bool zertifikat, bool schluessel})? stand;
  final VoidCallback onZertifikat;
  final VoidCallback onSchluessel;
  final VoidCallback onEntfernen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final ({bool zertifikat, bool schluessel})? s = stand;

    Widget zeile(String name, bool? vorhanden) => Padding(
      padding: const EdgeInsets.only(bottom: Mh.abstand1),
      child: Row(
        children: <Widget>[
          MhSymbol(
            vorhanden ?? false ? MhSymbole.check : MhSymbole.alert,
            farbe: vorhanden ?? false ? f.successFg : f.danger,
          ),
          const SizedBox(width: Mh.abstand2),
          Expanded(
            child: Text(
              vorhanden == null
                  ? '$name wird geprüft …'
                  : vorhanden
                  ? '$name vorhanden'
                  : '$name fehlt',
              style: MhTypo.small.copyWith(color: f.text),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Client-Zertifikat',
          style: MhTypo.label.copyWith(color: f.textStrong),
        ),
        const SizedBox(height: 6),
        zeile('client.crt', s?.zertifikat),
        zeile('client.key', s?.schluessel),
        const SizedBox(height: Mh.abstand1),
        Wrap(
          spacing: Mh.abstand2,
          runSpacing: Mh.abstand1,
          children: <Widget>[
            MhNebenKnopf(
              'client.crt wählen',
              symbol: MhSymbole.file,
              onPressed: onZertifikat,
            ),
            MhNebenKnopf(
              'client.key wählen',
              symbol: MhSymbole.file,
              onPressed: onSchluessel,
            ),
            if (s != null && (s.zertifikat || s.schluessel))
              MhLoeschenKnopf(
                'Zertifikat entfernen',
                symbol: MhSymbole.trash,
                onPressed: onEntfernen,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Beide Dateien im PEM-Format, der Schlüssel ohne Passwort. Die App '
          'übernimmt sie in ihren eigenen Speicher.',
          style: MhTypo.small.copyWith(color: f.textSecondary),
        ),
      ],
    );
  }
}
