import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schlaf/theme/mh_theme.dart';

/// Kopie von `DesignGuide/tokens/design-tokens.json`: Das Theme muss damit
/// übereinstimmen.
Map<String, dynamic> tokens() => (jsonDecode(
  File('test/daten/design-tokens.json').readAsStringSync(),
) as Map).cast<String, dynamic>();

Color farbe(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// Kontrast nach WCAG 2.
double kontrast(Color a, Color b) {
  double kanal(double wert) => wert <= 0.03928
      ? wert / 12.92
      : math.pow((wert + 0.055) / 1.055, 2.4).toDouble();
  double hell(Color c) =>
      0.2126 * kanal(c.r) + 0.7152 * kanal(c.g) + 0.0722 * kanal(c.b);
  final double l1 = math.max(hell(a), hell(b));
  final double l2 = math.min(hell(a), hell(b));
  return (l1 + 0.05) / (l2 + 0.05);
}

void main() {
  /// Rollen der Tokens, die es nur im Web gibt (Hover, Zweitaktion als Fläche,
  /// Akzent); die nativen Vorlagen lassen sie ebenfalls aus.
  const Set<String> nurWeb = <String>{
    'primaryHover',
    'secondary',
    'onSecondary',
    'secondaryBorder',
    'secondaryHover',
    'accent',
    'onAccent',
  };

  group('Farben', () {
    for (final (String modus, MhFarben farben) in <(String, MhFarben)>[
      ('light', MhFarben.hell),
      ('dark', MhFarben.dunkel),
    ]) {
      test('Rollen „$modus“ stimmen mit den Tokens überein', () {
        final Map<String, dynamic> soll =
            ((tokens()['semantic'] as Map)[modus] as Map)
                .cast<String, dynamic>();
        final Map<String, Color> ist = farben.rollen;

        expect(
          ist.keys.toSet(),
          soll.keys.toSet().difference(nurWeb),
          reason: 'jede Rolle der Tokens ist im Theme benannt',
        );
        for (final MapEntry<String, Color> rolle in ist.entries) {
          expect(
            rolle.value,
            farbe(soll[rolle.key] as String),
            reason: rolle.key,
          );
        }
      });
    }

    test('hell und dunkel sind als solche gekennzeichnet', () {
      expect(MhFarben.hell.istDunkel, isFalse);
      expect(MhFarben.dunkel.istDunkel, isTrue);
    });

    test('Datenfarben nach dem Namen aus dem Verlauf-Vertrag', () {
      const MhFarben f = MhFarben.hell;
      expect(f.daten('data-1'), f.data1);
      expect(f.daten('data-2'), f.data2);
      expect(f.daten('data-3'), f.data3);
      expect(f.daten('data-4'), f.data4);
      expect(f.daten('data-5'), f.data5);
      expect(f.daten('data-6'), f.data6);
      expect(f.daten('unbekannt'), f.data1);
      expect(f.datenfarben, <Color>[
        f.data1,
        f.data2,
        f.data3,
        f.data4,
        f.data5,
        f.data6,
      ]);
    });

    test('Text auf Grund erfüllt WCAG AA in beiden Modi', () {
      for (final MhFarben f in <MhFarben>[MhFarben.hell, MhFarben.dunkel]) {
        expect(kontrast(f.text, f.bg), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.textSecondary, f.surface), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.onPrimary, f.primary), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.onSelected, f.selectedBg), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.onTint, f.tint), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.danger, f.surface), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.link, f.bg), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.text, f.warningBg), greaterThanOrEqualTo(4.5));
        expect(kontrast(f.text, f.errorBg), greaterThanOrEqualTo(4.5));
      }
    });

    test('lerp bleibt an den Enden bei den Ausgangswerten', () {
      expect(
        MhFarben.hell.lerp(MhFarben.dunkel, 0).rollen,
        MhFarben.hell.rollen,
      );
      expect(
        MhFarben.hell.lerp(MhFarben.dunkel, 1).rollen,
        MhFarben.dunkel.rollen,
      );
      expect(MhFarben.hell.lerp(MhFarben.dunkel, 1).istDunkel, isTrue);
      expect(MhFarben.hell.lerp(null, 0.5), same(MhFarben.hell));
    });
  });

  group('Schrift', () {
    final Map<String, dynamic> typo = (tokens()['typography'] as Map)
        .cast<String, dynamic>();

    test('Figtree in den Größen und Gewichten der Tokens', () {
      final Map<String, TextStyle> stile = <String, TextStyle>{
        'display': MhTypo.display,
        'h1': MhTypo.h1,
        'h2': MhTypo.h2,
        'h3': MhTypo.h3,
        'body': MhTypo.body,
        'label': MhTypo.label,
        'small': MhTypo.small,
        'caption': MhTypo.caption,
        'number': MhTypo.number,
      };
      for (final MapEntry<String, TextStyle> stil in stile.entries) {
        final Map<String, dynamic> soll = (typo[stil.key] as Map)
            .cast<String, dynamic>();
        final TextStyle ist = stil.value;
        expect(ist.fontFamily, typo['fontFamily'], reason: stil.key);
        expect(ist.fontSize, soll['size'], reason: stil.key);
        expect(ist.fontWeight!.value, soll['weight'], reason: stil.key);
        expect(ist.height, soll['lineHeight'], reason: stil.key);
        final num laufweite = (soll['letterSpacingEm'] as num?) ?? 0;
        expect(
          ist.letterSpacing ?? 0,
          closeTo(laufweite * (soll['size'] as num), 1e-9),
          reason: stil.key,
        );
      }
    });

    test('Zahlen stehen in Tabellenziffern', () {
      expect(MhTypo.number.fontFeatures, contains(mhTabellenziffern.single));
    });
  });

  group('Maße', () {
    test('Radien und Abstände aus den Tokens', () {
      final Map<String, dynamic> radius = (tokens()['radius'] as Map)
          .cast<String, dynamic>();
      expect(Mh.radiusSm, radius['sm']);
      expect(Mh.radiusMd, radius['md']);
      expect(Mh.radiusLg, radius['lg']);
      expect(Mh.radiusXl, radius['xl']);

      final Map<String, dynamic> abstand = (tokens()['spacing'] as Map)
          .cast<String, dynamic>();
      expect(Mh.abstand1, abstand['1']);
      expect(Mh.abstand2, abstand['2']);
      expect(Mh.abstand3, abstand['3']);
      expect(Mh.abstand4, abstand['4']);
      expect(Mh.abstand5, abstand['5']);
      expect(Mh.abstand6, abstand['6']);
      expect(Mh.abstand8, abstand['8']);
      expect(Mh.abstand12, abstand['12']);
    });

    test('Tippflächen sind mindestens 48 hoch', () {
      expect(Mh.touch, greaterThanOrEqualTo(48));
    });
  });

  group('ThemeData', () {
    for (final Brightness modus in Brightness.values) {
      test('$modus: Rollen im Material-Farbschema', () {
        final ThemeData theme = mhTheme(modus);
        final MhFarben f = modus == Brightness.dark
            ? MhFarben.dunkel
            : MhFarben.hell;

        expect(theme.extension<MhFarben>(), same(f));
        expect(theme.brightness, modus);
        expect(theme.scaffoldBackgroundColor, f.bg);
        expect(theme.colorScheme.primary, f.primary);
        expect(theme.colorScheme.onPrimary, f.onPrimary);
        expect(theme.colorScheme.surface, f.surface);
        expect(theme.colorScheme.onSurface, f.text);
        expect(theme.colorScheme.error, f.danger);
        expect(theme.colorScheme.outline, f.borderStrong);
        expect(theme.colorScheme.outlineVariant, f.border);
        expect(
          theme.colorScheme.surfaceTint,
          const Color(0x00000000),
          reason: 'keine farbige Tönung erhöhter Flächen',
        );
        expect(theme.textTheme.bodyLarge!.fontFamily, 'Figtree');
        expect(theme.textTheme.bodyLarge!.fontSize, 16);
      });
    }
  });
}
