import 'package:material_ui/material_ui.dart';

import '../theme/mh_theme.dart';
import 'mh_symbol.dart';

// ── Segmentschalter ──────────────────────────────────────────────────────────

/// Segmentschalter für 2 bis 4 sich ausschließende Ansichten, zum Beispiel
/// „Eintragen | Verlauf“. Die Tippfläche ist die volle Höhe; die sichtbare
/// Form sitzt 3 eingerückt darin.
class MhSegmente extends StatelessWidget {
  const MhSegmente({
    super.key,
    required this.optionen,
    required this.gewaehlt,
    required this.onWahl,
    this.beschreibungen,
  });

  final List<String> optionen;
  final int gewaehlt;
  final ValueChanged<int> onWahl;

  /// Ausgeschriebene Namen für Vorleseprogramme, wenn die sichtbaren
  /// abgekürzt sind („7 T“ für „7 Tage“). Gleich lang wie [optionen].
  final List<String>? beschreibungen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: f.surfaceSubtle,
        border: Border.all(color: f.border),
        borderRadius: BorderRadius.circular(Mh.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < optionen.length; i++)
                Expanded(child: _segment(f, i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _segment(MhFarben f, int i) {
    final bool aktiv = i == gewaehlt;
    final List<String>? lang = beschreibungen;
    final String? beschreibung = lang != null && i < lang.length
        ? lang[i]
        : null;
    return Semantics(
      button: true,
      selected: aktiv,
      inMutuallyExclusiveGroup: true,
      label: beschreibung,
      excludeSemantics: beschreibung != null,
      onTap: beschreibung == null ? null : () => onWahl(i),
      child: InkWell(
        onTap: () => onWahl(i),
        borderRadius: BorderRadius.circular(7),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Mh.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: aktiv ? f.segmentOn : null,
                borderRadius: BorderRadius.circular(7),
                boxShadow: aktiv && !f.istDunkel
                    ? const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x0F1F2221),
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Mh.abstand2,
                    vertical: Mh.abstand1,
                  ),
                  child: Text(
                    optionen[i],
                    textAlign: TextAlign.center,
                    style: MhTypo.label.copyWith(
                      color: aktiv ? f.textStrong : f.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Karten, Listen, Gruppen ──────────────────────────────────────────────────

/// Karte: Fläche mit Haarlinie, ohne Schatten. Nur für Dinge, die ein eigenes
/// Objekt sind.
class MhKarte extends StatelessWidget {
  const MhKarte({
    super.key,
    required this.child,
    this.innen = const EdgeInsets.all(Mh.abstand4),
  });

  final Widget child;
  final EdgeInsetsGeometry innen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: f.surface,
        border: Border.all(color: f.border),
        borderRadius: BorderRadius.circular(Mh.radiusLg),
      ),
      child: Padding(padding: innen, child: child),
    );
  }
}

/// Haarlinie zwischen Listenzeilen und Abschnitten.
class MhTrennlinie extends StatelessWidget {
  const MhTrennlinie({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: Mh.linie, thickness: Mh.linie, color: context.mh.border);
}

/// Listenzeile: ab 52 hoch, optional Symbol links, Wert rechts und ein Pfeil,
/// wenn sie zu einer anderen Ansicht führt.
class MhListenZeile extends StatelessWidget {
  const MhListenZeile({
    super.key,
    required this.titel,
    this.untertitel,
    this.wert,
    this.symbol,
    this.pfeil = false,
    this.onTap,
  });

  final String titel;
  final String? untertitel;

  /// Kurzer Wert rechts („1.0.0“).
  final String? wert;
  final String? symbol;
  final bool pfeil;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final Widget zeile = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Mh.abstand3),
        child: Row(
          children: <Widget>[
            if (symbol != null) ...<Widget>[
              MhSymbol(symbol!, farbe: f.textSecondary),
              const SizedBox(width: Mh.abstand3),
            ],
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    titel,
                    style: MhTypo.bodyMittel.copyWith(color: f.textStrong),
                  ),
                  if (untertitel != null)
                    Text(
                      untertitel!,
                      style: MhTypo.small.copyWith(color: f.textSecondary),
                    ),
                ],
              ),
            ),
            if (wert != null) ...<Widget>[
              const SizedBox(width: Mh.abstand3),
              Flexible(
                flex: 2,
                child: Text(
                  wert!,
                  textAlign: TextAlign.end,
                  style: MhTypo.small.copyWith(
                    color: f.textSecondary,
                    fontFeatures: mhTabellenziffern,
                  ),
                ),
              ),
            ],
            if (pfeil) ...<Widget>[
              const SizedBox(width: Mh.abstand2),
              MhSymbol(
                MhSymbole.chevronRight,
                groesse: 18,
                farbe: f.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return zeile;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: zeile),
    );
  }
}

/// Gruppenlabel: Versalien in der dritten Textfarbe, optional mit einer
/// Aktion rechts. Reicht der Platz nicht (große Schrift), rutscht die Aktion
/// in die nächste Zeile.
class MhGruppenLabel extends StatelessWidget {
  const MhGruppenLabel(this.text, {super.key, this.rechts, this.oben = true});

  final String text;
  final Widget? rechts;

  /// Abstand zum Abschnitt davor.
  final bool oben;

  @override
  Widget build(BuildContext context) {
    final Widget label = Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: MhTypo.caption.copyWith(color: context.mh.textTertiary),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(
        top: oben ? Mh.abstand6 : 0,
        bottom: Mh.abstand2,
      ),
      child: rechts == null
          ? Align(alignment: AlignmentDirectional.centerStart, child: label)
          : SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Mh.abstand3,
                runSpacing: Mh.abstand1,
                children: <Widget>[label, rechts!],
              ),
            ),
    );
  }
}

/// Marke (Chip): Pille in `tint`, zum Beispiel „2× Stillen“.
class MhMarke extends StatelessWidget {
  const MhMarke(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return DecoratedBox(
      decoration: ShapeDecoration(color: f.tint, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(text, style: MhTypo.marke.copyWith(color: f.onTint)),
      ),
    );
  }
}

// ── Meldungen ────────────────────────────────────────────────────────────────

enum MhHinweisArt { info, erfolg, warnung, fehler }

/// Meldungsleiste: getönte Fläche, Symbol in der Farbe der Bedeutung, Text in
/// Textfarbe. Optional Knöpfe darunter und ein Kreuz zum Schließen.
class MhHinweis extends StatelessWidget {
  const MhHinweis(
    this.text, {
    super.key,
    this.titel,
    this.art = MhHinweisArt.info,
    this.symbol,
    this.aktionen = const <Widget>[],
    this.onSchliessen,
  });

  final String text;
  final String? titel;
  final MhHinweisArt art;

  /// Ohne Angabe das Symbol der [art].
  final String? symbol;
  final List<Widget> aktionen;
  final VoidCallback? onSchliessen;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final (Color grund, Color vorne, String zeichen) = switch (art) {
      MhHinweisArt.info => (f.infoBg, f.infoFg, MhSymbole.info),
      MhHinweisArt.erfolg => (f.successBg, f.successFg, MhSymbole.check),
      MhHinweisArt.warnung => (f.warningBg, f.warningFg, MhSymbole.alert),
      MhHinweisArt.fehler => (f.errorBg, f.errorFg, MhSymbole.alert),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: grund,
          borderRadius: BorderRadius.circular(Mh.radiusMd),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Mh.abstand4,
            onSchliessen == null ? Mh.abstand3 : 0,
            onSchliessen == null ? Mh.abstand4 : 0,
            Mh.abstand3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.only(
                  top: onSchliessen == null ? 1 : Mh.abstand3 + 1,
                ),
                child: MhSymbol(symbol ?? zeichen, farbe: vorne),
              ),
              const SizedBox(width: Mh.abstand3),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: onSchliessen == null ? 0 : Mh.abstand3,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (titel != null)
                        Text(
                          titel!,
                          style: MhTypo.label.copyWith(color: f.textStrong),
                        ),
                      Text(text, style: MhTypo.small.copyWith(color: f.text)),
                      if (aktionen.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Mh.abstand2),
                          child: Wrap(
                            spacing: Mh.abstand2,
                            runSpacing: Mh.abstand1,
                            children: aktionen,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (onSchliessen != null)
                MhSymbolKnopf(
                  MhSymbole.close,
                  beschreibung: 'Meldung schließen',
                  onPressed: onSchliessen,
                  farbe: f.text,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Leerzustand: zentriert, Nebentext, ein Satz.
class MhLeer extends StatelessWidget {
  const MhLeer(this.text, {super.key, this.aktion});

  final String text;
  final Widget? aktion;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Mh.abstand4,
      vertical: Mh.abstand8,
    ),
    child: Column(
      children: <Widget>[
        Text(
          text,
          textAlign: TextAlign.center,
          style: MhTypo.small.copyWith(color: context.mh.textSecondary),
        ),
        if (aktion != null) ...<Widget>[
          const SizedBox(height: Mh.abstand2),
          aktion!,
        ],
      ],
    ),
  );
}

/// Ladeanzeige: dünner Kreis in `primary`.
class MhLaden extends StatelessWidget {
  const MhLaden({super.key, this.beschreibung = 'Wird geladen'});

  final String beschreibung;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Mh.abstand6),
      child: SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          semanticsLabel: beschreibung,
        ),
      ),
    ),
  );
}

// ── Auswahl und Schalter ─────────────────────────────────────────────────────

/// Auswahlzeile mit Optionsfeld: Titel, Nebentext, die ganze Zeile ist
/// tippbar (Betriebsart, Anmeldung).
class MhAuswahlZeile extends StatelessWidget {
  const MhAuswahlZeile({
    super.key,
    required this.titel,
    required this.gewaehlt,
    required this.onWahl,
    this.untertitel,
  });

  final String titel;
  final String? untertitel;
  final bool gewaehlt;
  final VoidCallback? onWahl;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: gewaehlt,
      child: InkWell(
        onTap: onWahl,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Mh.abstand2),
            child: Row(
              children: <Widget>[
                _Optionsfeld(gewaehlt: gewaehlt),
                const SizedBox(width: Mh.abstand3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        titel,
                        style: MhTypo.bodyMittel.copyWith(color: f.textStrong),
                      ),
                      if (untertitel != null)
                        Text(
                          untertitel!,
                          style: MhTypo.small.copyWith(color: f.textSecondary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Optionsfeld extends StatelessWidget {
  const _Optionsfeld({required this.gewaehlt});

  final bool gewaehlt;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: gewaehlt ? f.primary : f.textTertiary,
          width: 2,
        ),
      ),
      child: gewaehlt
          ? Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: f.primary,
              ),
            )
          : null,
    );
  }
}

/// Zeile mit Schalter: Die ganze Zeile ist tippbar, optional Symbol links und
/// Nebentext unter dem Titel.
class MhSchalterZeile extends StatelessWidget {
  const MhSchalterZeile({
    super.key,
    required this.titel,
    required this.an,
    required this.onWechsel,
    this.untertitel,
    this.symbol,
  });

  final String titel;
  final String? untertitel;
  final bool an;
  final ValueChanged<bool>? onWechsel;
  final String? symbol;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return MergeSemantics(
      child: InkWell(
        onTap: onWechsel == null ? null : () => onWechsel!(!an),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Mh.abstand2),
            child: Row(
              children: <Widget>[
                if (symbol != null) ...<Widget>[
                  MhSymbol(symbol!, farbe: f.textSecondary),
                  const SizedBox(width: Mh.abstand3),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        titel,
                        style: MhTypo.bodyMittel.copyWith(color: f.textStrong),
                      ),
                      if (untertitel != null)
                        Text(
                          untertitel!,
                          style: MhTypo.small.copyWith(color: f.textSecondary),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: Mh.abstand3),
                Switch(value: an, onChanged: onWechsel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
