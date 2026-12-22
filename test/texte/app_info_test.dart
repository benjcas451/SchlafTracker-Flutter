import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/texte/app_info.dart';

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

  test('Android darf ins Netz (Betriebsart „Server“)', () {
    final String android = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(
      android,
      contains('<uses-permission android:name="android.permission.INTERNET"/>'),
    );
  });
}
