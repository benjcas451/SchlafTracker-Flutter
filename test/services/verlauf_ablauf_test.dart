import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/services/fehler.dart';
import 'package:schlaf/services/verlauf_ablauf.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ablage im Arbeitsspeicher.
class Merker implements VerlaufAblage {
  final Map<String, VerlaufStand> daten = <String, VerlaufStand>{};

  @override
  Future<void> speichern(String schluessel, String json, DateTime zeit) async {
    daten[schluessel] = VerlaufStand(json, zeit);
  }

  @override
  VerlaufStand? laden(String schluessel) => daten[schluessel];
}

void main() {
  final String beispiel = File('test/daten/verlauf_beispiel.json')
      .readAsStringSync();
  final DateTime jetzt = DateTime.utc(2026, 12, 2, 14);
  const SchlafFehler keinNetz = SchlafFehler.netz(
    'Keine Verbindung zu test.invalid.',
    nieGesendet: true,
  );

  late Merker ablage;

  setUp(() => ablage = Merker());

  Future<VerlaufZustand> lade(
    Future<String> Function() abruf, {
    String schluessel = '30t',
  }) => ladeVerlaufVomServer(
    schluessel: schluessel,
    ablage: ablage,
    abruf: abruf,
    jetzt: () => jetzt,
  );

  group('Antwort vom Server', () {
    test('wird gezeigt und mit Zeitpunkt gespeichert', () async {
      final VerlaufZustand z = await lade(() async => beispiel);

      expect(z, isA<VerlaufDaten>());
      z as VerlaufDaten;
      expect(z.stand, isNull);
      expect(z.beispiel, isFalse);
      expect(z.verlauf.achse, hasLength(7));
      expect(ablage.daten.keys, <String>['30t']);
      expect(ablage.daten['30t']!.json, beispiel);
      expect(ablage.daten['30t']!.zeit, jetzt);
    });

    test('unlesbar: Hinweis, nichts gespeichert', () async {
      final VerlaufZustand z = await lade(() async => '<html>Wartung</html>');

      expect(z, isA<VerlaufFehler>());
      expect(
        (z as VerlaufFehler).text,
        'Die Antwort des Servers ließ sich nicht lesen.',
      );
      expect(z.anmeldungNoetig, isFalse);
      expect(ablage.daten, isEmpty);
    });

    test('neuere Version: eigener Zustand, nichts gespeichert', () async {
      await ablage.speichern('30t', beispiel, DateTime.utc(2026, 12, 1));

      final VerlaufZustand z = await lade(
        () async => '{"version": 2, "diagramme": []}',
      );

      expect(z, isA<VerlaufNeueresFormat>());
      // Der brauchbare ältere Stand bleibt für später liegen.
      expect(ablage.daten['30t']!.json, beispiel);
    });
  });

  group('ohne Verbindung', () {
    test('erscheint der letzte Stand dieses Zeitraums', () async {
      final DateTime gestern = DateTime.utc(2026, 12, 1, 20, 15);
      await ablage.speichern('30t', beispiel, gestern);

      final VerlaufZustand z = await lade(() async => throw keinNetz);

      expect(z, isA<VerlaufDaten>());
      z as VerlaufDaten;
      expect(z.stand, gestern);
      expect(z.beispiel, isFalse);
      expect(z.verlauf.app, 'schlaf');
    });

    test('ein anderer Zeitraum hat keinen Stand: ein Satz', () async {
      await ablage.speichern('30t', beispiel, jetzt);

      final VerlaufZustand z = await lade(
        () async => throw keinNetz,
        schluessel: '6m',
      );

      expect(z, isA<VerlaufFehler>());
      expect(
        (z as VerlaufFehler).text,
        'Keine Verbindung. Für diesen Zeitraum ist noch kein Stand '
        'gespeichert.',
      );
    });

    test('ein unlesbarer Stand zählt nicht', () async {
      await ablage.speichern('30t', '{"version": 1', jetzt);

      final VerlaufZustand z = await lade(() async => throw keinNetz);

      expect(z, isA<VerlaufFehler>());
      expect((z as VerlaufFehler).text, startsWith('Keine Verbindung.'));
    });
  });

  group('Fehler des Servers', () {
    test('wird gemeldet und nicht mit altem Stand überdeckt', () async {
      await ablage.speichern('30t', beispiel, jetzt);

      final VerlaufZustand z = await lade(
        () async => throw const SchlafFehler('Unauthorized', 401),
      );

      expect(z, isA<VerlaufFehler>());
      z as VerlaufFehler;
      expect(z.text, 'Der Verlauf konnte nicht geladen werden. Unauthorized');
      expect(z.anmeldungNoetig, isTrue);
    });

    test('404: Der Server kennt den Aufruf nicht', () async {
      final VerlaufZustand z = await lade(
        () async => throw const SchlafFehler('Unbekannte Aktion', 404),
      );

      z as VerlaufFehler;
      expect(z.text, contains('Unbekannte Aktion'));
      expect(z.anmeldungNoetig, isFalse);
    });

    test('ein unerwarteter Fehler wird gemeldet, nicht geworfen', () async {
      await ablage.speichern('30t', beispiel, jetzt);

      final VerlaufZustand z = await lade(
        () async => throw const FileSystemException('kaputt'),
      );

      expect(
        (z as VerlaufFehler).text,
        'Der Verlauf konnte nicht geladen werden.',
      );
    });

    test('fehlende Adresse führt in die Einstellungen', () async {
      final VerlaufZustand z = await lade(
        () async => throw const SchlafFehler.einstellung('Die Adresse fehlt.'),
      );

      expect((z as VerlaufFehler).anmeldungNoetig, isTrue);
    });
  });

  group('Beispiel', () {
    test('ist als Beispiel gekennzeichnet', () async {
      final VerlaufZustand z = await ladeVerlaufBeispiel(() async => beispiel);

      expect(z, isA<VerlaufDaten>());
      z as VerlaufDaten;
      expect(z.beispiel, isTrue);
      expect(z.stand, isNull);
    });

    test('fehlt es, kommt der Text des Dienstes', () async {
      final VerlaufZustand z = await ladeVerlaufBeispiel(
        () async => throw const SchlafFehler.hinweis(
          'Für diesen Zeitraum gibt es keine Beispieldaten.',
        ),
      );

      expect(
        (z as VerlaufFehler).text,
        'Für diesen Zeitraum gibt es keine Beispieldaten.',
      );
    });

    test('ist es unlesbar, kommt ein Satz', () async {
      final VerlaufZustand z = await ladeVerlaufBeispiel(() async => 'kaputt');

      expect(
        (z as VerlaufFehler).text,
        'Für diesen Zeitraum gibt es keine Beispieldaten.',
      );
    });
  });

  group('VerlaufSpeicher', () {
    late SharedPreferences prefs;
    late VerlaufSpeicher speicher;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'schlaf.einstellungen.betriebsart': 'server',
      });
      prefs = await SharedPreferences.getInstance();
      speicher = VerlaufSpeicher(prefs);
    });

    test('ohne Stand: null', () {
      expect(speicher.laden('30t'), isNull);
    });

    test('merkt sich Rohantwort und Zeitpunkt je Schlüssel', () async {
      await speicher.speichern('a|30t', '{"x": 1}', jetzt);
      await speicher.speichern(
        'a|6m',
        '{"x": 2}',
        jetzt.add(const Duration(minutes: 5)),
      );

      expect(speicher.laden('a|30t')!.json, '{"x": 1}');
      expect(speicher.laden('a|30t')!.zeit, jetzt);
      expect(speicher.laden('a|30t')!.zeit.isUtc, isTrue);
      expect(speicher.laden('a|6m')!.json, '{"x": 2}');
      expect(speicher.laden('b|30t'), isNull);

      // Ein zweiter Speicher über denselben Einstellungen sieht dasselbe.
      expect(VerlaufSpeicher(prefs).laden('a|6m')!.json, '{"x": 2}');
    });

    test('ein neuer Stand ersetzt den alten', () async {
      await speicher.speichern('30t', 'alt', jetzt);
      await speicher.speichern(
        '30t',
        'neu',
        jetzt.add(const Duration(hours: 1)),
      );

      expect(speicher.laden('30t')!.json, 'neu');
      expect(speicher.laden('30t')!.zeit, jetzt.add(const Duration(hours: 1)));
    });
  });
}
