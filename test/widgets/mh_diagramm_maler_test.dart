import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/theme/mh_theme.dart';
import 'package:schlaf/widgets/mh_diagramm_maler.dart';

import '../hilfen/widget_hilfen.dart';

DiagrammStil stil([MhFarben f = MhFarben.hell, double schrift = 1]) =>
    DiagrammStil(
      achse: f.textSecondary,
      hilfslinie: f.textTertiary,
      gitter: f.border,
      grund: f.bg,
      auswahl: f.surfaceSubtle,
      schrift: TextScaler.linear(schrift),
    );

/// Eine Antwort mit [n] Tagen und einem Diagramm.
Verlauf antwort(String diagramm, {int n = 3}) => Verlauf.ausText(
  '{"version": 1, "von": "2026-12-01", "bis": "2026-12-0$n", "achse": ['
  '${<String>[for (int i = 1; i <= n; i++) '{"label": "$i.12.", "lang": "Tag $i", "teilweise": ${i == n}}'].join(',')}'
  '], "diagramme": [$diagramm]}',
);

const List<Size> groessen = <Size>[
  Size(328, 190),
  Size(1000, 190),
  Size(40, 30),
  Size(8, 8),
  Size.zero,
];

/// Zeichnet auf eine echte Leinwand; scheitert der Zeichner, scheitert der Test.
void zeichne(CustomPainter maler, [List<Size> flaechen = groessen]) {
  for (final Size groesse in flaechen) {
    final ui.PictureRecorder aufnahme = ui.PictureRecorder();
    maler.paint(Canvas(aufnahme), groesse);
    aufnahme.endRecording().dispose();
  }
}

const List<Color> farben = <Color>[
  Color(0xFFB592CA),
  Color(0xFFEDD374),
  Color(0xFF82BD9B),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(schriftLaden);

  GebuendeltPlan plan(String diagramm, {int n = 3, double schrift = 1}) {
    final Verlauf v = antwort(diagramm, n: n);
    return GebuendeltPlan(
      v.diagramme.single,
      v.achse,
      stil(MhFarben.hell, schrift),
    );
  }

  group('Plan für Balken und gebündelte Kurve', () {
    test('gestapelt: Die Skala richtet sich nach der höchsten Summe', () {
      final GebuendeltPlan p = plan(
        '{"art": "balken", "gestapelt": true, "reihen": ['
        '{"werte": [10.9, 11.6, null]}, {"werte": [3.5, 4.4, 2]}]}',
      );
      expect(p.gestapelt, isTrue);
      expect(p.anzahl, 3);
      expect(p.schritte, <double>[0, 4, 8, 12, 16]);
      expect(p.summe(0), closeTo(14.4, 1e-9));
      expect(p.summe(2), 2);
      expect(p.wert(0, 2), isNull);
      expect(p.wert(0, 7), isNull);
      expect(p.teilweise(2), isTrue);
      expect(p.teilweise(0), isFalse);
    });

    test('nebeneinander: Die Skala richtet sich nach dem höchsten Wert', () {
      final GebuendeltPlan p = plan(
        '{"art": "balken", "reihen": ['
        '{"werte": [10.9, 11.6, null]}, {"werte": [3.5, 4.4, 2]}]}',
      );
      expect(p.gestapelt, isFalse);
      expect(p.schritte, <double>[0, 3, 6, 9, 12]);
    });

    test('eine Kurve stapelt nie', () {
      final GebuendeltPlan p = plan(
        '{"art": "kurve", "gestapelt": true, "reihen": ['
        '{"werte": [5, 6, 7]}, {"werte": [5, 6, 7]}]}',
      );
      expect(p.gestapelt, isFalse);
      expect(p.max, 8);
    });

    test('die Hilfslinie liegt immer in der Skala', () {
      final GebuendeltPlan p = plan(
        '{"art": "balken", "reihen": [{"werte": [800, 1200, 900]}], '
        '"linie": {"wert": 2000, "name": "Tagesziel"}}',
      );
      expect(p.max, 2000);
    });

    test('nur Lücken: Skala 0 bis 1, Summe fehlt', () {
      final GebuendeltPlan p = plan(
        '{"art": "balken", "gestapelt": true, "reihen": ['
        '{"werte": [null, null, null]}, {"werte": []}]}',
      );
      expect(p.schritte, <double>[0, 0.25, 0.5, 0.75, 1]);
      expect(p.summe(1), isNull);
    });

    test('fehlt die Achse, zählt die längste Reihe', () {
      final Verlauf v = Verlauf.ausText(
        '{"version": 1, "diagramme": [{"art": "kurve", "reihen": ['
        '{"werte": [1, 2]}, {"werte": [1, 2, 3, 4]}]}]}',
      );
      final GebuendeltPlan p = GebuendeltPlan(
        v.diagramme.single,
        v.achse,
        stil(),
      );
      expect(p.anzahl, 4);
      expect(p.teilweise(3), isFalse);
      zeichne(GebuendeltMaler(plan: p, farben: farben));
    });

    test('ordnet einen Tipp seinem Bündel zu', () {
      final GebuendeltPlan p = plan(
        '{"art": "balken", "reihen": [{"werte": [1, 2, 3]}]}',
      );
      const Size groesse = Size(328, 190);
      expect(p.links, greaterThan(6));
      expect(p.buendelBei(groesse, p.links - 1), isNull);
      expect(p.buendelBei(groesse, p.links + 1), 0);
      expect(p.buendelBei(groesse, p.xMitte(groesse, 1)), 1);
      expect(p.buendelBei(groesse, p.rechts(groesse) - 1), 2);
      expect(p.buendelBei(groesse, p.rechts(groesse) + 1), isNull);
      expect(p.buendelBei(Size.zero, 10), isNull);
      // Die Bündel teilen sich die Fläche gleichmäßig.
      expect(
        p.xMitte(groesse, 2) - p.xMitte(groesse, 1),
        closeTo(p.platz(groesse), 1e-9),
      );
    });

    test('Werte liegen zwischen oberer und unterer Linie', () {
      final GebuendeltPlan p = plan(
        '{"art": "kurve", "reihen": [{"werte": [1, 2, 8]}]}',
      );
      const Size groesse = Size(328, 190);
      expect(p.y(groesse, 0), p.unten(groesse));
      expect(p.y(groesse, 8), p.oben);
      expect(p.y(groesse, 4), closeTo((p.unten(groesse) + p.oben) / 2, 1e-9));
      // Ausreißer bleiben in der Fläche.
      expect(p.y(groesse, -5), p.unten(groesse));
      expect(p.y(groesse, 99), p.oben);
    });

    test('große Schrift: breitere Achse, höheres Diagramm', () {
      const String d = '{"art": "balken", "reihen": [{"werte": [1200, 2, 3]}]}';
      final GebuendeltPlan normal = plan(d);
      final GebuendeltPlan gross = plan(d, schrift: 2);
      expect(gross.links, greaterThan(normal.links * 1.5));
      expect(gross.hoehe, greaterThan(normal.hoehe));
      expect(gross.achsHoehe, closeTo(normal.achsHoehe * 2, 1));
      // Die oberste Zahl ragt nicht über die Fläche hinaus.
      expect(gross.oben, greaterThanOrEqualTo(gross.achsHoehe / 2 - 0.5));
      expect(normal.hoehe, closeTo(164 + normal.achsHoehe + 8, 0.01));
    });
  });

  group('Balken zeichnen', () {
    test('gestapelt mit Lücken, Nullen und laufendem Bündel', () {
      zeichne(
        GebuendeltMaler(
          plan: plan(
            '{"art": "balken", "gestapelt": true, "reihen": ['
            '{"werte": [null, 9.5, 10]}, {"werte": [null, 0, 2.5]}]}',
          ),
          farben: farben,
          wahl: 1,
        ),
      );
    });

    test('einfach, mit Hervorhebung und Hilfslinie', () {
      zeichne(
        GebuendeltMaler(
          plan: plan(
            '{"art": "balken", "reihen": [{"werte": [1800, 2100, 900], '
            '"hervorheben": [false, true]}], '
            '"linie": {"wert": 2000, "name": "Tagesziel"}}',
          ),
          farben: farben,
        ),
      );
    });

    test('mehrere Reihen nebeneinander', () {
      zeichne(
        GebuendeltMaler(
          plan: plan(
            '{"art": "balken", "reihen": [{"werte": [1, 2, 3]}, '
            '{"werte": [3, null, 1]}, {"werte": [2, 2]}]}',
          ),
          farben: farben,
        ),
      );
    });

    test('leere Reihen, keine Reihen, ein einziger Wert', () {
      for (final String d in <String>[
        '{"art": "balken", "reihen": []}',
        '{"art": "balken", "reihen": [{"werte": []}]}',
        '{"art": "balken", "gestapelt": true, "reihen": [{"werte": [null, null, null]}]}',
        '{"art": "balken", "reihen": [{"werte": [4]}]}',
        '{"art": "balken", "reihen": [{"werte": [-3, 0, 2]}]}',
      ]) {
        zeichne(GebuendeltMaler(plan: plan(d), farben: farben, wahl: 2));
        zeichne(GebuendeltMaler(plan: plan(d, n: 1), farben: farben));
      }
    });

    test('mehr Reihen als Farben, Auswahl außerhalb', () {
      zeichne(
        GebuendeltMaler(
          plan: plan(
            '{"art": "balken", "reihen": [{"werte": [1, 2, 3]}, '
            '{"werte": [1, 2, 3]}]}',
          ),
          farben: const <Color>[],
          wahl: 99,
        ),
      );
    });

    test('viele Bündel, große Schrift, dunkel', () {
      final Verlauf v = antwort(
        '{"art": "balken", "gestapelt": true, "reihen": ['
        '{"werte": [1, 2, 3, 4, 5, 6, 7, 8, 9]}]}',
        n: 9,
      );
      zeichne(
        GebuendeltMaler(
          plan: GebuendeltPlan(
            v.diagramme.single,
            v.achse,
            stil(MhFarben.dunkel, 2),
          ),
          farben: farben,
        ),
      );
    });
  });

  group('Kurve zeichnen', () {
    test('mit Unterbrechung bei null', () {
      zeichne(
        GebuendeltMaler(
          plan: plan(
            '{"art": "kurve", "reihen": [{"werte": [6.5, null, 7, 8, null, 3]}]}',
            n: 6,
          ),
          farben: farben,
          wahl: 0,
        ),
      );
    });

    test('ein einziger Punkt, nur Lücken, keine Werte', () {
      for (final String d in <String>[
        '{"art": "kurve", "reihen": [{"werte": [null, 7, null]}]}',
        '{"art": "kurve", "reihen": [{"werte": [7]}]}',
        '{"art": "kurve", "reihen": [{"werte": [null, null, null]}]}',
        '{"art": "kurve", "reihen": [{"werte": []}, {"werte": [1, 2, 3]}]}',
        '{"art": "kurve", "reihen": []}',
      ]) {
        zeichne(GebuendeltMaler(plan: plan(d), farben: farben));
        zeichne(GebuendeltMaler(plan: plan(d, n: 1), farben: farben));
      }
    });

    test('mit Hilfslinie außerhalb und innerhalb der Skala', () {
      for (final String linie in <String>['-2', '5', '5000']) {
        zeichne(
          GebuendeltMaler(
            plan: plan(
              '{"art": "kurve", "reihen": [{"werte": [1, 9, 4]}], '
              '"linie": {"wert": $linie, "name": "Richtwert"}}',
            ),
            farben: farben,
          ),
        );
      }
    });
  });

  group('zeitgetreue Kurve', () {
    ZeitkurvePlan zeit(
      String punkte, {
      String von = '2026-12-01',
      String bis = '2026-12-10',
      String linie = 'null',
      double schrift = 1,
    }) => ZeitkurvePlan(
      Verlauf.ausText(
        '{"version": 1, "diagramme": [{"art": "kurve", "achse": "zeit", '
        '"reihen": [{"name": "Gewicht", "punkte": $punkte}], "linie": $linie}]}',
      ).diagramme.single,
      von,
      bis,
      stil(MhFarben.hell, schrift),
    );

    test('die Achse reicht von „von“ bis zum Ende von „bis“', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "2026-12-01", "w": 6.71}, {"t": "2026-12-06", "w": 7.05}]',
      );
      expect(p.t1 - p.t0, 10);
      expect(p.punkte, hasLength(2));
      expect(p.anteil(p.punkte.first.tage), 0);
      expect(p.anteil(p.punkte.last.tage), 0.5);
      expect(p.schritte, <double>[6, 6.5, 7, 7.5, 8]);
      expect(p.xTexte, <String>['01.12.26', '05.12.26', '10.12.26']);
    });

    test('ohne brauchbaren Zeitraum: vom ersten bis zum letzten Punkt', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "2026-12-03", "w": 6}, {"t": "2026-12-05T12:00", "w": 7}]',
        von: '',
        bis: 'irgendwann',
      );
      expect(p.t1 - p.t0, 3.5);
      expect(p.anteil(p.punkte.first.tage), closeTo(0.5 / 3.5, 1e-9));
    });

    test('ein einziger Punkt liegt in der Mitte', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "2026-12-03", "w": 6.2}]',
        von: '',
        bis: '',
      );
      expect(p.punkte, hasLength(1));
      expect(p.anteil(p.punkte.single.tage), 0.5);
      expect(p.schritte.first, 6);
      expect(p.schritte.last, 7);
      zeichne(ZeitkurveMaler(plan: p, farben: farben, wahl: 0));
    });

    test('Punkte mit unlesbarer Zeit fehlen', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "gestern", "w": 6}, {"t": "2026-12-05", "w": 7}]',
      );
      expect(p.punkte, hasLength(1));
    });

    test('Punkte außerhalb des Zeitraums bleiben in der Fläche', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "2026-11-01", "w": 6}, {"t": "2027-01-05", "w": 7}]',
      );
      const Size groesse = Size(328, 190);
      expect(p.lage(groesse, p.punkte.first).dx, greaterThanOrEqualTo(p.links));
      expect(
        p.lage(groesse, p.punkte.last).dx,
        lessThanOrEqualTo(p.rechts(groesse)),
      );
    });

    test('ein Tipp trifft den nächsten Punkt in der Nähe', () {
      final ZeitkurvePlan p = zeit(
        '[{"t": "2026-12-01", "w": 6}, {"t": "2026-12-09", "w": 8}]',
      );
      const Size groesse = Size(328, 190);
      final Offset erster = p.lage(groesse, p.punkte[0]);
      final Offset zweiter = p.lage(groesse, p.punkte[1]);
      expect(p.punktBei(groesse, erster + const Offset(5, -5)), 0);
      expect(p.punktBei(groesse, zweiter + const Offset(-10, 10)), 1);
      expect(p.punktBei(groesse, (erster + zweiter) / 2), isNull);
    });

    test('zeichnet mit Hilfslinie, ohne Punkte, mit großer Schrift', () {
      zeichne(
        ZeitkurveMaler(
          plan: zeit(
            '[{"t": "2026-12-01T07:30", "w": 37.2}, {"t": "2026-12-02", "w": 38.4}, '
            '{"t": "2026-12-04", "w": 36.9}]',
            linie: '{"wert": 38, "name": "38 °C"}',
          ),
          farben: farben,
          wahl: 1,
        ),
      );
      zeichne(ZeitkurveMaler(plan: zeit('[]'), farben: farben, wahl: 3));
      zeichne(
        ZeitkurveMaler(
          plan: zeit('[{"t": "2026-12-01", "w": 6}]', schrift: 2),
          farben: const <Color>[],
        ),
      );
    });
  });

  group('Ring zeichnen', () {
    test('mehrere Segmente, ein Segment, keine', () {
      zeichne(
        const RingMaler(werte: <double>[7, 2, 3], farben: farben),
        const <Size>[Size.square(160), Size(200, 80), Size.zero],
      );
      zeichne(const RingMaler(werte: <double>[5], farben: farben));
      zeichne(const RingMaler(werte: <double>[], farben: <Color>[]));
    });

    test('Werte ohne Anteil und fehlende Farben stören nicht', () {
      zeichne(
        const RingMaler(
          werte: <double>[0, -1, double.nan, 4, 6],
          farben: <Color>[Color(0xFF82BD9B)],
        ),
      );
    });

    test('zeichnet nur neu, wenn sich etwas ändert', () {
      const RingMaler a = RingMaler(werte: <double>[7, 2], farben: farben);
      expect(
        const RingMaler(werte: <double>[7, 2], farben: farben).shouldRepaint(a),
        isFalse,
      );
      expect(
        const RingMaler(werte: <double>[7, 3], farben: farben).shouldRepaint(a),
        isTrue,
      );
      expect(
        const RingMaler(
          werte: <double>[7, 2],
          farben: <Color>[],
        ).shouldRepaint(a),
        isTrue,
      );
    });
  });

  test('der Stil vergleicht nach seinen Werten', () {
    expect(stil(), stil());
    expect(stil().hashCode, stil().hashCode);
    expect(stil(), isNot(stil(MhFarben.dunkel)));
    expect(stil(), isNot(stil(MhFarben.hell, 2)));
    expect(stil().achsText.fontSize, 11);
    expect(stil().achsText.color, MhFarben.hell.textSecondary);
    expect(stil().linienText.color, MhFarben.hell.textTertiary);
  });
}
