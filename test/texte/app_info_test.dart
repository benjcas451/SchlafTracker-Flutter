import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/texte/app_info.dart';
import 'package:schlaf/texte/lizenzen.dart';

void main() {
  test('die angezeigte Version ist die aus pubspec.yaml', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final String version = RegExp(
      r'^version:\s*([0-9.]+)',
      multiLine: true,
    ).firstMatch(pubspec)![1]!;

    expect(appVersion, version);
  });

  test('der Anzeigename steht in beiden Plattformdateien', () {
    final String android = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final String ios = File('ios/Runner/Info.plist').readAsStringSync();

    expect(android, contains('android:label="$appAnzeigename"'));
    expect(
      RegExp(
        '<key>CFBundleDisplayName</key>\\s*<string>$appAnzeigename</string>',
      ).hasMatch(ios),
      isTrue,
    );
  });

  test('Schrift und Assets aus pubspec.yaml liegen vor', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final List<String> schriften = <String>[
      for (final RegExpMatch m in RegExp(
        r'^\s+- asset:\s*(\S+)',
        multiLine: true,
      ).allMatches(pubspec))
        m[1]!,
    ];

    expect(schriften, hasLength(3), reason: 'Figtree 400, 500 und 600');
    for (final String pfad in schriften) {
      expect(File(pfad).existsSync(), isTrue, reason: pfad);
    }
    expect(pubspec, contains('- $schriftLizenzPfad'));
    expect(pubspec, contains('- assets/icons/'));
    expect(Directory('assets/icons').existsSync(), isTrue);
  });

  test('die Lizenz der Schrift erscheint unter „Lizenzen“', () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    final LicenseEntry lizenz = await schriftLizenz().single;

    expect(lizenz.packages, <String>['Figtree']);
    expect(
      lizenz.paragraphs.map((LicenseParagraph p) => p.text).join('\n'),
      allOf(contains('Figtree'), contains('SIL Open Font License')),
    );
  });

  test('Android darf ins Netz (Betriebsart „Server“)', () {
    final String android = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(
      android,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });
}
