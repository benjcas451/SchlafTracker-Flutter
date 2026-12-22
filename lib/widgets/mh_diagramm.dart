import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/verlauf.dart';
import '../theme/mh_theme.dart';
import '../util/verlauf_mass.dart';
import 'mh_bausteine.dart';
import 'mh_diagramm_maler.dart';
import 'mh_knoepfe.dart';
import 'mh_symbol.dart';

// Ansicht „Verlauf“ – Zeichnen (Guide, Abschnitt „Diagramme“), übertragen aus
// `MhDiagramm.kt`. Gezeichnet wird, was in der Antwort steht, in der
// Reihenfolge von `diagramme[]`, mit Titeln, Namen und Einheiten vom Server.
// Farben nur über die Tokens `data-1` bis `data-6`.

/// Kurze Beschriftung eines Zeitraums im Schalter.
String mhZeitraumName(String schluessel) => switch (schluessel) {
  '7t' => '7 T',
  '30t' => '30 T',
  '6m' => '6 M',
  '1j' => '1 J',
  'alles' => 'Alles',
  _ => schluessel,
};

/// Ausgeschrieben, für Vorleseprogramme.
String mhZeitraumLang(String schluessel) => switch (schluessel) {
  '7t' => '7 Tage',
  '30t' => '30 Tage',
  '6m' => '6 Monate',
  '1j' => '1 Jahr',
  'alles' => 'Alles',
  _ => schluessel,
};

/// Zeitraum-Schalter (7 T · 30 T · 6 M · 1 J).
class MhVerlaufSchalter extends StatelessWidget {
  const MhVerlaufSchalter({
    super.key,
    required this.zeitraeume,
    required this.gewaehlt,
    required this.onWahl,
  });

  final List<String> zeitraeume;
  final String gewaehlt;
  final ValueChanged<String> onWahl;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Zeitraum',
    child: MhSegmente(
      optionen: <String>[for (final String z in zeitraeume) mhZeitraumName(z)],
      beschreibungen: <String>[
        for (final String z in zeitraeume) mhZeitraumLang(z),
      ],
      gewaehlt: math.max(0, zeitraeume.indexOf(gewaehlt)),
      onWahl: (int i) => onWahl(zeitraeume[i]),
    ),
  );
}

/// Kennzahlen und alle Diagramme einer Antwort. Unbekannte Arten werden
/// übersprungen (der Vertrag wächst nur additiv). Hat kein Diagramm etwas zu
/// zeigen, steht ein Satz statt leerer Achsen.
class MhVerlauf extends StatelessWidget {
  const MhVerlauf(this.verlauf, {super.key});

  final Verlauf verlauf;

  /// Über den Diagrammen stehen höchstens drei Kennzahlen.
  static const int _kennzahlen = 3;

  @override
  Widget build(BuildContext context) {
    final List<VerlaufDiagramm> bekannte = <VerlaufDiagramm>[
      for (final VerlaufDiagramm d in verlauf.diagramme)
        if (d.bekannt) d,
    ];
    if (bekannte.every(VerlaufMass.istLeer)) return const _NochNichts();
    final List<VerlaufKennzahl> kennzahlen = verlauf.zusammenfassung
        .take(_kennzahlen)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (kennzahlen.isNotEmpty) _Kennzahlen(kennzahlen),
        for (int i = 0; i < bekannte.length; i++) ...<Widget>[
          const SizedBox(height: Mh.abstand8),
          MhDiagramm(
            // Anderer Zeitraum, andere Tabelle: Aufgeklapptes klappt zu.
            key: ValueKey<String>('${verlauf.zeitraum}/$i/${bekannte[i].id}'),
            diagramm: bekannte[i],
            verlauf: verlauf,
          ),
        ],
      ],
    );
  }
}

/// Leerer Zustand der ganzen Ansicht.
class _NochNichts extends StatelessWidget {
  const _NochNichts();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Mh.abstand8),
    child: Column(
      children: <Widget>[
        MhSymbol(MhSymbole.chart, groesse: 32, farbe: context.mh.textTertiary),
        const MhLeer('In diesem Zeitraum gibt es noch keine Daten.'),
      ],
    ),
  );
}

class _Kennzahlen extends StatelessWidget {
  const _Kennzahlen(this.kennzahlen);

  final List<VerlaufKennzahl> kennzahlen;

  /// Ohne Wert steht nur ein Strich, ohne Einheit.
  static bool _hatWert(VerlaufKennzahl k) =>
      VerlaufMass.kennzahl(k.wert) != '–';

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    return Wrap(
      key: const Key('kennzahlen'),
      spacing: Mh.abstand5,
      runSpacing: Mh.abstand3,
      children: <Widget>[
        for (final VerlaufKennzahl k in kennzahlen)
          Semantics(
            container: true,
            label: <String>[
              '${k.name}:',
              if (_hatWert(k)) VerlaufMass.kennzahl(k.wert) else 'kein Wert',
              if (_hatWert(k) && k.einheit.isNotEmpty) k.einheit,
            ].join(' '),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 92),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            VerlaufMass.kennzahl(k.wert),
                            style: MhTypo.number.copyWith(color: f.textStrong),
                          ),
                        ),
                        if (_hatWert(k) && k.einheit.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 2),
                          Text(
                            k.einheit,
                            style: MhTypo.small.copyWith(
                              color: f.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      k.name,
                      style: MhTypo.small.copyWith(color: f.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Ein Diagramm mit Titel: Balken, Kurve oder Ring, darunter Legende und
/// „Werte als Tabelle“. Ohne Werte steht ein Satz.
class MhDiagramm extends StatelessWidget {
  const MhDiagramm({super.key, required this.diagramm, required this.verlauf});

  final VerlaufDiagramm diagramm;

  /// Die Antwort, aus der das Diagramm stammt (Achse, `von` und `bis`).
  final Verlauf verlauf;

  @override
  Widget build(BuildContext context) {
    final VerlaufDiagramm d = diagramm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            d.titel,
            style: MhTypo.h3.copyWith(color: context.mh.textStrong),
          ),
        ),
        const SizedBox(height: Mh.abstand2),
        if (!d.bekannt)
          const SizedBox.shrink()
        else if (VerlaufMass.istLeer(d))
          const MhLeer('Noch keine Werte in diesem Zeitraum')
        else if (d.art == VerlaufArt.kreis)
          _Ring(d, verlauf)
        else ...<Widget>[
          if (d.zeitgetreu) _Zeitkurve(d, verlauf) else _Gebuendelt(d, verlauf),
          _Legende(d),
          _Tabelle(d, verlauf),
        ],
      ],
    );
  }
}

// ── Vorlesetext ──────────────────────────────────────────────────────────────

String _laeuftNoch(VerlaufAchse a) =>
    a.teilweise ? '${a.lang} (läuft noch)' : a.lang;

String _lang(Verlauf v, int i) =>
    i < v.achse.length ? _laeuftNoch(v.achse[i]) : '';

/// Werte aller Reihen eines Bündels: „Nacht 10,9 Std., Tag 3,5 Std.“; bei
/// einer einzigen Reihe nur der Wert.
String _buendelWerte(VerlaufDiagramm d, int i) => <String>[
  for (final VerlaufReihe r in d.reihen)
    <String>[
      if (d.reihen.length > 1) r.name,
      VerlaufMass.zahl(i < r.werte.length ? r.werte[i] : null, d.einheit),
    ].join(' '),
].join(', ');

/// Schließt mit einem Punkt, auch wenn die Einheit („Std.“) schon einen hat.
String _satz(String text) => text.endsWith('.') ? text : '$text.';

/// Titel und Kernaussage eines Diagramms für Vorleseprogramme. Die einzelnen
/// Werte stehen in der Tabelle darunter.
String diagrammAnsage(VerlaufDiagramm d, Verlauf v) {
  if (d.art == VerlaufArt.kreis) {
    final double summe = d.segmente.fold(
      0,
      (double s, VerlaufSegment e) => s + e.wert,
    );
    return '${d.titel}: ${<String>[for (final VerlaufSegment s in d.segmente) '${s.name} ${VerlaufMass.zahl(s.wert, d.einheit)}, ${VerlaufMass.prozent(s.wert, summe)}'].join('; ')}';
  }
  if (d.zeitgetreu) {
    final List<(VerlaufReihe, VerlaufPunkt)> punkte =
        <(VerlaufReihe, VerlaufPunkt)>[
          for (final VerlaufReihe r in d.reihen)
            for (final VerlaufPunkt p in r.punkte) (r, p),
        ];
    if (punkte.isEmpty) return d.titel;
    final (VerlaufReihe reihe, VerlaufPunkt letzter) = punkte.reduce(
      ((VerlaufReihe, VerlaufPunkt) a, (VerlaufReihe, VerlaufPunkt) b) =>
          b.$2.t.compareTo(a.$2.t) >= 0 ? b : a,
    );
    final String erster = punkte
        .map(((VerlaufReihe, VerlaufPunkt) e) => e.$2.t)
        .reduce((String a, String b) => a.compareTo(b) <= 0 ? a : b);
    return <String>[
      d.titel,
      '${punkte.length == 1 ? 'Ein Messwert' : '${punkte.length} Messwerte'} '
          'seit ${VerlaufMass.datumText(erster)}',
      'Zuletzt ${VerlaufMass.datumText(letzter.t)}: '
          '${reihe.name} ${VerlaufMass.zahl(letzter.w, d.einheit)}',
    ].map(_satz).join(' ');
  }

  final bool gestapelt = d.art == VerlaufArt.balken && d.gestapelt;
  final int anzahl = v.achse.length;
  int? letztes;
  int? hoechstes;
  double hoechstwert = double.negativeInfinity;
  for (int i = 0; i < anzahl; i++) {
    double? wert;
    for (final VerlaufReihe r in d.reihen) {
      final double? w = i < r.werte.length ? r.werte[i] : null;
      if (w == null) continue;
      wert = wert == null ? w : (gestapelt ? wert + w : math.max(wert, w));
    }
    if (wert == null) continue;
    letztes = i;
    if (wert > hoechstwert) {
      hoechstwert = wert;
      hoechstes = i;
    }
  }
  if (letztes == null || hoechstes == null) return d.titel;
  final String bereich = anzahl == 1
      ? v.achse.first.lang
      : '${v.achse.first.lang} bis ${v.achse.last.lang}';
  final String gesamt = gestapelt && d.reihen.length > 1
      ? ', zusammen ${VerlaufMass.zahl(hoechstwert, d.einheit)}'
      : '';
  return <String>[
    d.titel,
    bereich,
    'Höchster Wert ${_lang(v, hoechstes)}: '
        '${_buendelWerte(d, hoechstes)}$gesamt',
    'Zuletzt ${_lang(v, letztes)}: ${_buendelWerte(d, letztes)}',
  ].map(_satz).join(' ');
}

const String _tabellenHinweis = 'Alle Werte stehen darunter als Tabelle.';

// ── Hinweis beim Antippen ────────────────────────────────────────────────────

class _Punkt extends StatelessWidget {
  const _Punkt(this.farbe, {this.groesse = 10});

  final Color farbe;
  final double groesse;

  @override
  Widget build(BuildContext context) => Container(
    width: groesse,
    height: groesse,
    decoration: BoxDecoration(color: farbe, shape: BoxShape.circle),
  );
}

/// Schwebender Hinweis neben der angetippten Stelle, nicht darüber.
class _HinweisKarte extends StatelessWidget {
  const _HinweisKarte({
    required this.schluessel,
    required this.titel,
    required this.zeilen,
    required this.links,
    required this.achse,
    required this.breite,
    this.gesamt,
  });

  /// `id` des Diagramms.
  final String schluessel;

  final String titel;

  /// Farbe, Name und Wert je Reihe.
  final List<(Color, String, String)> zeilen;
  final String? gesamt;

  /// Die Karte steht links (die Stelle liegt in der rechten Hälfte).
  final bool links;

  /// Breite der y-Achse: So weit rückt die Karte ein, damit sie deren Zahlen
  /// nicht verdeckt.
  final double achse;

  /// Breite des Diagramms.
  final double breite;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final double schrift = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, 1.6);
    final double innen = links ? achse + Mh.abstand1 : Mh.abstand2;
    final TextStyle klein = MhTypo.marke.copyWith(
      fontFeatures: mhTabellenziffern,
    );
    return Align(
      alignment: links ? Alignment.topLeft : Alignment.topRight,
      child: Padding(
        padding: EdgeInsets.only(left: innen, right: Mh.abstand2),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(
              120,
              math.min(220 * schrift, breite - innen - Mh.abstand2),
            ),
          ),
          // Tipps gehen durch die Karte hindurch an das Diagramm.
          child: IgnorePointer(
            child: Semantics(
              key: ValueKey<String>('hinweis-$schluessel'),
              container: true,
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: f.surfaceRaised,
                  border: Border.all(color: f.border),
                  borderRadius: BorderRadius.circular(Mh.radiusMd),
                  boxShadow: f.istDunkel
                      ? null
                      : const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x0F1F2221),
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                          BoxShadow(
                            color: Color(0x141F2221),
                            offset: Offset(0, 6),
                            blurRadius: 20,
                          ),
                        ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Mh.abstand3,
                    vertical: Mh.abstand2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        titel,
                        style: MhTypo.label.copyWith(color: f.textStrong),
                      ),
                      for (final (Color farbe, String name, String wert)
                          in zeilen)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              _Punkt(farbe, groesse: 8),
                              const SizedBox(width: 6),
                              // Name und Wert in einem Text: Wird es eng,
                              // bricht er zwischen Wörtern um, und Zahl und
                              // Einheit bleiben beisammen.
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    style: klein.copyWith(
                                      color: f.textSecondary,
                                    ),
                                    children: <InlineSpan>[
                                      TextSpan(text: '$name '),
                                      TextSpan(
                                        text: wert.replaceAll(' ', '\u00A0'),
                                        style: TextStyle(color: f.textStrong),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (gesamt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Gesamt $gesamt',
                            style: klein.copyWith(color: f.textSecondary),
                          ),
                        ),
                    ],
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

/// Zeichenfläche mit Vorlesetext; ein Tipp meldet seine Stelle.
class _Flaeche extends StatelessWidget {
  const _Flaeche({
    required this.schluessel,
    required this.ansage,
    required this.groesse,
    required this.maler,
    required this.onTipp,
  });

  final String schluessel;
  final String ansage;
  final Size groesse;
  final CustomPainter maler;
  final ValueChanged<Offset> onTipp;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    image: true,
    label: ansage,
    hint: _tabellenHinweis,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Vorleseprogramme nutzen die Tabelle statt einzelner Tipps.
      excludeFromSemantics: true,
      onTapUp: (TapUpDetails tipp) => onTipp(tipp.localPosition),
      child: CustomPaint(
        key: ValueKey<String>('diagramm-$schluessel'),
        size: groesse,
        painter: maler,
      ),
    ),
  );
}

/// Breite, die dem Diagramm zur Verfügung steht.
double _breite(BoxConstraints grenzen) =>
    grenzen.maxWidth.isFinite ? grenzen.maxWidth : 320;

// ── Balken und gebündelte Kurve ──────────────────────────────────────────────

class _Gebuendelt extends StatefulWidget {
  const _Gebuendelt(this.diagramm, this.verlauf);

  final VerlaufDiagramm diagramm;
  final Verlauf verlauf;

  @override
  State<_Gebuendelt> createState() => _GebuendeltState();
}

class _GebuendeltState extends State<_Gebuendelt> {
  int? _wahl;

  @override
  void didUpdateWidget(_Gebuendelt alt) {
    super.didUpdateWidget(alt);
    // Neue Antwort: Die angetippte Stelle gilt nicht mehr.
    if (!identical(alt.diagramm, widget.diagramm)) _wahl = null;
  }

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final VerlaufDiagramm d = widget.diagramm;
    final Verlauf v = widget.verlauf;
    final GebuendeltPlan plan = GebuendeltPlan(
      d,
      v.achse,
      DiagrammStil.von(context),
    );
    final List<Color> farben = <Color>[
      for (final VerlaufReihe r in d.reihen) f.daten(r.farbe),
    ];
    final int? gemerkt = _wahl;
    final int? wahl = gemerkt != null && gemerkt < plan.anzahl ? gemerkt : null;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints grenzen) {
        final Size groesse = Size(_breite(grenzen), plan.hoehe);
        return Stack(
          children: <Widget>[
            _Flaeche(
              schluessel: d.id,
              ansage: diagrammAnsage(d, v),
              groesse: groesse,
              maler: GebuendeltMaler(plan: plan, farben: farben, wahl: wahl),
              onTipp: (Offset ort) {
                final int? i = plan.buendelBei(groesse, ort.dx);
                // Ein zweiter Tipp auf dieselbe Stelle schließt den Hinweis.
                setState(() => _wahl = i == _wahl ? null : i);
              },
            ),
            if (wahl != null)
              _HinweisKarte(
                schluessel: d.id,
                titel: _lang(v, wahl),
                zeilen: <(Color, String, String)>[
                  for (int r = 0; r < d.reihen.length; r++)
                    (
                      farben[r],
                      d.reihen[r].name,
                      VerlaufMass.zahl(plan.wert(r, wahl), d.einheit),
                    ),
                ],
                gesamt: plan.gestapelt && d.reihen.length > 1
                    ? VerlaufMass.zahl(plan.summe(wahl), d.einheit)
                    : null,
                links: wahl >= plan.anzahl / 2,
                achse: plan.links,
                breite: groesse.width,
              ),
          ],
        );
      },
    );
  }
}

// ── Zeitgetreue Kurve (Messwerte) ────────────────────────────────────────────

class _Zeitkurve extends StatefulWidget {
  const _Zeitkurve(this.diagramm, this.verlauf);

  final VerlaufDiagramm diagramm;
  final Verlauf verlauf;

  @override
  State<_Zeitkurve> createState() => _ZeitkurveState();
}

class _ZeitkurveState extends State<_Zeitkurve> {
  int? _wahl;

  @override
  void didUpdateWidget(_Zeitkurve alt) {
    super.didUpdateWidget(alt);
    if (!identical(alt.diagramm, widget.diagramm)) _wahl = null;
  }

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final VerlaufDiagramm d = widget.diagramm;
    final Verlauf v = widget.verlauf;
    final ZeitkurvePlan plan = ZeitkurvePlan(
      d,
      v.von,
      v.bis,
      DiagrammStil.von(context),
    );
    final List<Color> farben = <Color>[
      for (final VerlaufReihe r in d.reihen) f.daten(r.farbe),
    ];
    final int? gemerkt = _wahl;
    final int? wahl = gemerkt != null && gemerkt < plan.punkte.length
        ? gemerkt
        : null;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints grenzen) {
        final Size groesse = Size(_breite(grenzen), plan.hoehe);
        return Stack(
          children: <Widget>[
            _Flaeche(
              schluessel: d.id,
              ansage: diagrammAnsage(d, v),
              groesse: groesse,
              maler: ZeitkurveMaler(plan: plan, farben: farben, wahl: wahl),
              onTipp: (Offset ort) {
                final int? i = plan.punktBei(groesse, ort);
                setState(() => _wahl = i == _wahl ? null : i);
              },
            ),
            if (wahl != null)
              _HinweisKarte(
                schluessel: d.id,
                titel: VerlaufMass.datumText(plan.punkte[wahl].punkt.t),
                zeilen: <(Color, String, String)>[
                  (
                    farben[plan.punkte[wahl].reihe],
                    d.reihen[plan.punkte[wahl].reihe].name,
                    VerlaufMass.zahl(plan.punkte[wahl].punkt.w, d.einheit),
                  ),
                ],
                links: plan.anteil(plan.punkte[wahl].tage) >= 0.5,
                achse: plan.links,
                breite: groesse.width,
              ),
          ],
        );
      },
    );
  }
}

// ── Ring ─────────────────────────────────────────────────────────────────────

class _Ring extends StatelessWidget {
  const _Ring(this.diagramm, this.verlauf);

  final VerlaufDiagramm diagramm;
  final Verlauf verlauf;

  static const double _groesse = 160;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final VerlaufDiagramm d = diagramm;
    final List<Color> farben = <Color>[
      for (final VerlaufSegment s in d.segmente) f.daten(s.farbe),
    ];
    final double summe = d.segmente.fold(
      0,
      (double s, VerlaufSegment e) => s + e.wert,
    );
    final String summeText = VerlaufMass.zahl(summe);

    final Widget ring = Semantics(
      container: true,
      image: true,
      label: diagrammAnsage(d, verlauf),
      child: SizedBox.square(
        dimension: _groesse,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            CustomPaint(
              key: ValueKey<String>('diagramm-${d.id}'),
              size: const Size.square(_groesse),
              painter: RingMaler(
                werte: <double>[
                  for (final VerlaufSegment s in d.segmente) s.wert,
                ],
                farben: farben,
              ),
            ),
            // Die Mitte hat eine feste Größe: Die Schrift wächst hier nicht
            // mit, sonst ragte sie in den Ring. Die Legende daneben wächst.
            ExcludeSemantics(
              child: SizedBox(
                width: _groesse * 60 / 110 - 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        summeText,
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: MhTypo.number.copyWith(
                          fontSize: summeText.length > 5 ? 18 : 26,
                          letterSpacing: 0,
                          color: f.textStrong,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        d.einheit.isEmpty ? 'gesamt' : d.einheit,
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: MhTypo.marke.copyWith(
                          fontSize: 12,
                          color: f.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final TextStyle zahl = MhTypo.small.copyWith(
      fontFeatures: mhTabellenziffern,
    );
    final Widget legende = Column(
      key: ValueKey<String>('legende-${d.id}'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < d.segmente.length; i++)
          MergeSemantics(
            child: Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : Mh.abstand2),
              child: Row(
                children: <Widget>[
                  _Punkt(farben[i]),
                  const SizedBox(width: Mh.abstand2),
                  Expanded(
                    child: Text(
                      d.segmente[i].name,
                      style: MhTypo.small.copyWith(color: f.text),
                    ),
                  ),
                  const SizedBox(width: Mh.abstand2),
                  Text(
                    VerlaufMass.zahl(d.segmente[i].wert, d.einheit),
                    style: zahl.copyWith(color: f.textStrong),
                  ),
                  const SizedBox(width: Mh.abstand2),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44),
                    child: Text(
                      VerlaufMass.prozent(d.segmente[i].wert, summe),
                      textAlign: TextAlign.end,
                      style: zahl.copyWith(color: f.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    final bool grosseSchrift = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final bool langeNamen = d.segmente.any(
      (VerlaufSegment s) => s.name.length > 14,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints grenzen) {
        // Ring links, Legende rechts; schmal, mit großer Schrift oder langen
        // Namen untereinander, damit Namen nicht mitten im Wort umbrechen.
        if (_breite(grenzen) >= 340 && !grosseSchrift && !langeNamen) {
          return Row(
            children: <Widget>[
              ring,
              const SizedBox(width: Mh.abstand5),
              Expanded(child: legende),
            ],
          );
        }
        return Column(
          children: <Widget>[
            ring,
            const SizedBox(height: Mh.abstand4),
            legende,
          ],
        );
      },
    );
  }
}

// ── Legende und Tabelle ──────────────────────────────────────────────────────

class _LegendenEintrag extends StatelessWidget {
  const _LegendenEintrag(this.zeichen, this.name);

  final Widget zeichen;
  final String name;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      zeichen,
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          name,
          style: MhTypo.marke.copyWith(color: context.mh.textSecondary),
        ),
      ),
    ],
  );
}

/// Zeichnet das Muster der Hilfslinie in die Legende.
class _StrichMaler extends CustomPainter {
  const _StrichMaler(this.farbe);

  final Color farbe;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint strich = Paint()
      ..color = farbe
      ..strokeWidth = 1;
    final double y = size.height / 2;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        strich,
      );
    }
  }

  @override
  bool shouldRepaint(_StrichMaler alt) => alt.farbe != farbe;
}

class _Legende extends StatelessWidget {
  const _Legende(this.diagramm);

  final VerlaufDiagramm diagramm;

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final VerlaufDiagramm d = diagramm;
    final VerlaufLinie? linie = d.linie;
    // Eine einzelne Reihe ohne Besonderheit braucht keine Legende: Der Titel
    // sagt es schon.
    if (d.reihen.length <= 1 &&
        linie == null &&
        (d.reihen.isEmpty || d.reihen.first.hervorhebenName == null)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: Mh.abstand2),
      child: Wrap(
        key: ValueKey<String>('legende-${d.id}'),
        spacing: Mh.abstand4,
        runSpacing: Mh.abstand1,
        children: <Widget>[
          for (final VerlaufReihe r in d.reihen) ...<Widget>[
            _LegendenEintrag(
              _Punkt(f.daten(r.farbe)),
              r.hervorhebenName ?? r.name,
            ),
            // Hervorgehobene Balken sind kräftig, alle anderen zurückgenommen.
            if (r.hervorhebenName != null)
              _LegendenEintrag(
                _Punkt(f.daten(r.farbe).withValues(alpha: 0.45)),
                'sonst',
              ),
          ],
          if (linie != null)
            _LegendenEintrag(
              CustomPaint(
                size: const Size(16, 8),
                painter: _StrichMaler(f.textTertiary),
              ),
              linie.name.contains(VerlaufMass.zahl(linie.wert))
                  ? linie.name
                  : '${linie.name} ${VerlaufMass.zahl(linie.wert, d.einheit)}',
            ),
        ],
      ),
    );
  }
}

/// „Werte als Tabelle“ zum Aufklappen: zum Nachlesen und als lesbare Fassung
/// für Vorleseprogramme.
class _Tabelle extends StatefulWidget {
  const _Tabelle(this.diagramm, this.verlauf);

  final VerlaufDiagramm diagramm;
  final Verlauf verlauf;

  @override
  State<_Tabelle> createState() => _TabelleState();
}

class _TabelleState extends State<_Tabelle> {
  bool _offen = false;

  /// Zeilen: Zeitangabe und je Reihe Name und Wert.
  List<(String, List<(String, String)>)> get _zeilen {
    final VerlaufDiagramm d = widget.diagramm;
    if (d.zeitgetreu) {
      return <(String, List<(String, String)>)>[
        for (final VerlaufReihe r in d.reihen)
          for (final VerlaufPunkt p in r.punkte)
            (
              VerlaufMass.datumText(p.t),
              <(String, String)>[(r.name, VerlaufMass.zahl(p.w, d.einheit))],
            ),
      ];
    }
    final List<VerlaufAchse> achse = widget.verlauf.achse;
    return <(String, List<(String, String)>)>[
      for (int i = 0; i < achse.length; i++)
        (
          _laeuftNoch(achse[i]),
          <(String, String)>[
            for (final VerlaufReihe r in d.reihen)
              (
                r.name,
                VerlaufMass.zahl(
                  i < r.werte.length ? r.werte[i] : null,
                  d.einheit,
                ),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final MhFarben f = context.mh;
    final VerlaufDiagramm d = widget.diagramm;
    final bool einzeln = d.reihen.length == 1;
    final TextStyle zahl = MhTypo.small.copyWith(
      color: f.textStrong,
      fontFeatures: mhTabellenziffern,
    );
    final List<(String, List<(String, String)>)> zeilen = _offen
        ? _zeilen
        : const <(String, List<(String, String)>)>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: AlignmentDirectional.centerStart,
          // Der Knopf hat innen 12 Rand; so steht sein Symbol bündig unter
          // dem Titel.
          child: Transform.translate(
            offset: const Offset(-Mh.abstand3, 0),
            child: MergeSemantics(
              child: Semantics(
                expanded: _offen,
                child: MhTextKnopf(
                  _offen ? 'Tabelle ausblenden' : 'Werte als Tabelle',
                  key: ValueKey<String>('tabelle-knopf-${d.id}'),
                  symbol: _offen ? MhSymbole.chevronUp : MhSymbole.chevronDown,
                  onPressed: () => setState(() => _offen = !_offen),
                ),
              ),
            ),
          ),
        ),
        if (_offen)
          Column(
            key: ValueKey<String>('tabelle-${d.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < zeilen.length; i++) ...<Widget>[
                if (i > 0) const MhTrennlinie(),
                MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Mh.abstand2),
                    child: einzeln
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  zeilen[i].$1,
                                  style: MhTypo.small.copyWith(color: f.text),
                                ),
                              ),
                              const SizedBox(width: Mh.abstand3),
                              Text(zeilen[i].$2.first.$2, style: zahl),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                zeilen[i].$1,
                                style: MhTypo.small.copyWith(color: f.text),
                              ),
                              Wrap(
                                spacing: Mh.abstand3,
                                children: <Widget>[
                                  for (final (String name, String wert)
                                      in zeilen[i].$2)
                                    Text(
                                      '$name $wert',
                                      style: MhTypo.marke.copyWith(
                                        color: f.textSecondary,
                                        fontFeatures: mhTabellenziffern,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
