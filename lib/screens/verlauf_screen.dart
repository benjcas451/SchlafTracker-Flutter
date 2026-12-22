import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/verlauf.dart';
import '../services/verlauf_ablauf.dart';
import '../settings/app_settings.dart';
import '../state/app_state.dart';
import '../util/berlin_zeit.dart';
import '../widgets/mh.dart';
import 'wege.dart';

/// Reiter „Verlauf“ der Startseite: Zeitraum-Schalter (7 T · 30 T · 6 M ·
/// 1 J), darunter Kennzahlen und jedes Diagramm, das die Antwort enthält, in
/// deren Reihenfolge. Der Server rechnet alle Zahlen aus, die App zeichnet
/// nur.
///
/// * Betriebsart „Server“: Die Antwort wird je Verbindung und Zeitraum
///   gemerkt. Ohne Verbindung erscheint dieser letzte Stand mit „Stand: …“;
///   gibt es keinen, ein Satz statt leerer Diagramme.
/// * Betriebsart „Lokal“: fest mitgelieferte Beispieldaten, als
///   „Beispieldaten“ gekennzeichnet.
///
/// Geladen wird beim Öffnen, bei jedem Wechsel des Zeitraums, wenn sich
/// [neuLaden] ändert („Aktualisieren“ im Kopf) und wenn sich in den
/// Einstellungen die Verbindung geändert hat. Die Ansicht scrollt selbst.
class VerlaufScreen extends StatefulWidget {
  const VerlaufScreen({super.key, this.neuLaden = 0});

  /// Ändert sich mit jedem Tipp auf „Aktualisieren“.
  final int neuLaden;

  /// Der Zeitraum beim ersten Öffnen, wie in den Schwester-Apps.
  static const String vorgabe = '30t';

  @override
  State<VerlaufScreen> createState() => _VerlaufScreenState();
}

class _VerlaufScreenState extends State<VerlaufScreen> {
  /// Unter diesem Namen merkt sich die Seite den gewählten Zeitraum, solange
  /// die App läuft: Nach einem Abstecher zu „Eintragen“ bleibt er stehen.
  static const ValueKey<String> _merker = ValueKey<String>('verlauf.zeitraum');

  String _zeitraum = VerlaufScreen.vorgabe;
  VerlaufZustand _zustand = const VerlaufLaedt();

  /// Zählt die Abrufe: Eine überholte Antwort wird verworfen.
  int _lauf = 0;

  /// Die Verbindung, für die zuletzt geladen wurde.
  String? _signatur;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final String signatur = context.watch<AppSettings>().signatur;
    if (_signatur == null) {
      final Object? gemerkt = PageStorage.maybeOf(context)
          ?.readState(context, identifier: _merker);
      if (gemerkt is String && verlaufZeitraeume.contains(gemerkt)) {
        _zeitraum = gemerkt;
      }
    }
    // Solange die Einstellungen über dieser Seite liegen, kann sich die
    // Verbindung mehrmals ändern (Adresse, Schlüssel, Anmeldung). Geladen
    // wird einmal, wenn die Seite wieder vorn ist.
    final bool vorn = ModalRoute.of(context)?.isCurrent ?? true;
    if (signatur != _signatur && (vorn || _signatur == null)) {
      _signatur = signatur;
      _starten();
    }
  }

  @override
  void didUpdateWidget(VerlaufScreen alt) {
    super.didUpdateWidget(alt);
    if (alt.neuLaden != widget.neuLaden) _starten();
  }

  /// Beginnt einen Abruf für den gewählten Zeitraum. Wer nicht ohnehin
  /// gerade neu baut, ruft das in `setState` auf.
  void _starten() {
    final int lauf = ++_lauf;
    final String zeitraum = _zeitraum;
    _zustand = const VerlaufLaedt();
    unawaited(
      context.read<AppState>().verlaufLaden(zeitraum).then((
        VerlaufZustand zustand,
      ) {
        if (!mounted || lauf != _lauf) return;
        setState(() => _zustand = zustand);
      }),
    );
  }

  void _neuLaden() => setState(_starten);

  void _waehlen(String zeitraum) {
    if (zeitraum == _zeitraum) return;
    PageStorage.maybeOf(context)
        ?.writeState(context, zeitraum, identifier: _merker);
    setState(() {
      _zeitraum = zeitraum;
      _starten();
    });
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(
      Mh.rand,
      Mh.abstand2,
      Mh.rand,
      Mh.abstand8,
    ),
    children: <Widget>[
      MhVerlaufSchalter(
        zeitraeume: verlaufZeitraeume,
        gewaehlt: _zeitraum,
        onWahl: _waehlen,
      ),
      const SizedBox(height: Mh.abstand4),
      ...switch (_zustand) {
        VerlaufLaedt() => const <Widget>[
          SizedBox(
            height: 160,
            child: MhLaden(beschreibung: 'Verlauf wird geladen'),
          ),
        ],
        VerlaufFehler(:final String text, :final bool anmeldungNoetig) =>
          <Widget>[
            MhHinweis(text, art: MhHinweisArt.fehler),
            const SizedBox(height: Mh.abstand3),
            Wrap(
              spacing: Mh.abstand2,
              runSpacing: Mh.abstand2,
              children: <Widget>[
                MhNebenKnopf(
                  'Erneut versuchen',
                  symbol: MhSymbole.refresh,
                  onPressed: _neuLaden,
                ),
                if (anmeldungNoetig)
                  MhNebenKnopf(
                    'Einstellungen öffnen',
                    symbol: MhSymbole.sliders,
                    onPressed: () => oeffneEinstellungen(context),
                  ),
              ],
            ),
          ],
        VerlaufNeueresFormat() => const <Widget>[
          MhHinweis(
            'Der Server liefert ein neueres Format. Bitte die App '
            'aktualisieren, dann erscheinen die Diagramme wieder.',
            titel: 'App-Update nötig',
          ),
        ],
        VerlaufDaten(
          :final Verlauf verlauf,
          :final DateTime? stand,
          :final bool beispiel,
        ) =>
          <Widget>[
            if (beispiel) ...const <Widget>[
              MhHinweis(
                'Erfundene Zahlen, damit die Ansicht zu sehen ist. Echte '
                'Diagramme rechnet ein Server (Betriebsart „Server“).',
                titel: 'Beispieldaten',
              ),
              SizedBox(height: Mh.abstand5),
            ] else if (stand != null) ...<Widget>[
              MhHinweis(
                'Keine Verbindung. Angezeigt wird der zuletzt geladene Stand.',
                titel: 'Stand: ${berlinDatumUhrzeit(stand)}',
                art: MhHinweisArt.warnung,
                symbol: MhSymbole.cloudOff,
              ),
              const SizedBox(height: Mh.abstand5),
            ],
            MhVerlauf(verlauf),
          ],
      },
    ],
  );
}
