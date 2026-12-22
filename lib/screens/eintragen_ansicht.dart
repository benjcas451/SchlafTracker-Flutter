import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/eintrag.dart';
import '../state/app_state.dart';
import '../util/berlin_zeit.dart';
import '../util/dauer_text.dart';
import '../widgets/mh.dart';
import 'app_uhr.dart';
import 'eintrag_zeile.dart';
import 'wege.dart';

/// Reiter „Eintragen“ der Startseite: der Zustand (wach, schläft,
/// überfällig, unbekannt) mit dem großen Knopf, Rückgängig, die drei Zähler,
/// die Zeile „Heute“ und die letzten Einträge.
///
/// Alles kommt aus [AppState]; die Dauer läuft sichtbar mit.
class EintragenAnsicht extends StatefulWidget {
  const EintragenAnsicht({super.key});

  /// So oft wird die Anzeige der Dauer aufgefrischt.
  static const Duration takt = Duration(seconds: 15);

  @override
  State<EintragenAnsicht> createState() => _EintragenAnsichtState();
}

class _EintragenAnsichtState extends State<EintragenAnsicht> {
  final ScrollController _rollen = ScrollController();
  Timer? _takt;
  String? _gezeigterFehler;

  @override
  void initState() {
    super.initState();
    // „seit 2 Std 5 Min“ rechnet AppState mit der Uhr; hier nur neu zeichnen.
    _takt = Timer.periodic(EintragenAnsicht.takt, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _takt?.cancel();
    _rollen.dispose();
    super.dispose();
  }

  /// Ein neuer Fehler steht oben auf der Seite. Ist gerade weiter unten
  /// gescrollt (Liste, „Ältere anzeigen“), kommt er in den Blick.
  void _fehlerInDenBlick(String? fehler) {
    final bool neu = fehler != null && fehler != _gezeigterFehler;
    _gezeigterFehler = fehler;
    if (!neu) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_rollen.hasClients || _rollen.offset <= 0) return;
      unawaited(
        _rollen.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  Future<void> _laufendenLoeschen(AppState s) async {
    final Eintrag? laufend = s.laufender;
    if (laufend == null) return;
    final bool ja = await mhRueckfrage(
      context,
      titel: 'Eintrag löschen',
      text: 'Den laufenden Eintrag wirklich löschen?',
      bestaetigen: 'Löschen',
      loeschen: true,
    );
    if (!ja) return;
    final String? fehler = await s.loeschen(laufend.id);
    if (mounted) mhToast(context, fehler ?? 'Gelöscht');
  }

  @override
  Widget build(BuildContext context) {
    final AppState s = context.watch<AppState>();
    final DateTime jetzt = AppUhr.von(context).jetzt;
    final Zustand zustand = s.zustand;
    _fehlerInDenBlick(s.fehler);

    return RefreshIndicator(
      onRefresh: s.laden,
      child: ListView(
        controller: _rollen,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          Mh.rand,
          Mh.abstand2,
          Mh.rand,
          Mh.abstand8,
        ),
        children: <Widget>[
          if (s.wartend > 0 || s.offline) ...<Widget>[
            _VerbindungHinweis(wartend: s.wartend),
            const SizedBox(height: Mh.abstand3),
          ],
          if (zustand == Zustand.unbekannt)
            _Unbekannt(state: s)
          else ...<Widget>[
            if (s.fehler != null) ...<Widget>[
              MhHinweis(
                s.fehler!,
                key: const Key('fehler'),
                art: MhHinweisArt.fehler,
                onSchliessen: s.fehlerGelesen,
                aktionen: <Widget>[
                  if (s.anmeldungNoetig)
                    MhNebenKnopf(
                      'Einstellungen öffnen',
                      groesse: MhKnopfGroesse.klein,
                      onPressed: () => oeffneEinstellungen(context),
                    ),
                ],
              ),
              const SizedBox(height: Mh.abstand3),
            ],
            _ZustandBlock(
              state: s,
              jetzt: jetzt,
              onEndeEintragen: () =>
                  oeffneBearbeiten(context, eintrag: s.laufender),
              onLoeschen: () => _laufendenLoeschen(s),
            ),
            if (s.rueckgaengig != null) _RueckgaengigLeiste(state: s),
            if (zustand == Zustand.schlaeft) _Zaehler(state: s),
            _HeuteZeile(heute: s.heute),
            MhGruppenLabel(
              'Letzte Einträge',
              rechts: MhNebenKnopf(
                'Nachtragen',
                symbol: MhSymbole.plus,
                groesse: MhKnopfGroesse.klein,
                onPressed: () => oeffneBearbeiten(context),
              ),
            ),
            if (s.eintraege.isEmpty)
              const MhLeer('Noch kein Schlaf eingetragen.')
            else
              for (final (int i, Eintrag e) in s.eintraege.indexed) ...<Widget>[
                if (i > 0) const MhTrennlinie(),
                EintragZeile(
                  key: ValueKey<int>(e.id),
                  eintrag: e,
                  minutenBisher: e.id == s.laufender?.id
                      ? s.schlafMinuten
                      : null,
                  zeigtWeiter: e.id == s.weiterschlafbar?.id,
                  onWeiter: s.beschaeftigt ? null : s.schlaeftWeiter,
                  onBearbeiten: () => oeffneBearbeiten(context, eintrag: e),
                ),
              ],
            if (s.weitere) ...<Widget>[
              const SizedBox(height: Mh.abstand3),
              MhNebenKnopf(
                'Ältere anzeigen',
                voll: true,
                onPressed: s.beschaeftigt ? null : s.aeltereAnzeigen,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// „wartet auf Verbindung“ bzw. „Keine Verbindung“.
class _VerbindungHinweis extends StatelessWidget {
  const _VerbindungHinweis({required this.wartend});

  final int wartend;

  @override
  Widget build(BuildContext context) {
    if (wartend == 0) {
      return const MhHinweis(
        'Angezeigt wird der zuletzt geladene Stand.',
        key: Key('offline'),
        titel: 'Keine Verbindung zum Server',
        art: MhHinweisArt.warnung,
        symbol: MhSymbole.cloudOff,
      );
    }
    return MhHinweis(
      'Die App reicht ${wartend == 1 ? 'ihn' : 'sie'} nach, sobald der '
      'Server erreichbar ist. Angezeigt wird der erwartete Stand.',
      key: const Key('wartend'),
      titel: wartend == 1
          ? '1 Tipp wartet auf Verbindung'
          : '$wartend Tipps warten auf Verbindung',
      art: MhHinweisArt.warnung,
      symbol: MhSymbole.cloudOff,
    );
  }
}

/// Noch kein Stand: Ladeanzeige, oder der Fehlertext mit „Erneut versuchen“.
class _Unbekannt extends StatelessWidget {
  const _Unbekannt({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final String? fehler = state.fehler;
    if (fehler == null) {
      return const Padding(
        padding: EdgeInsets.only(top: Mh.abstand12),
        child: MhLaden(),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Mh.abstand8),
      child: Column(
        children: <Widget>[
          MhSymbol(MhSymbole.alert, groesse: 32, farbe: f.danger),
          const SizedBox(height: Mh.abstand4),
          Text(
            fehler,
            key: const Key('fehler'),
            textAlign: TextAlign.center,
            style: MhTypo.body.copyWith(color: f.text),
          ),
          const SizedBox(height: Mh.abstand6),
          MhHauptKnopf(
            'Erneut versuchen',
            symbol: MhSymbole.refresh,
            onPressed: state.laedt ? null : state.laden,
          ),
          if (state.anmeldungNoetig) ...<Widget>[
            const SizedBox(height: Mh.abstand2),
            MhNebenKnopf(
              'Einstellungen öffnen',
              symbol: MhSymbole.sliders,
              onPressed: () => oeffneEinstellungen(context),
            ),
          ],
        ],
      ),
    );
  }
}

/// „Wach seit …“ mit „Schläft jetzt“, „Schläft seit …“ mit „Aufgewacht“, oder
/// der Hinweis auf den überfälligen Schlaf.
class _ZustandBlock extends StatelessWidget {
  const _ZustandBlock({
    required this.state,
    required this.jetzt,
    required this.onEndeEintragen,
    required this.onLoeschen,
  });

  final AppState state;
  final DateTime jetzt;
  final VoidCallback onEndeEintragen;
  final VoidCallback onLoeschen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final AppState s = state;
    final Eintrag? laufend = s.laufender;
    final DateTime? wachSeit = s.wachSeit;
    final bool ueberfaellig = s.zustand == Zustand.ueberfaellig;

    final String label;
    final String? dauer;
    if (laufend != null) {
      label = 'Schläft seit ${zeitMitTag(laufend.beginn, jetzt)}';
      dauer = ueberfaellig ? null : dauerText(s.schlafMinuten);
    } else if (wachSeit != null) {
      label = 'Wach seit ${zeitMitTag(wachSeit, jetzt)}';
      dauer = dauerText(s.wachMinuten ?? 0);
    } else {
      label = 'Noch kein Eintrag';
      dauer = null;
    }

    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: dauer == null
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: <Widget>[
              // Kleines Signal für den Zustand: Schlaf-Symbol auf Minze,
              // wach die Sonne auf Honig. Der Text daneben sagt dasselbe.
              Container(
                key: const Key('zustandssymbol'),
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: laufend == null ? f.highlight : f.tint,
                  borderRadius: BorderRadius.circular(Mh.radiusMd),
                ),
                child: MhSymbol(
                  laufend == null ? MhSymbole.sun : MhSymbole.sleep,
                  farbe: laufend == null ? f.onHighlight : f.onTint,
                ),
              ),
              const SizedBox(width: Mh.abstand3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      key: const Key('zustand'),
                      style: MhTypo.label.copyWith(color: f.textSecondary),
                    ),
                    if (dauer != null) ...<Widget>[
                      const SizedBox(height: Mh.abstand1),
                      Text(
                        dauer,
                        key: const Key('dauer'),
                        style: MhTypo.number.copyWith(color: f.textStrong),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Mh.abstand4),
          if (ueberfaellig)
            MhHinweis(
              'Der Schlaf läuft seit über 24 Stunden. Vermutlich fehlt das '
              'Ende.',
              key: const Key('ueberfaellig'),
              art: MhHinweisArt.warnung,
              aktionen: <Widget>[
                MhNebenKnopf(
                  'Ende eintragen',
                  groesse: MhKnopfGroesse.klein,
                  onPressed: onEndeEintragen,
                ),
                MhLoeschenKnopf(
                  'Eintrag löschen',
                  groesse: MhKnopfGroesse.klein,
                  onPressed: s.beschaeftigt ? null : onLoeschen,
                ),
              ],
            )
          else
            MhHauptKnopf(
              laufend == null ? 'Schläft jetzt' : 'Aufgewacht',
              key: const Key('hauptknopf'),
              groesse: MhKnopfGroesse.gross,
              voll: true,
              onPressed: s.beschaeftigt
                  ? null
                  : (laufend == null ? s.schlaeftJetzt : s.aufgewacht),
            ),
        ],
      ),
    );
  }
}

/// „Schlaf begonnen“ bzw. „Schlaf beendet“ mit dem Knopf „Rückgängig“.
class _RueckgaengigLeiste extends StatelessWidget {
  const _RueckgaengigLeiste({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Mh.abstand2),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Mh.abstand3,
        children: <Widget>[
          Text(
            state.rueckgaengig?.hinweis ?? '',
            style: MhTypo.small.copyWith(color: context.mh.textSecondary),
          ),
          MhLoeschenKnopf(
            'Rückgängig',
            symbol: MhSymbole.undo,
            groesse: MhKnopfGroesse.klein,
            onPressed: state.beschaeftigt ? null : state.rueckgaengigMachen,
          ),
        ],
      ),
    ),
  );
}

/// Die drei Zähler am laufenden Schlaf. Jeder Tipp speichert sofort.
class _Zaehler extends StatelessWidget {
  const _Zaehler({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final Eintrag? laufend = state.laufender;
    if (laufend == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const MhGruppenLabel('Unterbrechungen'),
        for (final Grund g in Grund.values) ...<Widget>[
          if (g != Grund.values.first) const SizedBox(height: Mh.abstand2),
          MhZaehler(
            name: g.anzeige,
            wert: laufend.zaehler(g),
            onAenderung: (int schritt) => state.zaehler(g, schritt),
          ),
        ],
      ],
    );
  }
}

/// „Heute 9 Std 40 Min · davon am Tag 2 Std 5 Min (2 Schläfchen)“ zwischen
/// zwei Haarlinien.
class _HeuteZeile extends StatelessWidget {
  const _HeuteZeile({required this.heute});

  final Heute heute;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final TextStyle stark = TextStyle(
      color: f.textStrong,
      fontWeight: MhTypo.mittel,
      fontFeatures: mhTabellenziffern,
    );
    return Container(
      key: const Key('heute'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: Mh.abstand6),
      padding: const EdgeInsets.symmetric(vertical: Mh.abstand4),
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: f.border)),
      ),
      child: Text.rich(
        heute.minuten <= 0
            ? const TextSpan(text: 'Heute noch kein Schlaf eingetragen')
            : TextSpan(
                children: <InlineSpan>[
                  const TextSpan(text: 'Heute '),
                  TextSpan(text: dauerText(heute.minuten), style: stark),
                  if (heute.tagMinuten > 0) ...<InlineSpan>[
                    const TextSpan(text: ' · davon am Tag '),
                    TextSpan(text: dauerText(heute.tagMinuten), style: stark),
                    TextSpan(text: ' (${heute.schlaefchen} Schläfchen)'),
                  ],
                ],
              ),
        style: MhTypo.small.copyWith(color: f.textSecondary),
      ),
    );
  }
}
