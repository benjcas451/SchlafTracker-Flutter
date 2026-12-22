import 'dart:io';
import 'dart:ui' show CheckedState;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/widgets/mh.dart';

import '../hilfen/widget_hilfen.dart';

void main() {
  setUpAll(schriftLaden);

  testWidgets('die Tests messen mit Figtree, nicht mit der Ersatzschrift', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      mhSeite(const <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: Text('Schläfchen', style: MhTypo.body),
        ),
      ]),
    );

    // In der Ersatzschrift wäre jedes Zeichen 16 breit, zusammen 160.
    final double breite = tester.getSize(find.text('Schläfchen')).width;
    expect(breite, greaterThan(60));
    expect(breite, lessThan(100));
  });

  group('Symbole', () {
    test('jedes benannte Symbol liegt als Datei vor, und keine ist übrig', () {
      final Set<String> dateien = Directory('assets/icons')
          .listSync()
          .whereType<File>()
          .map((File f) => f.uri.pathSegments.last)
          .toSet();
      expect(dateien, <String>{
        for (final String name in MhSymbole.alle) '$name.svg',
      });
    });

    test('alle Symbole lassen sich einfärben (currentColor, 24er-Raster)', () {
      for (final String name in MhSymbole.alle) {
        final String svg = File(MhSymbole.pfad(name)).readAsStringSync();
        expect(svg, contains('viewBox="0 0 24 24"'), reason: name);
        expect(svg, contains('stroke="currentColor"'), reason: name);
        expect(svg, contains('stroke-width="1.5"'), reason: name);
        expect(
          RegExp('#[0-9a-fA-F]{3,8}').hasMatch(svg),
          isFalse,
          reason: '$name: keine feste Farbe',
        );
      }
    });

    testWidgets('MhSymbol nimmt die Farbe aus dem Theme', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        mhSeite(const <Widget>[
          MhSymbol(MhSymbole.sleep),
          MhSymbol(
            MhSymbole.alert,
            farbe: Color(0xFF112233),
            beschreibung: 'Achtung',
          ),
        ]),
      );
      await tester.pumpAndSettle();

      final List<SvgPicture> bilder = tester
          .widgetList<SvgPicture>(find.byType(SvgPicture))
          .toList();
      expect(bilder, hasLength(2));
      expect(
        bilder[0].colorFilter,
        const ColorFilter.mode(Color(0xFF2E332F), BlendMode.srcIn),
        reason: 'Textfarbe des hellen Themes',
      );
      expect(
        bilder[1].colorFilter,
        const ColorFilter.mode(Color(0xFF112233), BlendMode.srcIn),
      );
      expect(bilder[0].excludeFromSemantics, isTrue);
      expect(find.bySemanticsLabel('Achtung'), findsOneWidget);
    });

    testWidgets(
      'Symbole wachsen mit der Schrift, höchstens auf das 1,5-Fache',
      (WidgetTester tester) async {
        Future<double> breite(double schrift) async {
          await tester.pumpWidget(
            mhSeite(const <Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: MhSymbol(MhSymbole.plus),
              ),
            ], schrift: schrift),
          );
          return tester.getSize(find.byType(SvgPicture)).width;
        }

        expect(await breite(1), 20);
        expect(await breite(1.3), closeTo(26, 0.01));
        expect(await breite(2), 30);
        expect(await breite(0.8), 20, reason: 'nie kleiner als das Maß');
      },
    );

    testWidgets('Symbol-Knopf: Beschreibung, 48er Tippfläche, Tipp', (
      WidgetTester tester,
    ) async {
      int tipps = 0;
      await tester.pumpWidget(
        mhSeite(<Widget>[
          Row(
            children: <Widget>[
              MhSymbolKnopf(
                MhSymbole.sliders,
                beschreibung: 'Einstellungen',
                onPressed: () => tipps++,
              ),
              const MhSymbolKnopf(
                MhSymbole.refresh,
                beschreibung: 'Aktualisieren',
                onPressed: null,
              ),
            ],
          ),
        ]),
      );

      final Finder knopf = find.byTooltip('Einstellungen');
      expect(knopf, findsOneWidget);
      final Size groesse = tester.getSize(
        find.ancestor(of: knopf, matching: find.byType(IconButton)),
      );
      expect(groesse.width, greaterThanOrEqualTo(48));
      expect(groesse.height, greaterThanOrEqualTo(48));

      await tester.tap(knopf);
      expect(tipps, 1);

      await tester.tap(find.byTooltip('Aktualisieren'));
      expect(tipps, 1, reason: 'gesperrt');
    });
  });

  group('Knöpfe', () {
    testWidgets('Haupt-, Neben-, Text- und Löschen-Knopf melden den Tipp', (
      WidgetTester tester,
    ) async {
      final List<String> tipps = <String>[];
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhHauptKnopf('Schläft jetzt', onPressed: () => tipps.add('haupt')),
          MhNebenKnopf(
            'Nachtragen',
            symbol: MhSymbole.plus,
            onPressed: () => tipps.add('neben'),
          ),
          MhTextKnopf('Abbrechen', onPressed: () => tipps.add('text')),
          MhLoeschenKnopf('Löschen', onPressed: () => tipps.add('loeschen')),
          const MhHauptKnopf('Gesperrt', onPressed: null),
        ]),
      );

      await tester.tap(find.text('Schläft jetzt'));
      await tester.tap(find.text('Nachtragen'));
      await tester.tap(find.text('Abbrechen'));
      await tester.tap(find.text('Löschen'));
      await tester.tap(find.text('Gesperrt'));

      expect(tipps, <String>['haupt', 'neben', 'text', 'loeschen']);
    });

    testWidgets('Farben: Hauptaktion in primary, Löschen in danger', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhHauptKnopf('Speichern', onPressed: () {}),
          MhLoeschenKnopf('Löschen', onPressed: () {}),
        ]),
      );

      final Material flaeche = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(FilledButton),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(flaeche.color, MhFarben.hell.primary);

      final RichText rot = tester.widget<RichText>(
        find.descendant(
          of: find.byType(TextButton),
          matching: find.byType(RichText),
        ),
      );
      expect(rot.text.style!.color, MhFarben.hell.danger);
    });

    testWidgets('kleine Knöpfe behalten die Tippfläche von 48', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        mhSeite(<Widget>[
          Row(
            children: <Widget>[
              MhNebenKnopf(
                'Nachtragen',
                groesse: MhKnopfGroesse.klein,
                onPressed: () {},
              ),
            ],
          ),
          MhHauptKnopf(
            'Aufgewacht',
            groesse: MhKnopfGroesse.gross,
            voll: true,
            onPressed: () {},
          ),
        ]),
      );

      expect(
        tester.getSize(find.byType(OutlinedButton)).height,
        greaterThanOrEqualTo(48),
      );
      final Size gross = tester.getSize(find.byType(FilledButton));
      expect(gross.height, greaterThanOrEqualTo(60));
      expect(gross.width, handyKleinBreite(tester));
    });
  });

  group('Kopf', () {
    testWidgets('Startseite: Titel als Überschrift, Symbole daneben', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        mhRahmen(
          Scaffold(
            body: SafeArea(
              child: Column(
                children: <Widget>[
                  MhKopf(
                    titel: 'Schläfchen-Tracker',
                    symbole: <Widget>[
                      MhSymbolKnopf(
                        MhSymbole.sliders,
                        beschreibung: 'Einstellungen',
                        onPressed: () {},
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Schläfchen-Tracker'), findsOneWidget);
      expect(find.text('Zurück'), findsNothing);
      expect(
        tester.getSemantics(find.text('Schläfchen-Tracker')),
        matchesSemantics(label: 'Schläfchen-Tracker', isHeader: true),
      );
      // Symbol und Titel stehen in derselben Zeile.
      expect(
        tester.getCenter(find.byTooltip('Einstellungen')).dy,
        closeTo(tester.getCenter(find.text('Schläfchen-Tracker')).dy, 1),
      );
    });

    testWidgets('Unterseite: „Zurück“ meldet den Tipp', (
      WidgetTester tester,
    ) async {
      int zurueck = 0;
      await tester.pumpWidget(
        mhRahmen(
          Scaffold(
            body: SafeArea(
              child: Column(
                children: <Widget>[
                  MhKopf(titel: 'Einstellungen', onZurueck: () => zurueck++),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Zurück'));
      expect(zurueck, 1);
      expect(
        tester.getTopLeft(find.text('Zurück')).dy,
        lessThan(tester.getTopLeft(find.text('Einstellungen')).dy),
      );
    });

    testWidgets('große Schrift: Symbole rücken über den Titel', (
      WidgetTester tester,
    ) async {
      handy(tester);
      await tester.pumpWidget(
        mhRahmen(
          Scaffold(
            body: SafeArea(
              child: Column(
                children: <Widget>[
                  MhKopf(
                    titel: 'Schläfchen-Tracker',
                    symbole: <Widget>[
                      MhSymbolKnopf(
                        MhSymbole.refresh,
                        beschreibung: 'Aktualisieren',
                        onPressed: () {},
                      ),
                      MhSymbolKnopf(
                        MhSymbole.sliders,
                        beschreibung: 'Einstellungen',
                        onPressed: () {},
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          schrift: 2,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.byTooltip('Einstellungen')).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.text('Schläfchen-Tracker')).dy,
        ),
      );
    });
  });

  group('Segmente', () {
    testWidgets('Tipp wählt, das gewählte Segment ist markiert', (
      WidgetTester tester,
    ) async {
      int gewaehlt = 0;
      await tester.pumpWidget(
        mhSeite(<Widget>[
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) => MhSegmente(
              optionen: const <String>['Eintragen', 'Verlauf'],
              gewaehlt: gewaehlt,
              onWahl: (int i) => setState(() => gewaehlt = i),
            ),
          ),
        ]),
      );

      expect(
        tester.getSemantics(find.text('Eintragen')),
        matchesSemantics(
          label: 'Eintragen',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );

      await tester.tap(find.text('Verlauf'));
      await tester.pump();

      expect(gewaehlt, 1);
      expect(
        tester
            .getSemantics(find.text('Verlauf'))
            .flagsCollection
            .isSelected
            .toBoolOrNull(),
        isTrue,
      );
      expect(
        tester.getSize(find.byType(MhSegmente)).height,
        greaterThanOrEqualTo(48),
      );
    });
  });

  group('Zähler', () {
    Future<List<int>> zaehler(
      WidgetTester tester, {
      required int wert,
      bool gesperrt = false,
    }) async {
      final List<int> schritte = <int>[];
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhZaehler(
            name: 'Stillen',
            wert: wert,
            onAenderung: gesperrt ? null : schritte.add,
          ),
        ]),
      );
      return schritte;
    }

    testWidgets('Plus und Minus melden den Schritt', (
      WidgetTester tester,
    ) async {
      final List<int> schritte = await zaehler(tester, wert: 3);

      expect(find.text('Stillen'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byTooltip('Stillen: eine mehr'));
      await tester.tap(find.byTooltip('Stillen: eine weniger'));

      expect(schritte, <int>[1, -1]);
    });

    testWidgets('bei 0 ist Minus gesperrt', (WidgetTester tester) async {
      final List<int> schritte = await zaehler(tester, wert: 0);

      await tester.tap(find.byTooltip('Stillen: eine weniger'));
      await tester.tap(find.byTooltip('Stillen: eine mehr'));

      expect(schritte, <int>[1]);
    });

    testWidgets('bei 20 ist Plus gesperrt', (WidgetTester tester) async {
      final List<int> schritte = await zaehler(tester, wert: 20);

      await tester.tap(find.byTooltip('Stillen: eine mehr'));
      await tester.tap(find.byTooltip('Stillen: eine weniger'));

      expect(schritte, <int>[-1]);
    });

    testWidgets('ohne Empfänger sind beide gesperrt', (
      WidgetTester tester,
    ) async {
      final List<int> schritte = await zaehler(tester, wert: 5, gesperrt: true);

      await tester.tap(find.byTooltip('Stillen: eine mehr'));
      await tester.tap(find.byTooltip('Stillen: eine weniger'));

      expect(schritte, isEmpty);
    });

    testWidgets('Vorleseprogramme hören Namen und Wert', (
      WidgetTester tester,
    ) async {
      await zaehler(tester, wert: 4);

      expect(
        tester.getSemantics(find.text('4')),
        matchesSemantics(label: 'Stillen', value: '4'),
      );
    });
  });

  group('Meldungsleiste', () {
    testWidgets('Text, Titel, Knöpfe und Schließen', (
      WidgetTester tester,
    ) async {
      final List<String> tipps = <String>[];
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhHinweis(
            'Vermutlich fehlt das Ende.',
            titel: 'Überfällig',
            art: MhHinweisArt.warnung,
            aktionen: <Widget>[
              MhNebenKnopf(
                'Ende eintragen',
                groesse: MhKnopfGroesse.klein,
                onPressed: () => tipps.add('ende'),
              ),
            ],
            onSchliessen: () => tipps.add('zu'),
          ),
        ]),
      );

      expect(find.text('Überfällig'), findsOneWidget);
      expect(find.text('Vermutlich fehlt das Ende.'), findsOneWidget);
      await tester.tap(find.text('Ende eintragen'));
      await tester.tap(find.byTooltip('Meldung schließen'));

      expect(tipps, <String>['ende', 'zu']);
    });

    testWidgets('jede Art hat ihre getönte Fläche', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        mhSeite(const <Widget>[
          MhHinweis('Info'),
          MhHinweis('Erfolg', art: MhHinweisArt.erfolg),
          MhHinweis('Warnung', art: MhHinweisArt.warnung),
          MhHinweis('Fehler', art: MhHinweisArt.fehler),
        ], modus: Brightness.dark),
      );

      Color? grund(String text) =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(
                              of: find.text(text),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color;

      const MhFarben f = MhFarben.dunkel;
      expect(grund('Info'), f.infoBg);
      expect(grund('Erfolg'), f.successBg);
      expect(grund('Warnung'), f.warningBg);
      expect(grund('Fehler'), f.errorBg);
    });
  });

  group('Zeilen', () {
    testWidgets('Schalterzeile: Tipp auf die Zeile schaltet um', (
      WidgetTester tester,
    ) async {
      bool an = false;
      await tester.pumpWidget(
        mhSeite(<Widget>[
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) =>
                MhSchalterZeile(
                  titel: 'Erinnerung',
                  untertitel: 'Nur ein Beispiel',
                  an: an,
                  onWechsel: (bool wert) => setState(() => an = wert),
                ),
          ),
        ]),
      );

      await tester.tap(find.text('Erinnerung'));
      await tester.pump();
      expect(an, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(an, isFalse);
    });

    testWidgets('Auswahlzeile meldet die Wahl und zeigt sie an', (
      WidgetTester tester,
    ) async {
      String gewaehlt = 'lokal';
      await tester.pumpWidget(
        mhSeite(<Widget>[
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) => Column(
              children: <Widget>[
                for (final String wert in <String>['lokal', 'server'])
                  MhAuswahlZeile(
                    titel: wert,
                    untertitel: 'Nebentext $wert',
                    gewaehlt: gewaehlt == wert,
                    onWahl: () => setState(() => gewaehlt = wert),
                  ),
              ],
            ),
          ),
        ]),
      );

      bool markiert(String text) =>
          tester.getSemantics(find.text(text)).flagsCollection.isChecked ==
          CheckedState.isTrue;

      expect(markiert('lokal'), isTrue);
      expect(markiert('server'), isFalse);

      await tester.tap(find.text('Nebentext server'));
      await tester.pump();

      expect(gewaehlt, 'server');
      expect(markiert('server'), isTrue);
      expect(
        tester.getSize(find.byType(MhAuswahlZeile).first).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('Listenzeile mit Wert, Pfeil und Tipp', (
      WidgetTester tester,
    ) async {
      int tipps = 0;
      await tester.pumpWidget(
        mhSeite(<Widget>[
          const MhGruppenLabel('Info'),
          const MhListenZeile(titel: 'Version', wert: '1.0.0'),
          const MhTrennlinie(),
          MhListenZeile(
            titel: 'Aufbau API',
            symbol: MhSymbole.cloud,
            pfeil: true,
            onTap: () => tipps++,
          ),
          const MhKarte(child: Text('Karte')),
          const MhMarke('2× Stillen'),
          const MhLeer('Noch kein Schlaf eingetragen.'),
          const MhLaden(),
        ]),
      );

      expect(find.text('INFO'), findsOneWidget, reason: 'Versalien');
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('2× Stillen'), findsOneWidget);
      expect(find.bySemanticsLabel('Wird geladen'), findsOneWidget);
      await tester.tap(find.text('Aufbau API'));
      expect(tipps, 1);
      expect(
        tester.getSize(find.byType(MhListenZeile).last).height,
        greaterThanOrEqualTo(52),
      );
    });
  });

  group('Eingabefelder', () {
    testWidgets('Geheimnis ist verdeckt; das Auge deckt es auf', (
      WidgetTester tester,
    ) async {
      final TextEditingController text = TextEditingController(text: 'abc');
      addTearDown(text.dispose);
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhGeheimFeld(
            label: 'API-Key',
            hinweis: 'Wird als X-API-Key gesendet.',
            controller: text,
          ),
        ]),
      );

      TextField feld() => tester.widget<TextField>(find.byType(TextField));
      expect(feld().obscureText, isTrue);
      expect(feld().enableSuggestions, isFalse);
      expect(feld().autocorrect, isFalse);
      expect(find.text('Wird als X-API-Key gesendet.'), findsOneWidget);

      await tester.tap(find.byTooltip('API-Key anzeigen'));
      await tester.pump();
      expect(feld().obscureText, isFalse);

      await tester.tap(find.byTooltip('API-Key verbergen'));
      await tester.pump();
      expect(feld().obscureText, isTrue);
    });

    testWidgets('Textfeld: Label, Platzhalter, Fehler, Abschluss', (
      WidgetTester tester,
    ) async {
      final TextEditingController text = TextEditingController();
      addTearDown(text.dispose);
      final List<String> fertig = <String>[];
      await tester.pumpWidget(
        mhSeite(<Widget>[
          MhTextFeld(
            label: 'Basis-URL',
            zusatz: 'nur https',
            platzhalter: 'https://…/api.php',
            fehler: 'Die Adresse fehlt.',
            controller: text,
            onAbschluss: fertig.add,
          ),
        ]),
      );

      expect(find.textContaining('Basis-URL', findRichText: true), findsOne);
      expect(find.text('https://…/api.php'), findsOneWidget);
      expect(find.text('Die Adresse fehlt.'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Basis-URL')), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'https://example.org');
      await tester.testTextInput.receiveAction(TextInputAction.done);

      expect(fertig, <String>['https://example.org']);
    });
  });

  group('Rückfrage', () {
    Future<bool?> fragen(WidgetTester tester, String antwort) async {
      bool? ergebnis;
      await tester.pumpWidget(
        mhRahmen(
          Scaffold(
            body: Builder(
              builder: (BuildContext context) => MhNebenKnopf(
                'Fragen',
                onPressed: () async {
                  ergebnis = await mhRueckfrage(
                    context,
                    titel: 'Eintrag löschen',
                    text: 'Diesen Eintrag wirklich löschen?',
                    bestaetigen: 'Löschen',
                    loeschen: true,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Fragen'));
      await tester.pumpAndSettle();
      expect(find.text('Diesen Eintrag wirklich löschen?'), findsOneWidget);

      await tester.tap(find.text(antwort));
      await tester.pumpAndSettle();
      expect(find.text('Diesen Eintrag wirklich löschen?'), findsNothing);
      return ergebnis;
    }

    testWidgets('„Löschen“ bestätigt', (WidgetTester tester) async {
      expect(await fragen(tester, 'Löschen'), isTrue);
    });

    testWidgets('„Abbrechen“ lehnt ab', (WidgetTester tester) async {
      expect(await fragen(tester, 'Abbrechen'), isFalse);
    });
  });

  group('alle Bausteine', () {
    List<Widget> alle() => <Widget>[
      MhKopf(
        titel: 'Schläfchen-Tracker',
        symbole: <Widget>[
          MhSymbolKnopf(
            MhSymbole.sliders,
            beschreibung: 'Einstellungen',
            onPressed: () {},
          ),
        ],
      ),
      MhSegmente(
        optionen: const <String>['Eintragen', 'Verlauf'],
        gewaehlt: 0,
        onWahl: (_) {},
      ),
      MhHauptKnopf(
        'Schläft jetzt',
        groesse: MhKnopfGroesse.gross,
        voll: true,
        onPressed: () {},
      ),
      MhGruppenLabel(
        'Letzte Einträge',
        rechts: MhNebenKnopf(
          'Nachtragen',
          symbol: MhSymbole.plus,
          groesse: MhKnopfGroesse.klein,
          onPressed: () {},
        ),
      ),
      MhZaehler(name: 'Sonstiges', wert: 20, onAenderung: (_) {}),
      MhHinweis(
        'Der Schlaf läuft seit über 24 Stunden. Vermutlich fehlt das Ende.',
        art: MhHinweisArt.warnung,
        aktionen: <Widget>[
          MhNebenKnopf(
            'Ende eintragen',
            groesse: MhKnopfGroesse.klein,
            onPressed: () {},
          ),
          MhLoeschenKnopf(
            'Eintrag löschen',
            groesse: MhKnopfGroesse.klein,
            onPressed: () {},
          ),
        ],
        onSchliessen: () {},
      ),
      MhAuswahlZeile(
        titel: 'API - mTLS (optional +API-Key)',
        untertitel: 'Client-Zertifikat, der API-Key ist freiwillig',
        gewaehlt: true,
        onWahl: () {},
      ),
      MhSchalterZeile(
        titel: 'Ein langer Titel für eine Schalterzeile',
        untertitel: 'Mit einem Nebentext, der umbrechen muss',
        an: true,
        symbol: MhSymbole.sleep,
        onWechsel: (_) {},
      ),
      const MhListenZeile(
        titel: 'Betriebsart',
        wert: 'Lokal (auf diesem Gerät)',
        symbol: MhSymbole.info,
        pfeil: true,
      ),
      const MhTrennlinie(),
      const MhKarte(child: MhMarke('20× Sonstiges')),
      const MhLeer('Noch kein Schlaf eingetragen.'),
    ];

    for (final Brightness modus in Brightness.values) {
      for (final double schrift in <double>[1, 2]) {
        testWidgets('${modus.name}, Schrift $schrift: bauen ohne Überlauf', (
          WidgetTester tester,
        ) async {
          handy(tester);
          await tester.pumpWidget(
            mhSeite(alle(), modus: modus, schrift: schrift),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Auch der untere Teil der Liste wird gebaut und geprüft.
          await tester.drag(find.byType(ListView), const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Noch kein Schlaf eingetragen.'), findsOneWidget);
          expect(
            Theme.of(tester.element(find.byType(ListView))).brightness,
            modus,
          );
        });
      }
    }
  });
}

/// Breite des Inhalts auf dem Standardfenster des Tests, ohne Seitenränder.
double handyKleinBreite(WidgetTester tester) =>
    tester.view.physicalSize.width / tester.view.devicePixelRatio - 2 * Mh.rand;
