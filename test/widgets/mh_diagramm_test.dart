import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/widget_hilfen.dart';
import '../models/verlauf_test.dart' show beispielVerlauf;

/// Die mitgelieferte Beispielantwort eines Zeitraums.
Verlauf datei(String zeitraum) => Verlauf.ausText(
  File('assets/verlauf/schlaf-$zeitraum.json').readAsStringSync(),
);

Verlauf antwort(String diagramme, {String kopf = ''}) => Verlauf.ausText(
  '{"version": 1, "zeitraum": "7t", "von": "2026-11-30", "bis": "2026-12-02", '
  '"achse": ['
  '{"label": "Mo", "lang": "Montag, 30.11.2026", "teilweise": false},'
  '{"label": "Di", "lang": "Dienstag, 01.12.2026", "teilweise": false},'
  '{"label": "Mi", "lang": "Mittwoch, 02.12.2026", "teilweise": true}],'
  '$kopf "diagramme": [$diagramme]}',
);

Finder flaeche(String id) => find.byKey(ValueKey<String>('diagramm-$id'));
Finder hinweis(String id) => find.byKey(ValueKey<String>('hinweis-$id'));
Finder legende(String id) => find.byKey(ValueKey<String>('legende-$id'));
Finder tabelle(String id) => find.byKey(ValueKey<String>('tabelle-$id'));
Finder tabellenKnopf(String id) =>
    find.byKey(ValueKey<String>('tabelle-knopf-$id'));

/// Text im Hinweis; Name und Wert einer Reihe stehen dort in einem Text,
/// Zahl und Einheit mit geschütztem Leerzeichen.
Finder inHinweis(String id, String text) => find.descendant(
  of: hinweis(id),
  matching: find.byWidgetPredicate(
    (Widget w) =>
        w is Text &&
        (w.data ?? w.textSpan?.toPlainText())?.replaceAll('\u00A0', ' ') ==
            text,
  ),
);

T maler<T extends CustomPainter>(WidgetTester tester, String id) =>
    tester.widget<CustomPaint>(flaeche(id)).painter! as T;

/// Wie viele Balken ein Diagramm zeigt: jeder Wert über 0.
int balken(VerlaufDiagramm d) =>
    <double?>[for (final VerlaufReihe r in d.reihen) ...r.werte]
        .where((double? w) => w != null && w > 0)
        .length;

int werte(VerlaufDiagramm d) =>
    <double?>[for (final VerlaufReihe r in d.reihen) ...r.werte]
        .where((double? w) => w != null)
        .length;

void main() {
  setUpAll(schriftLaden);

  Future<void> zeige(
    WidgetTester tester,
    Verlauf verlauf, {
    Brightness modus = Brightness.light,
    double schrift = 1,
    Size groesse = const Size(400, 4000),
  }) async {
    handy(tester, groesse);
    await tester.pumpWidget(
      mhSeite(<Widget>[MhVerlauf(verlauf)], modus: modus, schrift: schrift),
    );
    await tester.pump();
  }

  /// Tippt in die Zeichenfläche auf das Bündel [i].
  Future<void> tippeBuendel(WidgetTester tester, String id, int i) async {
    final GebuendeltPlan plan = maler<GebuendeltMaler>(tester, id).plan;
    final Size groesse = tester.getSize(flaeche(id));
    await tester.tapAt(
      tester.getTopLeft(flaeche(id)) + Offset(plan.xMitte(groesse, i), 80),
    );
    await tester.pump();
  }

  group('Kennzahlen', () {
    testWidgets('Wert, Einheit und Name; ohne Wert ein Strich', (
      WidgetTester tester,
    ) async {
      await zeige(tester, Verlauf.ausText(beispielVerlauf));

      final Finder kennzahlen = find.byKey(const Key('kennzahlen'));
      Finder darin(String text) =>
          find.descendant(of: kennzahlen, matching: find.text(text));
      expect(darin('13,4'), findsOneWidget);
      expect(darin('Ø Schlaf pro Tag'), findsOneWidget);
      // Ohne Wert steht der Strich allein, ohne Einheit.
      expect(darin('Std.'), findsOneWidget);
      expect(darin('–'), findsOneWidget);
      expect(darin('Längster Schlaf'), findsOneWidget);
      expect(darin('2'), findsOneWidget);
      expect(darin('Ø Unterbrechungen pro Nacht'), findsOneWidget);

      // Vorleseprogramme lesen Name, Wert und Einheit zusammen.
      expect(
        find.bySemanticsLabel('Ø Schlaf pro Tag: 13,4 Std.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Längster Schlaf: kein Wert'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Ø Unterbrechungen pro Nacht: 2'),
        findsOneWidget,
      );
    });

    testWidgets('höchstens drei', (WidgetTester tester) async {
      await zeige(
        tester,
        antwort(
          '{"id": "a", "art": "balken", "titel": "A", "reihen": [{"werte": [1, 2, 3]}]}',
          kopf:
              '"zusammenfassung": [{"name": "Eins", "wert": 1}, '
              '{"name": "Zwei", "wert": "2 von 7"}, {"name": "Drei", "wert": 2500}, '
              '{"name": "Vier", "wert": 4}],',
        ),
      );

      expect(find.text('Eins'), findsOneWidget);
      expect(find.text('2 von 7'), findsOneWidget);
      expect(find.text('2.500'), findsOneWidget);
      expect(find.text('Vier'), findsNothing);
    });

    testWidgets('keine Kennzahlen: kein leerer Block', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "a", "art": "balken", "titel": "A", "reihen": [{"werte": [1, 2, 3]}]}',
        ),
      );

      expect(find.byKey(const Key('kennzahlen')), findsNothing);
      expect(find.text('A'), findsOneWidget);
    });
  });

  group('Reihenfolge und Arten', () {
    testWidgets('jedes Diagramm der Antwort, in ihrer Reihenfolge', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      final List<String> titel = <String>[
        for (final MhDiagramm d in tester.widgetList<MhDiagramm>(
          find.byType(MhDiagramm),
        ))
          d.diagramm.titel,
      ];
      expect(titel, <String>[
        'Schlaf pro Tag',
        'Unterbrechungen pro Nacht',
        'Längster Schlaf am Stück',
        'Gründe der Unterbrechungen',
      ]);
      double oben(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(oben(titel[0]), lessThan(oben(titel[1])));
      expect(oben(titel[1]), lessThan(oben(titel[2])));
      expect(oben(titel[2]), lessThan(oben(titel[3])));
      // Die Titel sind Überschriften.
      expect(
        tester.getSemantics(find.text('Schlaf pro Tag')),
        isSemantics(isHeader: true, label: 'Schlaf pro Tag'),
      );
    });

    testWidgets('unbekannte Arten werden übersprungen', (
      WidgetTester tester,
    ) async {
      await zeige(tester, Verlauf.ausText(beispielVerlauf));

      expect(find.byType(MhDiagramm), findsNWidgets(4));
      expect(find.text('Noch unbekannt'), findsNothing);
      expect(find.text('Schlaf pro Tag'), findsOneWidget);
      expect(find.text('Zeitgetreu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gleiche id zweimal stört nicht', (WidgetTester tester) async {
      await zeige(
        tester,
        antwort(
          '{"id": "a", "art": "balken", "titel": "Erstes", "reihen": [{"werte": [1, 2, 3]}]},'
          '{"id": "a", "art": "kurve", "titel": "Zweites", "reihen": [{"werte": [1, 2, 3]}]}',
        ),
      );

      expect(find.text('Erstes'), findsOneWidget);
      expect(find.text('Zweites'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Balken', () {
    testWidgets('gestapelt: ein Rechteck je Wert über 0, ohne Rundung', (
      WidgetTester tester,
    ) async {
      final Verlauf v = datei('7t');
      await zeige(tester, v);

      final VerlaufDiagramm schlaf = v.diagramm('schlaf')!;
      expect(balken(schlaf), 13);
      expect(flaeche('schlaf'), paintsExactlyCountTimes(#drawRect, 13));
      expect(flaeche('schlaf'), paintsExactlyCountTimes(#drawRRect, 0));
      expect(
        flaeche('unterbrechungen'),
        paintsExactlyCountTimes(
          #drawRect,
          balken(v.diagramm('unterbrechungen')!),
        ),
      );
      // Fünf Zahlen an der y-Achse, sieben Tage an der x-Achse.
      expect(flaeche('schlaf'), paintsExactlyCountTimes(#drawParagraph, 12));
      // Fünf Gitterlinien, keine Hilfslinie.
      expect(flaeche('schlaf'), paintsExactlyCountTimes(#drawLine, 5));
    });

    testWidgets('einfach: gerundete Balken, Lücken bleiben frei', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "ml", "art": "balken", "titel": "Menge", "einheit": "ml", '
          '"reihen": [{"id": "ml", "name": "Menge", "farbe": "data-1", '
          '"werte": [null, 1800, 0]}]}',
        ),
      );

      expect(flaeche('ml'), paintsExactlyCountTimes(#drawRRect, 1));
      expect(flaeche('ml'), paintsExactlyCountTimes(#drawRect, 0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Hilfslinie und Hervorhebung, mit Legende', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "ml", "art": "balken", "titel": "Menge", "einheit": "ml", '
          '"reihen": [{"id": "ml", "name": "Menge", "farbe": "data-1", '
          '"werte": [1800, 2100, 900], "hervorheben": [false, true, false], '
          '"hervorheben_name": "Ziel erreicht"}], '
          '"linie": {"wert": 2000, "name": "Tagesziel"}}',
        ),
      );

      final GebuendeltMaler m = maler<GebuendeltMaler>(tester, 'ml');
      expect(m.plan.max, greaterThanOrEqualTo(2100));
      // Die gestrichelte Linie besteht aus vielen kurzen Strichen.
      expect(flaeche('ml'), isNot(paintsExactlyCountTimes(#drawLine, 5)));
      // Der Name der Linie steht an ihrem rechten Ende.
      expect(flaeche('ml'), paintsExactlyCountTimes(#drawParagraph, 5 + 3 + 1));

      Finder inLegende(String text) =>
          find.descendant(of: legende('ml'), matching: find.text(text));
      expect(inLegende('Ziel erreicht'), findsOneWidget);
      expect(inLegende('sonst'), findsOneWidget);
      expect(inLegende('Tagesziel 2.000 ml'), findsOneWidget);
      expect(inLegende('Menge'), findsNothing);
    });

    testWidgets('viele Bündel: Die Beschriftung wird ausgedünnt', (
      WidgetTester tester,
    ) async {
      final Verlauf v = datei('30t');
      await zeige(tester, v);

      expect(v.achse, hasLength(30));
      final GebuendeltMaler m = maler<GebuendeltMaler>(tester, 'schlaf');
      expect(m.plan.anzahl, 30);
      int texte = 0;
      expect(
        flaeche('schlaf'),
        paints..everything((Symbol methode, List<dynamic> _) {
          if (methode == #drawParagraph) texte++;
          return true;
        }),
      );
      // Auch die letzte Beschriftung (heute) steht da, aber längst nicht alle.
      expect(texte - 5, inInclusiveRange(4, 12));
      expect(
        flaeche('schlaf'),
        paintsExactlyCountTimes(#drawRect, balken(v.diagramm('schlaf')!)),
      );
    });
  });

  group('Kurve', () {
    testWidgets('eine Linie, ein Punkt je Wert, Lücke am Ende', (
      WidgetTester tester,
    ) async {
      final Verlauf v = datei('7t');
      await zeige(tester, v);

      final VerlaufDiagramm d = v.diagramm('laengster')!;
      expect(d.reihen.single.werte.last, isNull);
      expect(flaeche('laengster'), paintsExactlyCountTimes(#drawPath, 1));
      // Je Punkt ein gefüllter Kreis und sein Rand.
      expect(
        flaeche('laengster'),
        paintsExactlyCountTimes(#drawCircle, 2 * werte(d)),
      );
      // Eine einzelne Reihe braucht keine Legende.
      expect(legende('laengster'), findsNothing);
    });

    testWidgets('ein einziger Wert: ein Punkt, keine Ausnahme', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "k", "art": "kurve", "titel": "Kurve", "einheit": "Std.", '
          '"reihen": [{"id": "k", "name": "K", "farbe": "data-3", '
          '"werte": [null, 7, null]}]}',
        ),
      );

      expect(flaeche('k'), paintsExactlyCountTimes(#drawCircle, 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('zeitgetreu: Punkte nach ihrer Zeit, Hinweis und Tabelle', (
      WidgetTester tester,
    ) async {
      await zeige(tester, Verlauf.ausText(beispielVerlauf));

      final ZeitkurveMaler m = maler<ZeitkurveMaler>(tester, 'gewicht');
      expect(m.plan.punkte, hasLength(2));
      expect(flaeche('gewicht'), paintsExactlyCountTimes(#drawPath, 1));
      expect(flaeche('gewicht'), paintsExactlyCountTimes(#drawCircle, 4));

      final Size groesse = tester.getSize(flaeche('gewicht'));
      final Offset zweiter = m.plan.lage(groesse, m.plan.punkte[1]);
      await tester.tapAt(tester.getTopLeft(flaeche('gewicht')) + zweiter);
      await tester.pump();

      expect(inHinweis('gewicht', '02.12.2026, 08:15'), findsOneWidget);
      expect(inHinweis('gewicht', 'G 7 kg'), findsOneWidget);
      // Der gewählte Punkt ist gefüllt.
      expect(flaeche('gewicht'), paintsExactlyCountTimes(#drawCircle, 5));

      // Ein Tipp ins Leere schließt den Hinweis.
      await tester.tapAt(
        tester.getTopLeft(flaeche('gewicht')) +
            Offset(groesse.width / 2, groesse.height - 4),
      );
      await tester.pump();
      expect(hinweis('gewicht'), findsNothing);

      await tester.tap(tabellenKnopf('gewicht'));
      await tester.pump();
      Finder inTabelle(String text) =>
          find.descendant(of: tabelle('gewicht'), matching: find.text(text));
      expect(inTabelle('30.11.2026'), findsOneWidget);
      expect(inTabelle('6,71 kg'), findsOneWidget);
      expect(inTabelle('02.12.2026, 08:15'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Ring', () {
    testWidgets('ein Bogen je Segment, Summe in der Mitte, Legende', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      expect(flaeche('gruende'), paintsExactlyCountTimes(#drawArc, 3));
      expect(tester.getSize(flaeche('gruende')), const Size.square(160));
      expect(find.text('12'), findsOneWidget);
      expect(find.text('gesamt'), findsOneWidget);

      Finder inLegende(String text) =>
          find.descendant(of: legende('gruende'), matching: find.text(text));
      expect(inLegende('Stillen'), findsOneWidget);
      expect(inLegende('7'), findsOneWidget);
      expect(inLegende('58 %'), findsOneWidget);
      expect(inLegende('Windel'), findsOneWidget);
      expect(inLegende('17 %'), findsOneWidget);
      expect(inLegende('Sonstiges'), findsOneWidget);
      expect(inLegende('25 %'), findsOneWidget);
      // Breit genug: Ring links, Legende rechts.
      expect(
        tester.getTopLeft(legende('gruende')).dx,
        greaterThan(tester.getTopRight(flaeche('gruende')).dx),
      );
    });

    testWidgets('schmal oder große Schrift: Legende unter dem Ring', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'), groesse: const Size(340, 4000));
      expect(
        tester.getTopLeft(legende('gruende')).dy,
        greaterThan(tester.getBottomLeft(flaeche('gruende')).dy),
      );

      await zeige(tester, datei('7t'), schrift: 1.5);
      expect(
        tester.getTopLeft(legende('gruende')).dy,
        greaterThan(tester.getBottomLeft(flaeche('gruende')).dy),
      );
    });

    testWidgets('die Mitte wächst nicht mit der Schrift', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'), schrift: 2);

      expect(tester.getSize(find.text('12')).height, lessThan(40));
      expect(tester.getSize(flaeche('gruende')), const Size.square(160));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Einheit in der Mitte, lange Summe wird kleiner', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "ml", "art": "kreis", "titel": "Getränke", "einheit": "ml", '
          '"segmente": [{"id": "w", "name": "Wasser", "farbe": "data-1", "wert": 1234567.5}, '
          '{"id": "t", "name": "Tee mit ganz langem Namen", "farbe": "data-2", "wert": 2000}]}',
        ),
      );

      expect(find.text('1.236.567,5'), findsOneWidget);
      expect(find.text('ml'), findsOneWidget);
      // Die Summe bleibt im Loch des Rings.
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text('1.236.567,5'),
                matching: find.byType(FittedBox),
              ),
            )
            .width,
        lessThan(80),
      );
      // Lange Namen: Legende unter dem Ring.
      expect(
        tester.getTopLeft(legende('ml')).dy,
        greaterThan(tester.getBottomLeft(flaeche('ml')).dy),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Hinweis beim Antippen', () {
    testWidgets('zeigt den ausgeschriebenen Tag, alle Reihen und die Summe', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));
      expect(hinweis('schlaf'), findsNothing);

      await tippeBuendel(tester, 'schlaf', 3);

      expect(inHinweis('schlaf', 'Donnerstag, 03.12.2026'), findsOneWidget);
      expect(inHinweis('schlaf', 'Nacht 11,6 Std.'), findsOneWidget);
      expect(inHinweis('schlaf', 'Tag 4,4 Std.'), findsOneWidget);
      expect(inHinweis('schlaf', 'Gesamt 16 Std.'), findsOneWidget);
      expect(maler<GebuendeltMaler>(tester, 'schlaf').wahl, 3);
      // Die Fläche hinter dem Bündel ist ein weiteres Rechteck.
      expect(flaeche('schlaf'), paintsExactlyCountTimes(#drawRect, 14));
      // Nur dieses Diagramm zeigt einen Hinweis.
      expect(hinweis('unterbrechungen'), findsNothing);
    });

    testWidgets('steht neben der Stelle, nicht darüber', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));
      final GebuendeltPlan plan = maler<GebuendeltMaler>(tester, 'schlaf').plan;
      final Rect flaecheRect = tester.getRect(flaeche('schlaf'));
      final Size groesse = flaecheRect.size;

      // Linke Hälfte: Die Karte steht rechts.
      await tippeBuendel(tester, 'schlaf', 1);
      expect(
        tester.getRect(hinweis('schlaf')).left,
        greaterThan(flaecheRect.left + plan.xMitte(groesse, 1)),
      );

      // Rechte Hälfte: Die Karte steht links, neben der y-Achse.
      await tippeBuendel(tester, 'schlaf', 6);
      final Rect karte = tester.getRect(hinweis('schlaf'));
      expect(karte.right, lessThan(flaecheRect.left + plan.xMitte(groesse, 6)));
      expect(karte.left, greaterThanOrEqualTo(flaecheRect.left + plan.links));
      expect(
        inHinweis('schlaf', 'Sonntag, 06.12.2026 (läuft noch)'),
        findsOneWidget,
      );
    });

    testWidgets('zweiter Tipp oder Tipp auf die Achse schließt ihn', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      await tippeBuendel(tester, 'schlaf', 2);
      expect(hinweis('schlaf'), findsOneWidget);
      await tippeBuendel(tester, 'schlaf', 2);
      expect(hinweis('schlaf'), findsNothing);

      await tippeBuendel(tester, 'schlaf', 2);
      expect(hinweis('schlaf'), findsOneWidget);
      await tester.tapAt(
        tester.getTopLeft(flaeche('schlaf')) + const Offset(3, 80),
      );
      await tester.pump();
      expect(hinweis('schlaf'), findsNothing);
      expect(maler<GebuendeltMaler>(tester, 'schlaf').wahl, isNull);
    });

    testWidgets('eine Reihe: ohne Summe; eine Lücke ist ein Strich', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      await tippeBuendel(tester, 'laengster', 6);

      expect(
        inHinweis('laengster', 'Sonntag, 06.12.2026 (läuft noch)'),
        findsOneWidget,
      );
      expect(inHinweis('laengster', 'Längster Schlaf –'), findsOneWidget);
      expect(
        find.descendant(
          of: hinweis('laengster'),
          matching: find.textContaining('Gesamt'),
        ),
        findsNothing,
      );
    });

    testWidgets('große Schrift: Namen brechen nicht mitten im Wort um', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        datei('7t'),
        schrift: 2,
        groesse: const Size(360, 6000),
      );

      await tippeBuendel(tester, 'unterbrechungen', 5);

      final Finder zeile = inHinweis('unterbrechungen', 'Sonstiges 0');
      expect(zeile, findsOneWidget);
      // Eine Zeile hoch: „Sonstiges“ und sein Wert stehen nebeneinander.
      expect(
        tester.getSize(zeile).height,
        closeTo(
          tester.getSize(inHinweis('unterbrechungen', 'Windel 1')).height,
          0.5,
        ),
      );
    });

    testWidgets('eine neue Antwort schließt den Hinweis', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));
      await tippeBuendel(tester, 'schlaf', 2);
      expect(hinweis('schlaf'), findsOneWidget);

      await zeige(tester, datei('7t'));

      expect(hinweis('schlaf'), findsNothing);
    });

    testWidgets('ein hoher Hinweis schiebt nach unten, statt zu verdecken', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        datei('7t'),
        schrift: 2,
        groesse: const Size(360, 6000),
      );
      final double vorher = tester.getTopLeft(legende('unterbrechungen')).dy;

      await tippeBuendel(tester, 'unterbrechungen', 5);

      final Rect karte = tester.getRect(hinweis('unterbrechungen'));
      expect(
        tester.getTopLeft(legende('unterbrechungen')).dy,
        greaterThanOrEqualTo(karte.bottom),
      );
      expect(
        tester.getTopLeft(legende('unterbrechungen')).dy,
        greaterThanOrEqualTo(vorher),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Werte als Tabelle', () {
    testWidgets('klappt auf und zu, eine Zeile je Bündel', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));
      expect(find.text('Werte als Tabelle'), findsNWidgets(3));
      expect(tabelle('schlaf'), findsNothing);
      expect(
        tester.getSemantics(tabellenKnopf('schlaf')),
        isSemantics(
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
          label: 'Werte als Tabelle',
        ),
      );

      await tester.tap(tabellenKnopf('schlaf'));
      await tester.pump();

      Finder darin(String text) =>
          find.descendant(of: tabelle('schlaf'), matching: find.text(text));
      expect(find.text('Tabelle ausblenden'), findsOneWidget);
      expect(find.text('Werte als Tabelle'), findsNWidgets(2));
      expect(darin('Montag, 30.11.2026'), findsOneWidget);
      expect(darin('Nacht 10,9 Std.'), findsOneWidget);
      expect(darin('Tag 3,5 Std.'), findsNWidgets(2));
      expect(darin('Tag 4,3 Std.'), findsOneWidget);
      expect(darin('Sonntag, 06.12.2026 (läuft noch)'), findsOneWidget);
      expect(darin('Tag 0 Std.'), findsOneWidget);
      expect(
        find.descendant(
          of: tabelle('schlaf'),
          matching: find.byType(MergeSemantics),
        ),
        findsNWidgets(7),
      );
      expect(
        tester.getSemantics(tabellenKnopf('schlaf')),
        isSemantics(
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
          label: 'Tabelle ausblenden',
        ),
      );

      await tester.tap(tabellenKnopf('schlaf'));
      await tester.pump();
      expect(tabelle('schlaf'), findsNothing);
      expect(find.text('Werte als Tabelle'), findsNWidgets(3));
    });

    testWidgets('eine Reihe: Wert rechts, Lücke als Strich', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      await tester.tap(tabellenKnopf('laengster'));
      await tester.pump();

      Finder darin(String text) =>
          find.descendant(of: tabelle('laengster'), matching: find.text(text));
      expect(darin('Montag, 30.11.2026'), findsOneWidget);
      expect(darin('11,1 Std.'), findsNWidgets(2));
      expect(darin('–'), findsOneWidget);
      expect(
        tester.getTopLeft(darin('10,5 Std.')).dx,
        greaterThan(tester.getTopRight(darin('Dienstag, 01.12.2026')).dx),
      );
    });

    testWidgets('eine Zeile liest sich am Stück vor', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));
      await tester.tap(tabellenKnopf('schlaf'));
      await tester.pump();

      expect(
        find.bySemanticsLabel(
          RegExp(r'^Montag, 30\.11\.2026\s+Nacht 10,9 Std\.\s+Tag 3,5 Std\.$'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('das Symbol des Knopfs steht bündig unter dem Titel', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      final double titel = tester.getTopLeft(find.text('Schlaf pro Tag')).dx;
      final double symbol = tester
          .getTopLeft(
            find.descendant(
              of: tabellenKnopf('schlaf'),
              matching: find.byType(MhSymbol),
            ),
          )
          .dx;
      expect(symbol, closeTo(titel, 0.5));
    });

    testWidgets('der Knopf ist mindestens 48 hoch', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      for (final String id in <String>[
        'schlaf',
        'unterbrechungen',
        'laengster',
      ]) {
        expect(
          tester.getSize(tabellenKnopf(id)).height,
          greaterThanOrEqualTo(48),
        );
      }
      // Der Ring zeigt seine Werte schon in der Legende.
      expect(tabellenKnopf('gruende'), findsNothing);
    });
  });

  group('Legende', () {
    testWidgets('mehrere Reihen: Punkt und Name je Reihe', (
      WidgetTester tester,
    ) async {
      await zeige(tester, datei('7t'));

      Finder darin(String id, String text) =>
          find.descendant(of: legende(id), matching: find.text(text));
      expect(darin('schlaf', 'Nacht'), findsOneWidget);
      expect(darin('schlaf', 'Tag'), findsOneWidget);
      expect(darin('unterbrechungen', 'Stillen'), findsOneWidget);
      expect(darin('unterbrechungen', 'Windel'), findsOneWidget);
      expect(darin('unterbrechungen', 'Sonstiges'), findsOneWidget);
    });

    testWidgets('Hilfslinie: Name mit Wert, außer er steht schon im Namen', (
      WidgetTester tester,
    ) async {
      await zeige(tester, Verlauf.ausText(beispielVerlauf));
      expect(
        find.descendant(
          of: legende('schlaf'),
          matching: find.text('Richtwert 12 Std.'),
        ),
        findsOneWidget,
      );

      await zeige(
        tester,
        antwort(
          '{"id": "t", "art": "kurve", "titel": "Temperatur", "einheit": "°C", '
          '"reihen": [{"id": "t", "name": "T", "farbe": "data-1", "werte": [37, 38.5, 37.2]}], '
          '"linie": {"wert": 38, "name": "38 °C"}}',
        ),
      );
      expect(
        find.descendant(of: legende('t'), matching: find.text('38 °C')),
        findsOneWidget,
      );
    });
  });

  group('leer', () {
    testWidgets('ein Diagramm ohne Werte: ein Satz statt leerer Achsen', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "a", "art": "balken", "titel": "Mit Werten", "reihen": [{"werte": [1, 2, 3]}]},'
          '{"id": "b", "art": "kurve", "titel": "Ohne Werte", "reihen": [{"werte": [null, null, null]}]},'
          '{"id": "c", "art": "kreis", "titel": "Ohne Segmente", "segmente": []}',
        ),
      );

      expect(find.text('Mit Werten'), findsOneWidget);
      expect(find.text('Ohne Werte'), findsOneWidget);
      expect(find.text('Ohne Segmente'), findsOneWidget);
      expect(
        find.text('Noch keine Werte in diesem Zeitraum'),
        findsNWidgets(2),
      );
      expect(flaeche('a'), findsOneWidget);
      expect(flaeche('b'), findsNothing);
      expect(flaeche('c'), findsNothing);
      expect(tabellenKnopf('b'), findsNothing);
    });

    testWidgets('alles leer: ein Satz für die ganze Ansicht', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        antwort(
          '{"id": "a", "art": "balken", "titel": "Schlaf pro Tag", "reihen": [{"werte": [0, 0, null]}]},'
          '{"id": "b", "art": "kurve", "titel": "Längster", "reihen": [{"werte": [null, null, null]}]}',
          kopf: '"zusammenfassung": [{"name": "Ø Schlaf pro Tag", "wert": 0, "einheit": "Std."}],',
        ),
      );

      expect(
        find.text('In diesem Zeitraum gibt es noch keine Daten.'),
        findsOneWidget,
      );
      expect(find.byType(MhDiagramm), findsNothing);
      expect(find.byKey(const Key('kennzahlen')), findsNothing);
      expect(find.text('Noch keine Werte in diesem Zeitraum'), findsNothing);
    });

    testWidgets('keine Diagramme oder nur unbekannte: derselbe Satz', (
      WidgetTester tester,
    ) async {
      await zeige(tester, antwort(''));
      expect(
        find.text('In diesem Zeitraum gibt es noch keine Daten.'),
        findsOneWidget,
      );

      await zeige(
        tester,
        antwort('{"id": "x", "art": "zukunft", "titel": "Neu"}'),
      );
      expect(
        find.text('In diesem Zeitraum gibt es noch keine Daten.'),
        findsOneWidget,
      );
      expect(find.text('Neu'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Farben', () {
    for (final (Brightness modus, MhFarben f) in <(Brightness, MhFarben)>[
      (Brightness.light, MhFarben.hell),
      (Brightness.dark, MhFarben.dunkel),
    ]) {
      testWidgets('${modus.name}: nur die Tokens data-1 bis data-6', (
        WidgetTester tester,
      ) async {
        await zeige(tester, datei('7t'), modus: modus);

        expect(maler<GebuendeltMaler>(tester, 'schlaf').farben, <Color>[
          f.data3,
          f.data2,
        ]);
        expect(
          maler<GebuendeltMaler>(tester, 'unterbrechungen').farben,
          <Color>[f.data1, f.data2, f.data5],
        );
        expect(maler<GebuendeltMaler>(tester, 'laengster').farben, <Color>[
          f.data3,
        ]);
        expect(maler<RingMaler>(tester, 'gruende').farben, <Color>[
          f.data1,
          f.data2,
          f.data5,
        ]);
        final DiagrammStil stil = maler<GebuendeltMaler>(
          tester,
          'schlaf',
        ).plan.stil;
        expect(stil.gitter, f.border);
        expect(stil.achse, f.textSecondary);
        expect(stil.hilfslinie, f.textTertiary);
        expect(stil.grund, f.bg);

        // Der erste Balken (Nacht am Montag) trägt die Farbe der Reihe.
        expect(flaeche('schlaf'), paints..rect(color: f.data3));
        // Das laufende Bündel ist zurückgenommen.
        expect(
          flaeche('schlaf'),
          paints..something((Symbol methode, List<dynamic> werte) {
            if (methode != #drawRect) return false;
            final Paint farbe = werte[1] as Paint;
            return (farbe.color.a - 0.7).abs() < 0.01;
          }),
        );
      });
    }
  });

  group('Vorlesetext', () {
    testWidgets('jedes Diagramm trägt Titel und Kernaussage', (
      WidgetTester tester,
    ) async {
      final Verlauf v = datei('7t');
      await zeige(tester, v);

      for (final VerlaufDiagramm d in v.diagramme) {
        final SemanticsNode knoten = tester.getSemantics(
          find.bySemanticsLabel(diagrammAnsage(d, v)),
        );
        expect(knoten.label, startsWith(d.titel), reason: d.id);
        expect(
          knoten.flagsCollection.isImage,
          isTrue,
          reason: '${d.id} ist als Bild gekennzeichnet',
        );
      }
      expect(
        tester
            .getSemantics(
              find.bySemanticsLabel(diagrammAnsage(v.diagramm('schlaf')!, v)),
            )
            .hint,
        'Alle Werte stehen darunter als Tabelle.',
      );
    });

    test('gestapelte Balken: Zeitraum, höchster und letzter Wert', () {
      final Verlauf v = datei('7t');
      expect(
        diagrammAnsage(v.diagramm('schlaf')!, v),
        'Schlaf pro Tag. Montag, 30.11.2026 bis Sonntag, 06.12.2026. '
        'Höchster Wert Donnerstag, 03.12.2026: Nacht 11,6 Std., Tag 4,4 Std., '
        'zusammen 16 Std. '
        'Zuletzt Sonntag, 06.12.2026 (läuft noch): Nacht 6,5 Std., Tag 0 Std.',
      );
    });

    test('Kurve: Der letzte Wert ist der letzte vor der Lücke', () {
      final Verlauf v = datei('7t');
      expect(
        diagrammAnsage(v.diagramm('laengster')!, v),
        'Längster Schlaf am Stück. Montag, 30.11.2026 bis Sonntag, 06.12.2026. '
        'Höchster Wert Mittwoch, 02.12.2026: 11,5 Std. '
        'Zuletzt Samstag, 05.12.2026: 11,1 Std.',
      );
    });

    test('Ring: Segmente mit Wert und Anteil', () {
      final Verlauf v = datei('7t');
      expect(
        diagrammAnsage(v.diagramm('gruende')!, v),
        'Gründe der Unterbrechungen: Stillen 7, 58 %; Windel 2, 17 %; '
        'Sonstiges 3, 25 %',
      );
    });

    test('zeitgetreue Kurve: Zahl der Messwerte und der letzte', () {
      final Verlauf v = Verlauf.ausText(beispielVerlauf);
      expect(
        diagrammAnsage(v.diagramm('gewicht')!, v),
        'Zeitgetreu. 2 Messwerte seit 30.11.2026. '
        'Zuletzt 02.12.2026, 08:15: G 7 kg.',
      );
    });

    test('ohne Werte bleibt der Titel', () {
      final Verlauf v = antwort(
        '{"id": "a", "art": "balken", "titel": "Leer", "reihen": [{"werte": [null]}]},'
        '{"id": "b", "art": "kurve", "achse": "zeit", "titel": "Auch leer", "reihen": []}',
      );
      expect(diagrammAnsage(v.diagramme[0], v), 'Leer');
      expect(diagrammAnsage(v.diagramme[1], v), 'Auch leer');
    });
  });

  group('Zeitraum-Schalter', () {
    testWidgets('vier Zeiträume, kurz beschriftet, ausgeschrieben vorgelesen', (
      WidgetTester tester,
    ) async {
      final List<String> gewaehlt = <String>[];
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhVerlaufSchalter(
            zeitraeume: verlaufZeitraeume,
            gewaehlt: '30t',
            onWahl: gewaehlt.add,
          ),
        ]),
      );

      for (final String name in <String>['7 T', '30 T', '6 M', '1 J']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('30 Tage')),
        isSemantics(
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
          label: '30 Tage',
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('1 Jahr')),
        isSemantics(
          isButton: true,
          isSelected: false,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
          label: '1 Jahr',
        ),
      );
      expect(find.bySemanticsLabel('7 Tage'), findsOneWidget);
      expect(find.bySemanticsLabel('6 Monate'), findsOneWidget);

      await tester.tap(find.text('6 M'));
      await tester.tap(find.text('7 T'));
      expect(gewaehlt, <String>['6m', '7t']);

      // Jede Tippfläche ist mindestens 48 hoch.
      expect(
        tester.getSize(find.byType(MhVerlaufSchalter)).height,
        greaterThanOrEqualTo(48),
      );
    });

    test('unbekannte Schlüssel bleiben, wie sie sind', () {
      expect(mhZeitraumName('alles'), 'Alles');
      expect(mhZeitraumName('3w'), '3w');
      expect(mhZeitraumLang('3w'), '3w');
    });
  });

  group('alle vier Beispieldateien', () {
    for (final String zeitraum in verlaufZeitraeume) {
      testWidgets('$zeitraum wird vollständig gezeichnet', (
        WidgetTester tester,
      ) async {
        final Verlauf v = datei(zeitraum);
        await zeige(tester, v);

        expect(v.zeitraum, zeitraum);
        expect(v.diagramme, isNotEmpty);
        expect(find.byType(MhDiagramm), findsNWidgets(v.diagramme.length));
        expect(find.byKey(const Key('kennzahlen')), findsOneWidget);
        for (final VerlaufKennzahl k in v.zusammenfassung) {
          expect(find.text(k.name), findsOneWidget, reason: k.name);
        }
        for (final VerlaufDiagramm d in v.diagramme) {
          expect(find.text(d.titel), findsOneWidget, reason: d.titel);
          expect(flaeche(d.id), findsOneWidget, reason: d.id);
          switch (d.art) {
            case VerlaufArt.balken:
              final GebuendeltMaler m = maler<GebuendeltMaler>(tester, d.id);
              expect(m.plan.anzahl, v.achse.length);
              expect(balken(d), greaterThan(0), reason: d.id);
              expect(
                flaeche(d.id),
                paintsExactlyCountTimes(#drawRect, balken(d)),
                reason: d.id,
              );
            case VerlaufArt.kurve:
              expect(
                flaeche(d.id),
                paintsExactlyCountTimes(#drawCircle, 2 * werte(d)),
                reason: d.id,
              );
              expect(
                flaeche(d.id),
                paintsExactlyCountTimes(#drawPath, d.reihen.length),
                reason: d.id,
              );
            case VerlaufArt.kreis:
              expect(
                flaeche(d.id),
                paintsExactlyCountTimes(#drawArc, d.segmente.length),
                reason: d.id,
              );
            case VerlaufArt.unbekannt:
              fail('unbekannte Art in den Beispieldaten: ${d.id}');
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('große Schrift, hell und dunkel', () {
    for (final String zeitraum in verlaufZeitraeume) {
      for (final Brightness modus in Brightness.values) {
        testWidgets('$zeitraum ${modus.name}: Schrift 2,0 ohne Überlauf', (
          WidgetTester tester,
        ) async {
          final Verlauf v = datei(zeitraum);
          await zeige(
            tester,
            v,
            modus: modus,
            schrift: 2,
            groesse: const Size(360, 12000),
          );
          expect(tester.takeException(), isNull);

          // Mit Hinweis und aufgeklappter Tabelle an jedem Diagramm.
          for (final VerlaufDiagramm d in v.diagramme) {
            if (d.art == VerlaufArt.kreis) continue;
            await tippeBuendel(tester, d.id, v.achse.length - 1);
            expect(hinweis(d.id), findsOneWidget, reason: d.id);
            await tester.tap(tabellenKnopf(d.id));
            await tester.pump();
            expect(tabelle(d.id), findsOneWidget, reason: d.id);
          }
          expect(tester.takeException(), isNull);

          // Nichts ragt seitlich über den Rand.
          for (final Element e in find.byType(Text).evaluate()) {
            final RenderBox kasten = e.renderObject! as RenderBox;
            final Offset ort = kasten.localToGlobal(Offset.zero);
            expect(ort.dx, greaterThanOrEqualTo(0));
            expect(ort.dx + kasten.size.width, lessThanOrEqualTo(360.5));
          }
        });
      }
    }

    testWidgets('schmales Gerät mit Hilfslinie und zeitgetreuer Kurve', (
      WidgetTester tester,
    ) async {
      await zeige(
        tester,
        Verlauf.ausText(beispielVerlauf),
        modus: Brightness.dark,
        schrift: 2,
        groesse: const Size(320, 8000),
      );
      expect(tester.takeException(), isNull);

      final ZeitkurveMaler m = maler<ZeitkurveMaler>(tester, 'gewicht');
      final Size groesse = tester.getSize(flaeche('gewicht'));
      await tester.tapAt(
        tester.getTopLeft(flaeche('gewicht')) +
            m.plan.lage(groesse, m.plan.punkte[0]),
      );
      await tester.pump();
      expect(hinweis('gewicht'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
