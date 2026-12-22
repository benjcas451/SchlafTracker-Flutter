import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/util/verlauf_mass.dart';

VerlaufDiagramm diagramm(String json) =>
    Verlauf.ausText('{"version": 1, "diagramme": [$json]}').diagramme.single;

void main() {
  group('Skala', () {
    test('vier gleiche Schritte ab null, mit runder Obergrenze', () {
      expect(VerlaufMass.skala(7), <double>[0, 2, 4, 6, 8]);
      expect(VerlaufMass.skala(9.1), <double>[0, 2.5, 5, 7.5, 10]);
      expect(VerlaufMass.skala(2600), <double>[0, 800, 1600, 2400, 3200]);
      expect(VerlaufMass.skala(3.1), <double>[0, 0.8, 1.6, 2.4, 3.2]);
      expect(VerlaufMass.skala(15.5), <double>[0, 4, 8, 12, 16]);
      expect(VerlaufMass.skala(0.3), <double>[0, 0.08, 0.16, 0.24, 0.32]);
    });

    test('die Obergrenze selbst passt genau', () {
      expect(VerlaufMass.skala(4), <double>[0, 1, 2, 3, 4]);
      expect(VerlaufMass.skala(40), <double>[0, 10, 20, 30, 40]);
      expect(VerlaufMass.skala(4000), <double>[0, 1000, 2000, 3000, 4000]);
      expect(VerlaufMass.skala(0.4), <double>[0, 0.1, 0.2, 0.3, 0.4]);
    });

    test('ohne Werte: 0 bis 1', () {
      const List<double> leer = <double>[0, 0.25, 0.5, 0.75, 1];
      expect(VerlaufMass.skala(0), leer);
      expect(VerlaufMass.skala(-3), leer);
      expect(VerlaufMass.skala(double.nan), leer);
      expect(VerlaufMass.skala(double.infinity), leer);
    });

    test('jeder Höchstwert liegt in der Skala', () {
      for (double max = 0.01; max < 100000; max *= 1.37) {
        final List<double> s = VerlaufMass.skala(max);
        expect(s, hasLength(5));
        expect(s.first, 0);
        expect(s.last, greaterThanOrEqualTo(max - 1e-9), reason: '$max');
        // Nicht verschwenderisch: höchstens das Doppelte.
        expect(s.last, lessThanOrEqualTo(max * 2), reason: '$max');
      }
    });

    test('Bereich für Messkurven beginnt nicht bei null', () {
      expect(VerlaufMass.bereich(<double>[3.79, 7.71]), <double>[
        3,
        4.25,
        5.5,
        6.75,
        8,
      ]);
      expect(VerlaufMass.bereich(<double>[5]), <double>[5, 5.25, 5.5, 5.75, 6]);
      expect(VerlaufMass.bereich(<double>[]), <double>[0, 0.25, 0.5, 0.75, 1]);
      expect(VerlaufMass.bereich(<double>[double.nan]), <double>[
        0,
        0.25,
        0.5,
        0.75,
        1,
      ]);
    });

    test('Achsenbeschriftung wird ausgedünnt', () {
      expect(VerlaufMass.labelSchritt(7, 300, 28), 1);
      expect(VerlaufMass.labelSchritt(30, 300, 28), 3);
      expect(VerlaufMass.labelSchritt(26, 300, 60), 6);
      expect(VerlaufMass.labelSchritt(0, 300, 28), 1);
      expect(VerlaufMass.labelSchritt(7, 0, 28), 1);
    });
  });

  group('Zahlformat', () {
    test('deutsch, höchstens zwei Nachkommastellen', () {
      expect(VerlaufMass.zahl(2500), '2.500');
      expect(VerlaufMass.zahl(7.1), '7,1');
      expect(VerlaufMass.zahl(3.254, 'kg'), '3,25 kg');
      expect(VerlaufMass.zahl(0), '0');
      expect(VerlaufMass.zahl(1234567.5), '1.234.567,5');
      expect(VerlaufMass.zahl(13.5, 'Std.'), '13,5 Std.');
      expect(VerlaufMass.zahl(10.05), '10,05');
      expect(VerlaufMass.zahl(0.999), '1');
    });

    test('kein Wert ist ein Strich', () {
      expect(VerlaufMass.zahl(null), '–');
      expect(VerlaufMass.zahl(null, 'Std.'), '–');
      expect(VerlaufMass.zahl(double.nan), '–');
      expect(VerlaufMass.zahl(double.infinity), '–');
    });

    test('negative Zahlen mit Minuszeichen, aber nie „−0“', () {
      expect(VerlaufMass.zahl(-2.5), '−2,5');
      expect(VerlaufMass.zahl(-1234), '−1.234');
      expect(VerlaufMass.zahl(-0.001), '0');
    });

    test('Kennzahl darf Zahl oder Text sein', () {
      expect(VerlaufMass.kennzahl(2000), '2.000');
      expect(VerlaufMass.kennzahl(13.5), '13,5');
      expect(VerlaufMass.kennzahl('4 von 7'), '4 von 7');
      expect(VerlaufMass.kennzahl(null), '–');
      expect(VerlaufMass.kennzahl(''), '–');
    });

    test('Anteil in Prozent ohne Nachkommastelle', () {
      expect(VerlaufMass.prozent(62, 100), '62 %');
      expect(VerlaufMass.prozent(7, 12), '58 %');
      expect(VerlaufMass.prozent(1, 3), '33 %');
      expect(VerlaufMass.prozent(5, 0), '–');
    });
  });

  group('Zeit', () {
    test('Lage als Tage seit 1970', () {
      expect(VerlaufMass.tage('1970-01-01'), 0);
      expect(VerlaufMass.tage('2026-12-11'), 20798);
      expect(
        VerlaufMass.tage('2026-06-24T12:00')! - VerlaufMass.tage('2026-06-24')!,
        closeTo(0.5, 1e-9),
      );
      expect(VerlaufMass.tage('2026-06-24 06:00'), closeTo(20628.25, 1e-9));
      expect(VerlaufMass.tage('gestern'), isNull);
      expect(VerlaufMass.tage(''), isNull);
    });

    test('Datum ausgeschrieben und kurz', () {
      expect(VerlaufMass.datumText('2026-06-24'), '24.06.2026');
      expect(VerlaufMass.datumText('2026-06-24T07:30'), '24.06.2026, 07:30');
      expect(VerlaufMass.datumText('irgendwann'), 'irgendwann');
      expect(
        VerlaufMass.kurzDatum(VerlaufMass.tage('2026-06-24')!),
        '24.06.26',
      );
      expect(
        VerlaufMass.kurzDatum(VerlaufMass.tage('2024-02-29T23:59')!),
        '29.02.24',
      );
    });
  });

  group('leer', () {
    test('Balken und Kurve: nur Lücken und Nullen', () {
      expect(
        VerlaufMass.istLeer(
          diagramm(
            '{"art": "balken", "reihen": [{"werte": [null, 0, 0.0]}, {"werte": []}]}',
          ),
        ),
        isTrue,
      );
      expect(
        VerlaufMass.istLeer(
          diagramm('{"art": "kurve", "reihen": [{"werte": [null, 0.5]}]}'),
        ),
        isFalse,
      );
      expect(VerlaufMass.istLeer(diagramm('{"art": "balken"}')), isTrue);
    });

    test('zeitgetreue Kurve: keine Punkte', () {
      expect(
        VerlaufMass.istLeer(
          diagramm(
            '{"art": "kurve", "achse": "zeit", "reihen": [{"punkte": []}]}',
          ),
        ),
        isTrue,
      );
      expect(
        VerlaufMass.istLeer(
          diagramm(
            '{"art": "kurve", "achse": "zeit", '
            '"reihen": [{"punkte": [{"t": "2026-12-01", "w": 0}]}]}',
          ),
        ),
        isFalse,
      );
    });

    test('Kreis: keine Segmente', () {
      expect(
        VerlaufMass.istLeer(diagramm('{"art": "kreis", "segmente": []}')),
        isTrue,
      );
      expect(
        VerlaufMass.istLeer(
          diagramm('{"art": "kreis", "segmente": [{"wert": 3}]}'),
        ),
        isFalse,
      );
    });
  });
}
