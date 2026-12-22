import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/verlauf.dart';

/// Erfundene Antwort nach dem Verlauf-Vertrag (Version 1), gekürzt auf drei Tage.
const String beispielVerlauf = '''
{
  "version": 1, "app": "schlaf", "zeitraum": "7t", "zeitzone": "Europe/Berlin",
  "von": "2026-11-30", "bis": "2026-12-02", "buendel": "tag",
  "achse": [
    {"von": "2026-11-30", "bis": "2026-11-30", "label": "Mo", "lang": "Montag, 30.11.2026", "teilweise": false},
    {"von": "2026-12-01", "bis": "2026-12-01", "label": "Di", "lang": "Dienstag, 01.12.2026", "teilweise": false},
    {"von": "2026-12-02", "bis": "2026-12-02", "label": "Mi", "lang": "Mittwoch, 02.12.2026", "teilweise": true}
  ],
  "zusammenfassung": [
    {"name": "Ø Schlaf pro Tag", "wert": 13.4, "einheit": "Std."},
    {"name": "Längster Schlaf", "wert": null, "einheit": "Std."},
    {"name": "Ø Unterbrechungen pro Nacht", "wert": "2", "einheit": ""}
  ],
  "diagramme": [
    {"id": "schlaf", "art": "balken", "titel": "Schlaf pro Tag", "einheit": "Std.", "gestapelt": true,
     "reihen": [
       {"id": "nacht", "name": "Nacht", "farbe": "data-3", "werte": [null, 9.5, 10]},
       {"id": "tag", "name": "Tag", "farbe": "data-2", "werte": [null, 3, 2.5], "hervorheben": [false, true, false]}
     ],
     "linie": {"wert": 12, "name": "Richtwert"}},
    {"id": "laengster", "art": "kurve", "titel": "Längster Schlaf am Stück", "einheit": "Std.",
     "reihen": [{"id": "laengster", "name": "Längster Schlaf", "farbe": "data-3", "werte": [null, 6.5, 7]}],
     "linie": null},
    {"id": "gewicht", "art": "kurve", "achse": "zeit", "titel": "Zeitgetreu", "einheit": "kg",
     "reihen": [{"id": "g", "name": "G", "farbe": "data-1",
                 "punkte": [{"t": "2026-11-30", "w": 6.71}, {"t": "2026-12-02T08:15", "w": 7}]}]},
    {"id": "gruende", "art": "kreis", "titel": "Gründe der Unterbrechungen", "einheit": "",
     "segmente": [{"id": "stillen", "name": "Stillen", "farbe": "data-1", "wert": 7},
                  {"id": "windel", "name": "Windel", "farbe": "data-2", "wert": 2}]},
    {"id": "neu", "art": "zukunft", "titel": "Noch unbekannt", "einheit": ""}
  ]
}
''';

void main() {
  test('liest Kopf, Achse und Zusammenfassung', () {
    final Verlauf v = Verlauf.ausText(beispielVerlauf);
    expect(v.version, 1);
    expect(v.app, 'schlaf');
    expect(v.zeitraum, '7t');
    expect(v.zeitzone, 'Europe/Berlin');
    expect(v.von, '2026-11-30');
    expect(v.bis, '2026-12-02');
    expect(v.buendel, 'tag');

    expect(v.achse, hasLength(3));
    expect(v.achse.first.label, 'Mo');
    expect(v.achse.first.lang, 'Montag, 30.11.2026');
    expect(v.achse.first.teilweise, isFalse);
    expect(v.achse.last.teilweise, isTrue);

    expect(v.zusammenfassung, hasLength(3));
    expect(v.zusammenfassung[0].name, 'Ø Schlaf pro Tag');
    expect(v.zusammenfassung[0].wert, 13.4);
    expect(v.zusammenfassung[0].einheit, 'Std.');
    expect(v.zusammenfassung[1].wert, isNull);
    expect(v.zusammenfassung[2].wert, '2');
  });

  test('Balken: Reihen mit Lücken, Hervorhebung und Hilfslinie', () {
    final VerlaufDiagramm d = Verlauf.ausText(beispielVerlauf)
        .diagramm('schlaf')!;
    expect(d.art, VerlaufArt.balken);
    expect(d.titel, 'Schlaf pro Tag');
    expect(d.einheit, 'Std.');
    expect(d.gestapelt, isTrue);
    expect(d.reihen, hasLength(2));
    expect(d.reihen[0].id, 'nacht');
    expect(d.reihen[0].farbe, 'data-3');
    expect(d.reihen[0].werte, <double?>[null, 9.5, 10.0]);
    expect(d.reihen[0].hervorheben, isNull);
    expect(d.reihen[1].hervorheben, <bool>[false, true, false]);
    expect(d.linie!.wert, 12);
    expect(d.linie!.name, 'Richtwert');
  });

  test('Kurve: gebündelt und zeitgetreu', () {
    final Verlauf v = Verlauf.ausText(beispielVerlauf);
    final VerlaufDiagramm kurve = v.diagramm('laengster')!;
    expect(kurve.art, VerlaufArt.kurve);
    expect(kurve.zeitgetreu, isFalse);
    expect(kurve.linie, isNull);
    expect(kurve.reihen.single.werte, <double?>[null, 6.5, 7.0]);

    final VerlaufDiagramm zeit = v.diagramm('gewicht')!;
    expect(zeit.zeitgetreu, isTrue);
    expect(zeit.reihen.single.punkte, hasLength(2));
    expect(zeit.reihen.single.punkte.first.t, '2026-11-30');
    expect(zeit.reihen.single.punkte.last.w, 7.0);
  });

  test('Kreis: Segmente', () {
    final VerlaufDiagramm d = Verlauf.ausText(beispielVerlauf)
        .diagramm('gruende')!;
    expect(d.art, VerlaufArt.kreis);
    expect(d.segmente, hasLength(2));
    expect(d.segmente.first.name, 'Stillen');
    expect(d.segmente.first.wert, 7.0);
    expect(d.segmente.last.farbe, 'data-2');
  });

  test('Kreis: Segmente ohne Wert fehlen', () {
    final VerlaufDiagramm d = Verlauf.ausText(
      '{"version": 1, "diagramme": [{"id": "k", "art": "kreis", "segmente": ['
      '{"id": "a", "name": "A", "farbe": "data-1", "wert": 3}, '
      '{"id": "b", "name": "B", "farbe": "data-2", "wert": 0}, '
      '{"id": "c", "name": "C", "farbe": "data-3", "wert": -2}, '
      '{"id": "d", "name": "D", "farbe": "data-4"}]}]}',
    ).diagramme.single;
    expect(d.segmente.map((VerlaufSegment s) => s.id), <String>['a']);
  });

  test('Werte, die keine Zahl sind, sind Lücken', () {
    final VerlaufDiagramm d = Verlauf.ausText(
      '{"version": 1, "diagramme": [{"id": "x", "art": "kurve", "reihen": ['
      '{"id": "a", "werte": [1, "2,5", "NaN", "Infinity", true, {}, null]}]}]}',
    ).diagramme.single;
    expect(d.reihen.single.werte, <double?>[
      1,
      2.5,
      null,
      null,
      null,
      null,
      null,
    ]);
  });

  test('Name der Hervorhebung für die Legende', () {
    final VerlaufDiagramm d = Verlauf.ausText(
      '{"version": 1, "diagramme": [{"id": "ml", "art": "balken", "reihen": ['
      '{"id": "a", "name": "Menge", "farbe": "data-1", "werte": [1, 2], '
      '"hervorheben": [true, false], "hervorheben_name": "Ziel erreicht"}, '
      '{"id": "b", "name": "B", "farbe": "data-2", "werte": [1, 2], '
      '"hervorheben_name": null}]}]}',
    ).diagramme.single;
    expect(d.reihen[0].hervorhebenName, 'Ziel erreicht');
    expect(d.reihen[1].hervorhebenName, isNull);
  });

  test('unbekannte Diagrammart bleibt lesbar (Vertrag wächst nur additiv)', () {
    final Verlauf v = Verlauf.ausText(beispielVerlauf);
    expect(v.diagramme, hasLength(5));
    expect(v.diagramm('neu')!.art, VerlaufArt.unbekannt);
    expect(v.diagramme.map((VerlaufDiagramm d) => d.bekannt), <bool>[
      true,
      true,
      true,
      true,
      false,
    ]);
    expect(v.diagramm('gibt-es-nicht'), isNull);
  });

  test('leere Antwort: keine Diagramme, keine Achse', () {
    final Verlauf v = Verlauf.ausText(
      '{"version": 1, "app": "schlaf", "zeitraum": "7t", "achse": [], '
      '"zusammenfassung": [], "diagramme": []}',
    );
    expect(v.achse, isEmpty);
    expect(v.zusammenfassung, isEmpty);
    expect(v.diagramme, isEmpty);
    expect(v.zeitzone, 'Europe/Berlin');
  });

  test('fehlende Listen und Felder', () {
    final Verlauf v = Verlauf.ausText(
      '{"version": 1, "diagramme": [{"id": "x", "art": "balken"}]}',
    );
    expect(v.app, '');
    expect(v.achse, isEmpty);
    final VerlaufDiagramm d = v.diagramme.single;
    expect(d.titel, '');
    expect(d.gestapelt, isFalse);
    expect(d.reihen, isEmpty);
    expect(d.segmente, isEmpty);
  });

  test('kein JSON-Objekt oder andere Version ist unbrauchbar', () {
    expect(() => Verlauf.ausText('<html>'), throwsFormatException);
    expect(() => Verlauf.ausText('[1, 2]'), throwsFormatException);
    expect(
      () => Verlauf.ausText('{"version": 2, "diagramme": []}'),
      throwsFormatException,
    );
  });

  test('neuere Version ist von unlesbar unterscheidbar', () {
    expect(
      () => Verlauf.ausText('{"version": 2, "diagramme": []}'),
      throwsA(
        isA<VerlaufVersionFehler>().having(
          (VerlaufVersionFehler e) => e.version,
          'version',
          2,
        ),
      ),
    );
    expect(
      () => Verlauf.ausText('<html>'),
      throwsA(isNot(isA<VerlaufVersionFehler>())),
    );
  });
}
