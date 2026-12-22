import 'dart:math' as math;

import '../models/verlauf.dart';

/// Was die Oberfläche am Verlauf selbst ausrechnen darf: Achsenskala,
/// Zahlformat, Prozentanteile im Ring und die Lage eines Zeitpunkts auf der
/// Achse. Alles Fachliche rechnet der Server.
///
/// Übertragen aus `MhVerlauf.kt` des Design Guides (`VerlaufMass`), damit die
/// Diagramme in allen Apps der Familie gleich aussehen.
abstract final class VerlaufMass {
  static const List<double> _schritte = <double>[1, 1.5, 2, 2.5, 3, 4, 5, 6, 8];

  static const List<double> _ohneWerte = <double>[0, 0.25, 0.5, 0.75, 1];

  static double _rund(double x) => (x * 1000).round() / 1000;

  /// Runde Obergrenze mit vier gleichen Schritten ab 0.
  static List<double> skala(double max) {
    if (!(max > 0) || !max.isFinite) return _ohneWerte;
    double p = math.pow(10, (math.log(max / 4) / math.ln10).floor()).toDouble();
    while (true) {
      for (final double s in _schritte) {
        final double schritt = s * p;
        if (schritt * 4 >= max - 1e-9) {
          return <double>[for (int i = 0; i < 5; i++) _rund(schritt * i)];
        }
      }
      p *= 10;
    }
  }

  /// Wertebereich für Messkurven, die nicht bei 0 beginnen (ganze Zahlen),
  /// in vier Schritten.
  static List<double> bereich(Iterable<double> werte) {
    final List<double> gueltig = <double>[
      for (final double w in werte)
        if (w.isFinite) w,
    ];
    if (gueltig.isEmpty) return _ohneWerte;
    final double min = gueltig.reduce(math.min).floorToDouble();
    double max = gueltig.reduce(math.max).ceilToDouble();
    if (max <= min) max = min + 1;
    return <double>[
      for (int i = 0; i < 5; i++) _rund(min + (max - min) * i / 4),
    ];
  }

  /// Jede wievielte Achsenbeschriftung gezeigt wird, wenn eine
  /// [platzJeLabel] breit ist.
  static int labelSchritt(int anzahl, double breite, double platzJeLabel) {
    if (anzahl <= 0 || !(breite > 0)) return 1;
    return math.max(1, (platzJeLabel / (breite / anzahl)).ceil());
  }

  /// Zahl im deutschen Format, höchstens zwei Nachkommastellen; ohne Wert
  /// ein Strich.
  static String zahl(double? w, [String einheit = '']) {
    if (w == null || !w.isFinite) return '–';
    final int hundertstel = (w.abs() * 100).round();
    final String roh = (hundertstel ~/ 100).toString();
    final StringBuffer ganz = StringBuffer();
    for (int i = 0; i < roh.length; i++) {
      if (i > 0 && (roh.length - i) % 3 == 0) ganz.write('.');
      ganz.write(roh[i]);
    }
    final int rest = hundertstel % 100;
    final String nachkomma = rest == 0
        ? ''
        : rest % 10 == 0
        ? ',${rest ~/ 10}'
        : ',${rest.toString().padLeft(2, '0')}';
    final String text =
        '${w < 0 && hundertstel != 0 ? '−' : ''}$ganz$nachkomma';
    return einheit.isEmpty ? text : '$text $einheit';
  }

  /// Wert einer Kennzahl: Zahlen im deutschen Format, Texte wie geliefert.
  static String kennzahl(Object? wert) => switch (wert) {
    final num n => zahl(n.toDouble()),
    final String s when s.trim().isNotEmpty => s.trim(),
    _ => '–',
  };

  /// Anteil in Prozent ohne Nachkommastelle („62 %“).
  static String prozent(double wert, double summe) =>
      summe > 0 ? '${(wert / summe * 100).round()} %' : '–';

  /// Hat das Diagramm nichts zu zeigen?
  static bool istLeer(VerlaufDiagramm d) {
    if (d.art == VerlaufArt.kreis) return d.segmente.isEmpty;
    if (d.zeitgetreu) {
      return !d.reihen.any((VerlaufReihe r) => r.punkte.isNotEmpty);
    }
    return !d.reihen.any(
      (VerlaufReihe r) => r.werte.any((double? w) => w != null && w != 0),
    );
  }

  static final RegExp _zeit = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?',
  );

  /// Lage eines Zeitpunkts als Tage seit 1970 (mit Tagesbruchteil). Der
  /// Vertrag liefert Berliner Wandzeit; für die Lage auf der Achse wird sie
  /// ohne Umrechnung übernommen. Ungültiges ergibt `null`.
  static double? tage(String t) {
    final RegExpMatch? m = _zeit.firstMatch(t.trim());
    if (m == null) return null;
    final DateTime tag = DateTime.utc(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
    );
    final int minuten = int.parse(m[4] ?? '0') * 60 + int.parse(m[5] ?? '0');
    return tag.millisecondsSinceEpoch / Duration.millisecondsPerDay +
        minuten / Duration.minutesPerDay;
  }

  /// „24.06.2026“ bzw. „24.06.2026, 07:30“ aus dem Format des Vertrags.
  static String datumText(String t) {
    final RegExpMatch? m = _zeit.firstMatch(t.trim());
    if (m == null) return t;
    return '${m[3]}.${m[2]}.${m[1]}${m[4] == null ? '' : ', ${m[4]}:${m[5]}'}';
  }

  /// Kurzes Datum für die Zeitachse („24.06.26“) aus Tagen seit 1970.
  static String kurzDatum(double tage) {
    final DateTime tag = DateTime.fromMillisecondsSinceEpoch(
      tage.floor() * Duration.millisecondsPerDay,
      isUtc: true,
    );
    String zwei(int wert) => wert.toString().padLeft(2, '0');
    return '${zwei(tag.day)}.${zwei(tag.month)}.${zwei(tag.year % 100)}';
  }
}
