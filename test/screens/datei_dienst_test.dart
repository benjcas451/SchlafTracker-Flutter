import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/screens/datei_dienst.dart';
import 'package:schlaf/services/fehler.dart';

void main() {
  Matcher hinweis(String text) => throwsA(
    isA<SchlafFehler>().having((SchlafFehler f) => f.text, 'text', text),
  );

  group('GeraeteDateien.lesen', () {
    test('liefert Name und Inhalt', () async {
      final GewaehlteDatei datei = await GeraeteDateien.lesen(
        name: 'sicherung.json',
        laenge: () async => 3,
        bytes: () async => Uint8List.fromList(<int>[1, 2, 3]),
        maxBytes: 10,
      );

      expect(datei.name, 'sicherung.json');
      expect(datei.bytes, <int>[1, 2, 3]);
    });

    test('eine zu große Datei wird gar nicht erst gelesen', () async {
      bool gelesen = false;

      await expectLater(
        GeraeteDateien.lesen(
          name: 'riesig.bin',
          laenge: () async => 11,
          bytes: () async {
            gelesen = true;
            return Uint8List(11);
          },
          maxBytes: 10,
        ),
        hinweis('Die Datei ist zu groß.'),
      );
      expect(gelesen, isFalse);
    });

    test('ohne bekannte Länge zählt der gelesene Inhalt', () async {
      await expectLater(
        GeraeteDateien.lesen(
          name: 'riesig.bin',
          laenge: () async => null,
          bytes: () async => Uint8List(11),
          maxBytes: 10,
        ),
        hinweis('Die Datei ist zu groß.'),
      );

      final GewaehlteDatei genau = await GeraeteDateien.lesen(
        name: 'passt.bin',
        laenge: () async => null,
        bytes: () async => Uint8List(10),
        maxBytes: 10,
      );
      expect(genau.bytes, hasLength(10));
    });

    test('lässt sie sich nicht lesen, sagt die Meldung genau das', () async {
      await expectLater(
        GeraeteDateien.lesen(
          name: 'weg.pem',
          laenge: () async => 5,
          bytes: () async => throw const FormatException('kaputt'),
          maxBytes: 10,
        ),
        hinweis('Die Datei lässt sich nicht lesen.'),
      );
    });

    test('Grenze für Zertifikate und Sicherungen: 16 MB', () {
      expect(GeraeteDateien.standardMax, 16 * 1024 * 1024);
    });
  });
}
