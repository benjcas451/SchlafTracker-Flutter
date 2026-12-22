import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/verlauf.dart';
import '../theme/mh_theme.dart';
import '../util/verlauf_mass.dart';

/// Maße und Zeichner der Diagramme im Verlauf (Guide, Abschnitt
/// „Diagramme“), übertragen aus `MhDiagramm.kt`. Gezeichnet wird mit
/// `CustomPainter`, ohne Diagramm-Bibliothek, ohne Animation.
///
/// Ein „Plan“ legt fest, wo was liegt (Skala, Breite der y-Achse, Höhe). Ihn
/// teilen sich der Zeichner und die Ansicht, die Tipps einer Stelle zuordnet.

/// Farben und Schrift, die alle Diagramme teilen.
@immutable
class DiagrammStil {
  const DiagrammStil({
    required this.achse,
    required this.hilfslinie,
    required this.gitter,
    required this.grund,
    required this.auswahl,
    required this.schrift,
  });

  /// Aus dem Theme: Gitter in `border`, Achsentext 11 in `text-secondary`,
  /// Hilfslinien in `text-tertiary`.
  factory DiagrammStil.von(BuildContext context) {
    final MhFarben f = context.mh;
    return DiagrammStil(
      achse: f.textSecondary,
      hilfslinie: f.textTertiary,
      gitter: f.border,
      grund: f.bg,
      auswahl: f.surfaceSubtle,
      schrift: MediaQuery.textScalerOf(context),
    );
  }

  final Color achse;
  final Color hilfslinie;
  final Color gitter;

  /// Grundfarbe der Seite: das Innere der Punkte einer Kurve.
  final Color grund;

  /// Fläche hinter dem angetippten Bündel.
  final Color auswahl;

  /// Die Achsentexte wachsen mit der Schriftgröße des Geräts.
  final TextScaler schrift;

  TextStyle get achsText => MhTypo.marke.copyWith(
    fontSize: 11,
    color: achse,
    fontFeatures: mhTabellenziffern,
  );

  TextStyle get linienText => achsText.copyWith(color: hilfslinie);

  @override
  bool operator ==(Object other) =>
      other is DiagrammStil &&
      other.achse == achse &&
      other.hilfslinie == hilfslinie &&
      other.gitter == gitter &&
      other.grund == grund &&
      other.auswahl == auswahl &&
      other.schrift == schrift;

  @override
  int get hashCode =>
      Object.hash(achse, hilfslinie, gitter, grund, auswahl, schrift);
}

TextPainter _text(String text, TextStyle stil, TextScaler schrift) =>
    TextPainter(
      text: TextSpan(text: text, style: stil),
      textDirection: TextDirection.ltr,
      textScaler: schrift,
      maxLines: 1,
    )..layout();

Size _textMass(String text, TextStyle stil, TextScaler schrift) {
  final TextPainter maler = _text(text, stil, schrift);
  final Size mass = maler.size;
  maler.dispose();
  return mass;
}

void _schreibe(
  Canvas canvas,
  String text,
  TextStyle stil,
  TextScaler schrift,
  Offset Function(Size mass) ort,
) {
  if (text.isEmpty) return;
  final TextPainter maler = _text(text, stil, schrift);
  maler.paint(canvas, ort(maler.size));
  maler.dispose();
}

/// Höhe der Zeichenfläche ohne Achsenbeschriftung.
const double _flaeche = 164;

/// Abstand der y-Zahlen zum Gitter und der Fläche zum rechten Rand.
const double _luecke = 6;

/// Abstand zwischen Fläche und x-Beschriftung, darunter noch einmal 2.
const double _unterAchse = 8;

/// Gemeinsame Lage von Gitter und Achsen.
abstract class _Raster {
  _Raster(this.stil, this.schritte, Iterable<String> xTexte) {
    double breite = 0;
    double hoehe = 0;
    for (final double s in schritte) {
      final Size m = _textMass(
        VerlaufMass.zahl(s),
        stil.achsText,
        stil.schrift,
      );
      breite = math.max(breite, m.width);
      hoehe = math.max(hoehe, m.height);
    }
    links = breite + _luecke;
    // Die oberste Zahl steht mittig auf ihrer Linie und soll nicht über die
    // Fläche hinausragen (große Schrift).
    oben = math.max(10, hoehe / 2);
    double achse = hoehe;
    for (final String t in xTexte) {
      achse = math.max(achse, _textMass(t, stil.achsText, stil.schrift).height);
    }
    achsHoehe = achse;
  }

  final DiagrammStil stil;

  /// Fünf Werte der y-Achse, von unten nach oben.
  final List<double> schritte;

  /// Breite der y-Achse: Hier beginnt die Zeichenfläche.
  late final double links;
  late final double oben;

  /// Höhe der x-Beschriftung.
  late final double achsHoehe;

  double get min => schritte.first;
  double get max => schritte.last;

  /// Höhe des ganzen Diagramms.
  double get hoehe => oben + _flaeche - 10 + achsHoehe + _unterAchse;

  double rechts(Size groesse) => groesse.width - _luecke;
  double unten(Size groesse) => groesse.height - achsHoehe - _unterAchse;

  double y(Size groesse, double wert) {
    final double u = unten(groesse);
    final double spanne = max - min;
    if (!(spanne > 0)) return u;
    final double anteil = ((wert - min) / spanne).clamp(0.0, 1.0);
    return u - anteil * (u - oben);
  }

  void gitter(Canvas canvas, Size groesse) {
    final Paint linie = Paint()
      ..color = stil.gitter
      ..strokeWidth = 1;
    final double r = rechts(groesse);
    for (final double s in schritte) {
      final double yy = y(groesse, s);
      canvas.drawLine(Offset(links, yy), Offset(r, yy), linie);
      _schreibe(
        canvas,
        VerlaufMass.zahl(s),
        stil.achsText,
        stil.schrift,
        (Size m) => Offset(links - _luecke - m.width, yy - m.height / 2),
      );
    }
  }

  /// Hilfslinie (Tagesziel, 38 °C): gestrichelt und neutral, mit Namen am
  /// rechten Ende.
  void hilfslinie(Canvas canvas, Size groesse, VerlaufLinie? l) {
    if (l == null || l.wert < min || l.wert > max) return;
    final double yy = y(groesse, l.wert);
    final double r = rechts(groesse);
    final Paint strich = Paint()
      ..color = stil.hilfslinie
      ..strokeWidth = 1;
    for (double x = links; x < r; x += 8) {
      canvas.drawLine(Offset(x, yy), Offset(math.min(x + 4, r), yy), strich);
    }
    _schreibe(
      canvas,
      l.name,
      stil.linienText,
      stil.schrift,
      (Size m) => Offset(r - m.width, math.max(0, yy - m.height - 2)),
    );
  }
}

/// Punkt einer Kurve: Grundfarbe innen, Datenfarbe als Rand.
void _punkt(
  Canvas canvas,
  Offset mitte,
  double radius,
  Color farbe,
  Color grund,
) {
  canvas.drawCircle(mitte, radius, Paint()..color = grund);
  canvas.drawCircle(
    mitte,
    radius,
    Paint()
      ..color = farbe
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
}

Paint _kurvenStrich(Color farbe) => Paint()
  ..color = farbe
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

// ── Balken und gebündelte Kurve ──────────────────────────────────────────────

/// Lage eines Balkendiagramms oder einer gebündelten Kurve: ein Platz je
/// Bündel der Achse.
class GebuendeltPlan extends _Raster {
  GebuendeltPlan._(
    this.diagramm,
    this.achse,
    this.anzahl,
    DiagrammStil stil,
    List<double> schritte,
  ) : super(stil, schritte, achse.map((VerlaufAchse a) => a.label));

  factory GebuendeltPlan(
    VerlaufDiagramm diagramm,
    List<VerlaufAchse> achse,
    DiagrammStil stil,
  ) {
    // Fehlt die Achse, zählt die längste Reihe.
    int anzahl = achse.length;
    if (anzahl == 0) {
      for (final VerlaufReihe r in diagramm.reihen) {
        anzahl = math.max(anzahl, r.werte.length);
      }
    }
    final bool gestapelt =
        diagramm.art == VerlaufArt.balken && diagramm.gestapelt;
    double hoechst = 0;
    for (int i = 0; i < anzahl; i++) {
      double summe = 0;
      for (final VerlaufReihe r in diagramm.reihen) {
        final double? w = i < r.werte.length ? r.werte[i] : null;
        if (w == null) continue;
        summe = gestapelt ? summe + math.max(0, w) : math.max(summe, w);
      }
      hoechst = math.max(hoechst, summe);
    }
    final VerlaufLinie? linie = diagramm.linie;
    if (linie != null) hoechst = math.max(hoechst, linie.wert);
    return GebuendeltPlan._(
      diagramm,
      achse,
      anzahl,
      stil,
      VerlaufMass.skala(hoechst),
    );
  }

  final VerlaufDiagramm diagramm;
  final List<VerlaufAchse> achse;

  /// Zahl der Bündel.
  final int anzahl;

  bool get istBalken => diagramm.art == VerlaufArt.balken;

  /// Reihen übereinander statt nebeneinander.
  bool get gestapelt => istBalken && diagramm.gestapelt;

  /// Wert der Reihe [reihe] im Bündel [i]; `null` ist eine Lücke.
  double? wert(int reihe, int i) {
    final List<double?> werte = diagramm.reihen[reihe].werte;
    return i >= 0 && i < werte.length ? werte[i] : null;
  }

  /// Summe aller Reihen im Bündel [i]; `null`, wenn alle fehlen.
  double? summe(int i) {
    double? summe;
    for (int r = 0; r < diagramm.reihen.length; r++) {
      final double? w = wert(r, i);
      if (w != null) summe = (summe ?? 0) + w;
    }
    return summe;
  }

  bool teilweise(int i) => i < achse.length && achse[i].teilweise;

  /// Breite eines Bündels.
  double platz(Size groesse) =>
      math.max(0, rechts(groesse) - links) / math.max(1, anzahl);

  double xMitte(Size groesse, int i) => links + platz(groesse) * (i + 0.5);

  /// Welches Bündel liegt an der Stelle [x]? `null` links der Fläche und
  /// außerhalb.
  int? buendelBei(Size groesse, double x) {
    final double p = platz(groesse);
    if (x < links || !(p > 0)) return null;
    final int i = ((x - links) / p).floor();
    return i >= 0 && i < anzahl ? i : null;
  }
}

/// Zeichnet Balken (gestapelt oder nebeneinander) oder eine gebündelte
/// Kurve, mit Gitter, Hilfslinie und ausgedünnter Achsenbeschriftung.
class GebuendeltMaler extends CustomPainter {
  const GebuendeltMaler({required this.plan, required this.farben, this.wahl});

  final GebuendeltPlan plan;

  /// Farbe je Reihe, aus den Tokens `data-1` bis `data-6`.
  final List<Color> farben;

  /// Das angetippte Bündel.
  final int? wahl;

  Color _farbe(int reihe) =>
      reihe < farben.length ? farben[reihe] : plan.stil.achse;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final GebuendeltPlan p = plan;
    final int n = p.anzahl;
    final double platz = p.platz(size);
    final double unten = p.unten(size);

    final int? w = wahl;
    if (w != null && w >= 0 && w < n) {
      canvas.drawRect(
        Rect.fromLTRB(
          p.links + platz * w,
          p.oben,
          p.links + platz * (w + 1),
          unten,
        ),
        Paint()..color = p.stil.auswahl,
      );
    }
    p.gitter(canvas, size);
    if (p.istBalken) {
      _balken(canvas, size);
    } else {
      _kurve(canvas, size);
    }
    p.hilfslinie(canvas, size, p.diagramm.linie);
    _beschriftung(canvas, size);
  }

  void _balken(Canvas canvas, Size size) {
    final GebuendeltPlan p = plan;
    final List<VerlaufReihe> reihen = p.diagramm.reihen;
    final double platz = p.platz(size);
    // Schmal: höchstens 22 breit.
    final double gesamt = math.min(22, platz * 0.68);
    final int neben = p.gestapelt ? 1 : math.max(1, reihen.length);
    final double breite = gesamt / neben;
    // Gestapelt ohne Lücke: nur einzelne Balken sind gerundet.
    final bool eckig = p.gestapelt && reihen.length > 1;
    for (int i = 0; i < p.anzahl; i++) {
      double basis = 0;
      for (int r = 0; r < reihen.length; r++) {
        final double? w = p.wert(r, i);
        if (w == null || w <= 0) continue;
        final double x =
            p.xMitte(size, i) - gesamt / 2 + (p.gestapelt ? 0 : r * breite);
        final double yOben = p.y(size, basis + w);
        final double yUnten = p.y(size, basis);
        double deckung = 1;
        final List<bool>? hervor = reihen[r].hervorheben;
        if (hervor != null) {
          deckung *= i < hervor.length && hervor[i] ? 1 : 0.45;
        }
        // Das laufende Bündel ist leicht zurückgenommen.
        if (p.teilweise(i)) deckung *= 0.7;
        final Rect rechteck = Rect.fromLTWH(
          x,
          yOben,
          p.gestapelt ? gesamt : math.max(1, breite - 1),
          math.max(1, yUnten - yOben),
        );
        final Paint farbe = Paint()
          ..color = _farbe(r).withValues(alpha: _farbe(r).a * deckung);
        if (eckig) {
          canvas.drawRect(rechteck, farbe);
        } else {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rechteck, const Radius.circular(2)),
            farbe,
          );
        }
        if (p.gestapelt) basis += w;
      }
    }
  }

  void _kurve(Canvas canvas, Size size) {
    final GebuendeltPlan p = plan;
    final int n = p.anzahl;
    for (int r = 0; r < p.diagramm.reihen.length; r++) {
      final Path pfad = Path();
      bool offen = false;
      for (int i = 0; i < n; i++) {
        final double? w = p.wert(r, i);
        if (w == null) {
          // Eine Lücke unterbricht die Linie.
          offen = false;
          continue;
        }
        final double x = p.xMitte(size, i);
        final double y = p.y(size, w);
        if (offen) {
          pfad.lineTo(x, y);
        } else {
          pfad.moveTo(x, y);
        }
        offen = true;
      }
      canvas.drawPath(pfad, _kurvenStrich(_farbe(r)));
      for (int i = 0; i < n; i++) {
        final double? w = p.wert(r, i);
        if (w == null) continue;
        // Punkte bei wenigen Werten; ein Wert zwischen zwei Lücken hat keine
        // Linie und braucht seinen Punkt immer.
        final bool allein =
            p.wert(r, i - 1) == null && p.wert(r, i + 1) == null;
        if (n > 31 && !allein) continue;
        _punkt(
          canvas,
          Offset(p.xMitte(size, i), p.y(size, w)),
          3,
          _farbe(r),
          p.stil.grund,
        );
      }
    }
  }

  void _beschriftung(Canvas canvas, Size size) {
    final GebuendeltPlan p = plan;
    final int n = math.min(p.anzahl, p.achse.length);
    if (n == 0) return;
    double breitestes = 0;
    for (int i = 0; i < n; i++) {
      breitestes = math.max(
        breitestes,
        _textMass(p.achse[i].label, p.stil.achsText, p.stil.schrift).width,
      );
    }
    // Wird es eng, bleibt nur jede soundsovielte Beschriftung; die letzte
    // (heute) immer.
    final int schritt = VerlaufMass.labelSchritt(
      n,
      p.rechts(size) - p.links,
      math.max(28, breitestes + 12),
    );
    final double oben = p.unten(size) + _luecke;
    for (int i = 0; i < n; i++) {
      if ((n - 1 - i) % schritt != 0) continue;
      _schreibe(
        canvas,
        p.achse[i].label,
        p.stil.achsText,
        p.stil.schrift,
        (Size m) => Offset(
          (p.xMitte(size, i) - m.width / 2).clamp(
            0.0,
            math.max(0.0, size.width - m.width),
          ),
          oben,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(GebuendeltMaler alt) => true;
}

// ── Zeitgetreue Kurve (Messwerte) ────────────────────────────────────────────

/// Ein Messpunkt mit seiner Reihe und seiner Lage in Tagen seit 1970.
@immutable
class ZeitPunkt {
  const ZeitPunkt(this.reihe, this.punkt, this.tage);

  final int reihe;
  final VerlaufPunkt punkt;
  final double tage;
}

/// Lage einer zeitgetreuen Kurve: Die x-Achse entspricht der echten Zeit
/// zwischen `von` und `bis`, die y-Achse hat einen eigenen Wertebereich.
class ZeitkurvePlan extends _Raster {
  ZeitkurvePlan._(
    this.diagramm,
    this.punkte,
    this.t0,
    this.t1,
    this.xTexte,
    DiagrammStil stil,
    List<double> schritte,
  ) : super(stil, schritte, xTexte);

  factory ZeitkurvePlan(
    VerlaufDiagramm diagramm,
    String von,
    String bis,
    DiagrammStil stil,
  ) {
    final List<ZeitPunkt> punkte = <ZeitPunkt>[
      for (int r = 0; r < diagramm.reihen.length; r++)
        for (final VerlaufPunkt p in diagramm.reihen[r].punkte)
          if (VerlaufMass.tage(p.t) case final double t) ZeitPunkt(r, p, t),
    ];
    final VerlaufLinie? linie = diagramm.linie;
    final List<double> schritte = VerlaufMass.bereich(<double>[
      for (final ZeitPunkt p in punkte) p.punkt.w,
      if (linie != null) linie.wert,
    ]);
    final double? a = VerlaufMass.tage(von);
    final double? b = VerlaufMass.tage(bis);
    double t0;
    double t1;
    if (a != null && b != null && b + 1 > a) {
      t0 = a;
      t1 = b + 1;
    } else {
      // Ohne brauchbaren Zeitraum reicht die Achse vom ersten bis zum
      // letzten Punkt.
      double erster = 0;
      double letzter = 1;
      if (punkte.isNotEmpty) {
        erster = punkte.map((ZeitPunkt p) => p.tage).reduce(math.min);
        letzter = punkte.map((ZeitPunkt p) => p.tage).reduce(math.max);
      }
      t0 = erster - 0.5;
      t1 = letzter + 0.5;
    }
    // Achsenbeschriftung: Anfang, Mitte und Ende des Zeitraums.
    final double spanne = math.max(0, t1 - 1 - t0);
    return ZeitkurvePlan._(
      diagramm,
      punkte,
      t0,
      t1,
      <String>[
        for (final double anteil in const <double>[0, 0.5, 1])
          VerlaufMass.kurzDatum(t0 + spanne * anteil),
      ],
      stil,
      schritte,
    );
  }

  static const double _innen = 6;

  final VerlaufDiagramm diagramm;

  /// Alle Punkte aller Reihen mit gültigem Zeitpunkt.
  final List<ZeitPunkt> punkte;

  /// Anfang und Ende der Zeitachse in Tagen seit 1970.
  final double t0;
  final double t1;

  /// Datum am Anfang, in der Mitte und am Ende.
  final List<String> xTexte;

  /// Anteil des Zeitraums, der bei [tage] schon vergangen ist (0 bis 1).
  double anteil(double tage) => ((tage - t0) / (t1 - t0)).clamp(0.0, 1.0);

  Offset lage(Size groesse, ZeitPunkt p) {
    final double breite = math.max(0, rechts(groesse) - links - 2 * _innen);
    return Offset(
      links + _innen + anteil(p.tage) * breite,
      y(groesse, p.punkt.w),
    );
  }

  /// Der Punkt, der [ort] am nächsten liegt, höchstens [radius] entfernt.
  int? punktBei(Size groesse, Offset ort, {double radius = 28}) {
    int? naechster;
    double abstand = radius;
    for (int i = 0; i < punkte.length; i++) {
      final double d = (lage(groesse, punkte[i]) - ort).distance;
      if (d <= abstand) {
        abstand = d;
        naechster = i;
      }
    }
    return naechster;
  }
}

/// Zeichnet eine zeitgetreue Kurve mit Punkten an jedem Messwert.
class ZeitkurveMaler extends CustomPainter {
  const ZeitkurveMaler({required this.plan, required this.farben, this.wahl});

  final ZeitkurvePlan plan;
  final List<Color> farben;

  /// Der angetippte Punkt (Stelle in [ZeitkurvePlan.punkte]).
  final int? wahl;

  Color _farbe(int reihe) =>
      reihe < farben.length ? farben[reihe] : plan.stil.achse;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ZeitkurvePlan p = plan;
    p.gitter(canvas, size);
    p.hilfslinie(canvas, size, p.diagramm.linie);

    for (int r = 0; r < p.diagramm.reihen.length; r++) {
      final List<Offset> orte = <Offset>[
        for (final ZeitPunkt z in p.punkte)
          if (z.reihe == r) p.lage(size, z),
      ];
      if (orte.length > 1) {
        final Path pfad = Path()..moveTo(orte.first.dx, orte.first.dy);
        for (final Offset o in orte.skip(1)) {
          pfad.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(pfad, _kurvenStrich(_farbe(r)));
      }
      for (final Offset o in orte) {
        _punkt(canvas, o, 3.5, _farbe(r), p.stil.grund);
      }
    }
    final int? w = wahl;
    if (w != null && w >= 0 && w < p.punkte.length) {
      canvas.drawCircle(
        p.lage(size, p.punkte[w]),
        5,
        Paint()..color = _farbe(p.punkte[w].reihe),
      );
    }
    _beschriftung(canvas, size);
  }

  void _beschriftung(Canvas canvas, Size size) {
    final ZeitkurvePlan p = plan;
    final double links = p.links;
    final double rechts = p.rechts(size);
    final double oben = p.unten(size) + _luecke;
    final List<double> breiten = <double>[
      for (final String t in p.xTexte)
        _textMass(t, p.stil.achsText, p.stil.schrift).width,
    ];
    // Passen nicht alle drei nebeneinander (große Schrift), bleiben Anfang
    // und Ende, zuletzt nur das Ende.
    final double platz = rechts - links;
    final Set<int> gezeigt = <int>{0, 1, 2};
    if (breiten[0] + breiten[1] + breiten[2] + 24 > platz) gezeigt.remove(1);
    if (breiten[0] + breiten[2] + 12 > platz) gezeigt.remove(0);
    for (final int i in gezeigt) {
      _schreibe(
        canvas,
        p.xTexte[i],
        p.stil.achsText,
        p.stil.schrift,
        (Size m) => Offset(switch (i) {
          0 => links,
          1 => links + platz / 2 - m.width / 2,
          _ => math.max(0, rechts - m.width),
        }, oben),
      );
    }
  }

  @override
  bool shouldRepaint(ZeitkurveMaler alt) => true;
}

// ── Ring ─────────────────────────────────────────────────────────────────────

/// Zeichnet die Anteile als Ring. Maße wie im Web: Außenradius 92,
/// Innenradius 60 von 110.
class RingMaler extends CustomPainter {
  const RingMaler({required this.werte, required this.farben});

  /// Wert je Segment (größer als 0).
  final List<double> werte;
  final List<Color> farben;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    double summe = 0;
    for (final double w in werte) {
      if (w.isFinite && w > 0) summe += w;
    }
    if (!(summe > 0)) return;
    final double kante = size.shortestSide;
    final double dicke = kante * (92 - 60) / 220;
    final double radius = kante * (92 + 60) / 2 / 220;
    final Rect kreis = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    double start = -math.pi / 2;
    for (int i = 0; i < werte.length; i++) {
      final double w = werte[i];
      if (!w.isFinite || w <= 0) continue;
      final double bogen = w / summe * 2 * math.pi;
      if (i < farben.length) {
        canvas.drawArc(
          kreis,
          start,
          bogen,
          false,
          Paint()
            ..color = farben[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = dicke,
        );
      }
      start += bogen;
    }
  }

  @override
  bool shouldRepaint(RingMaler alt) =>
      !_gleich(alt.werte, werte) || !_gleich(alt.farben, farben);

  static bool _gleich(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
