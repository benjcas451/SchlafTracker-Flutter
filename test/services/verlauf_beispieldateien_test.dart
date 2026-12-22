import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/verlauf.dart';
import 'package:schlaf/services/verlauf_beispiel.dart';

import '../../tool/verlauf_beispiele.dart' as werkzeug;

/// Prüft die mitgelieferten Beispielantworten unter `assets/verlauf/`: Sie
/// stehen in `pubspec.yaml`, halten den Verlauf-Vertrag Version 1 ein und
/// zeigen genau das, was der Server für den Schlaf liefert.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Map<String, (String, int)> erwartet = <String, (String, int)>{
    '7t': ('tag', 7),
    '30t': ('tag', 30),
    '6m': ('woche', 26),
    '1j': ('monat', 12),
  };

  test('es gibt eine Datei je Zeitraum der App', () {
    expect(erwartet.keys, verlaufZeitraeume);
    expect(werkzeug.zeitraeume, verlaufZeitraeume);
  });

  for (final MapEntry<String, (String, int)> fall in erwartet.entries) {
    final String zeitraum = fall.key;
    final (String buendel, int laenge) = fall.value;

    group('Beispiel $zeitraum', () {
      late String text;
      late Verlauf verlauf;

      setUp(() async {
        // Über die Assets der App, also so, wie der lokale Modus sie lädt.
        text = await verlaufAusAssets()(zeitraum);
        verlauf = Verlauf.ausText(text);
      });

      test('Kopf nach Vertrag Version 1', () {
        expect(verlauf.version, 1);
        expect((jsonDecode(text) as Map<String, dynamic>)['version'], 1);
        expect(verlauf.app, 'schlaf');
        expect(verlauf.zeitraum, zeitraum);
        expect(verlauf.zeitzone, 'Europe/Berlin');
        expect(verlauf.buendel, buendel);
        expect(verlauf.von, verlauf.achse.first.von);
        // Fester Stichtag in der Vergangenheit, kein „heute“.
        expect(verlauf.bis, '2026-12-06');
      });

      test('Achse von alt nach neu, nur das letzte Bündel läuft noch', () {
        expect(verlauf.achse, hasLength(laenge));
        for (int i = 0; i < laenge; i++) {
          final VerlaufAchse b = verlauf.achse[i];
          expect(b.label, isNotEmpty);
          expect(b.lang, isNotEmpty);
          expect(b.von.compareTo(b.bis), lessThanOrEqualTo(0));
          expect(b.teilweise, i == laenge - 1, reason: b.lang);
          if (i > 0) {
            expect(b.von.compareTo(verlauf.achse[i - 1].bis), greaterThan(0));
          }
        }
        final VerlaufAchse letztes = verlauf.achse.last;
        expect(letztes.von.compareTo(verlauf.bis), lessThanOrEqualTo(0));
        expect(letztes.bis.compareTo(verlauf.bis), greaterThanOrEqualTo(0));
      });

      test('Beschriftung wie beim Server', () {
        final VerlaufAchse letztes = verlauf.achse.last;
        switch (zeitraum) {
          case '7t':
            expect(letztes.label, 'So');
            expect(letztes.lang, 'Sonntag, 06.12.2026');
          case '30t':
            expect(letztes.label, '6.12.');
            expect(letztes.lang, 'Sonntag, 06.12.2026');
          case '6m':
            expect(letztes.label, 'KW 49');
            expect(letztes.lang, 'KW 49 · 30.11.–06.12.2026');
          case '1j':
            expect(letztes.label, 'Dez');
            expect(letztes.lang, 'Dezember 2026');
            expect(verlauf.achse[2].label, 'Mär');
        }
      });

      test('Kennzahlen des Servers', () {
        expect(
          verlauf.zusammenfassung.map(
            (VerlaufKennzahl k) => (k.name, k.einheit),
          ),
          <(String, String)>[
            ('Ø Schlaf pro Tag', 'Std.'),
            ('Längster Schlaf', 'Std.'),
            ('Ø Unterbrechungen pro Nacht', ''),
          ],
        );
        for (final VerlaufKennzahl k in verlauf.zusammenfassung) {
          expect(k.wert, isA<num>(), reason: k.name);
        }
      });

      test('Diagramme, Reihen und Farben des Servers', () {
        expect(
          verlauf.diagramme.map(
            (VerlaufDiagramm d) =>
                (d.id, d.art, d.titel, d.einheit, d.gestapelt),
          ),
          <(String, VerlaufArt, String, String, bool)>[
            ('schlaf', VerlaufArt.balken, 'Schlaf pro Tag', 'Std.', true),
            (
              'unterbrechungen',
              VerlaufArt.balken,
              'Unterbrechungen pro Nacht',
              '',
              true,
            ),
            (
              'laengster',
              VerlaufArt.kurve,
              'Längster Schlaf am Stück',
              'Std.',
              false,
            ),
            (
              'gruende',
              VerlaufArt.kreis,
              'Gründe der Unterbrechungen',
              '',
              false,
            ),
          ],
        );

        List<(String, String, String)> reihen(String id) =>
            <(String, String, String)>[
              for (final VerlaufReihe r in verlauf.diagramm(id)!.reihen)
                (r.id, r.name, r.farbe),
            ];
        const List<(String, String, String)> gruende =
            <(String, String, String)>[
              ('stillen', 'Stillen', 'data-1'),
              ('windel', 'Windel', 'data-2'),
              ('sonstiges', 'Sonstiges', 'data-5'),
            ];
        expect(reihen('schlaf'), <(String, String, String)>[
          ('nacht', 'Nacht', 'data-3'),
          ('tag', 'Tag', 'data-2'),
        ]);
        expect(reihen('unterbrechungen'), gruende);
        expect(reihen('laengster'), <(String, String, String)>[
          ('laengster', 'Längster Schlaf', 'data-3'),
        ]);
        expect(
          verlauf
              .diagramm('gruende')!
              .segmente
              .map((VerlaufSegment s) => (s.id, s.name, s.farbe)),
          gruende,
        );
        for (final VerlaufSegment s in verlauf.diagramm('gruende')!.segmente) {
          expect(s.wert, greaterThan(0), reason: s.id);
        }
      });

      test('jede Reihe hat so viele Werte wie die Achse', () {
        // Am rohen JSON, damit auch ein falscher Typ auffällt.
        final Map<String, dynamic> roh =
            jsonDecode(text) as Map<String, dynamic>;
        int reihen = 0;
        for (final Object? d in roh['diagramme'] as List<dynamic>) {
          final Map<String, dynamic> diagramm = d! as Map<String, dynamic>;
          for (final Object? r
              in (diagramm['reihen'] as List<dynamic>?) ?? <dynamic>[]) {
            final Map<String, dynamic> reihe = r! as Map<String, dynamic>;
            final List<dynamic> werte = reihe['werte'] as List<dynamic>;
            final String wo = '${diagramm['id']}/${reihe['id']}';
            expect(werte, hasLength(laenge), reason: wo);
            expect(werte, everyElement(anyOf(isNull, isA<num>())), reason: wo);
            expect(werte.whereType<num>(), isNotEmpty, reason: wo);
            expect(
              werte.whereType<num>(),
              everyElement(inInclusiveRange(0, 24)),
              reason: wo,
            );
            reihen++;
          }
        }
        expect(reihen, 6);
        for (final VerlaufDiagramm d in verlauf.diagramme) {
          for (final VerlaufReihe r in d.reihen) {
            expect(r.werte, hasLength(verlauf.achse.length));
          }
        }
      });

      test('ein Kalendertag hat höchstens 24 Stunden Schlaf', () {
        final VerlaufDiagramm schlaf = verlauf.diagramm('schlaf')!;
        for (int i = 0; i < laenge; i++) {
          final double summe = schlaf.reihen.fold(
            0,
            (double bisher, VerlaufReihe r) => bisher + (r.werte[i] ?? 0),
          );
          expect(summe, lessThanOrEqualTo(24), reason: verlauf.achse[i].lang);
        }
      });

      test('die Datei im Repo stammt unverändert aus dem Werkzeug', () {
        final String datei = File(verlaufBeispielPfad(zeitraum))
            .readAsStringSync();
        expect(datei, text);
        expect(
          datei,
          werkzeug.verlaufBeispielText(zeitraum),
          reason: 'neu erzeugen mit: dart run tool/verlauf_beispiele.dart',
        );
      });
    });
  }

  test('vor dem ersten Eintrag stehen Lücken, danach Werte', () async {
    final Verlauf jahr = Verlauf.ausText(await verlaufAusAssets()('1j'));
    final List<double?> nacht = jahr.diagramm('schlaf')!.reihen.first.werte;
    // Erster Eintrag am 24.06.2026: Januar bis Mai sind leer.
    expect(nacht.take(5), everyElement(isNull));
    expect(nacht.skip(5), everyElement(isNotNull));
  });
}
