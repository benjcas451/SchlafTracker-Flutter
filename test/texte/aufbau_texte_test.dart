import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';
import 'package:schlaf/services/lokal_service.dart';
import 'package:schlaf/settings/verbindung.dart';
import 'package:schlaf/texte/aufbau_api.dart';
import 'package:schlaf/texte/aufbau_datenbank.dart';
import 'package:schlaf/texte/erklaerung.dart';

import '../hilfen/fake_dienst.dart';

/// Alle Aufrufe, die `ApiService` sendet, als `GET status`, `POST start` …
/// Gelesen aus dem Quelltext, damit ein neuer Aufruf ohne Beschreibung
/// auffällt.
Set<String> gesendeteAufrufe() {
  final String quelle = File('lib/services/api_service.dart')
      .readAsStringSync();
  return <String>{
    for (final RegExpMatch m in RegExp(
      r"_senden\(\s*'(GET|POST)',\s*'(\w+)'",
    ).allMatches(quelle))
      '${m[1]} ${m[2]}',
    for (final RegExpMatch m in RegExp(
      r"_schreiben\(\s*'(\w+)'",
    ).allMatches(quelle))
      'POST ${m[1]}',
  };
}

/// Spalten der lokalen Tabelle, gelesen aus dem `CREATE TABLE` in
/// `LokalService`.
List<String> lokaleSpalten() {
  final String quelle = File('lib/services/lokal_service.dart')
      .readAsStringSync();
  final String tabelle = RegExp(
    r'CREATE TABLE \$_tabelle \((.*?)\n\s*\)\n',
    dotAll: true,
  ).firstMatch(quelle)![1]!;
  return <String>[
    for (final String zeile in tabelle.split('\n'))
      if (RegExp(r'^\s*([a-z_]+)\s+(INTEGER|TEXT)').firstMatch(zeile)
          case final RegExpMatch m)
        m[1]!,
  ];
}

void main() {
  final String api = erklaerText(aufbauApi);
  final String datenbank = erklaerText(aufbauDatenbank);

  group('Aufbau API', () {
    test('nennt jeden Aufruf, den die App sendet', () {
      final Set<String> aufrufe = gesendeteAufrufe();
      expect(aufrufe, <String>{
        'GET status',
        'GET last',
        'GET list',
        'GET verlauf',
        'POST start',
        'POST stop',
        'POST unterbrechung',
        'POST add',
        'POST update',
        'POST delete',
      }, reason: 'der Test liest die Aufrufe aus ApiService');

      for (final String aufruf in aufrufe) {
        final List<String> teile = aufruf.split(' ');
        expect(
          api,
          contains('• ${teile[0]} <Basis-URL>?action=${teile[1]}'),
          reason: aufruf,
        );
      }
    });

    test('hat die Abschnitte der Vorlage, in dieser Reihenfolge', () {
      final List<String?> titel = <String?>[
        for (final ErklaerAbschnitt a in aufbauApi) a.titel,
      ];
      expect(titel, <String>[
        'Kurz gesagt',
        'Eigenen Server einrichten',
        'Grundregeln',
        'So sieht ein Eintrag aus',
        'Diese Aufrufe braucht die App',
        'Weitere Aufrufe des Servers',
        'Ohne Verbindung',
        'Antwort von action=verlauf',
        'Anmeldung',
      ]);
    });

    test('beschreibt jedes Feld eines Eintrags und des Status', () {
      final Eintrag eintrag = Eintrag(
        id: 12,
        beginn: dez(1, 20, 5),
        ende: dez(2, 6, 40),
        laeuft: false,
        ueberfaellig: false,
        dauerMinuten: 635,
        art: Art.nacht,
      );
      for (final String feld in eintrag.toJson().keys) {
        expect(api, contains('"$feld"'), reason: feld);
      }
      final Status status = Status(
        laeuft: false,
        eintrag: null,
        wachSeit: null,
        heute: Heute.leer,
      );
      for (final String feld in <String>[
        ...status.toJson().keys,
        ...Heute.leer.toJson().keys,
        ...Liste.leer.toJson().keys,
      ]) {
        expect(api, contains('"$feld"'), reason: feld);
      }
    });

    test('nennt die Eingaben der schreibenden Aufrufe', () {
      for (final Grund grund in Grund.values) {
        expect(api, contains(grund.schluessel));
      }
      for (final String feld in <String>[
        '"grund"',
        '"schritt"',
        '"beginn"',
        '"ende"',
        '"notiz"',
        '"id"',
        '"ok"',
        '"removed"',
        '"ende": null',
        'limit',
        'vor=',
        'zeitraum=7t',
      ]) {
        expect(api, contains(feld), reason: feld);
      }
      for (final String zeitraum in <String>['7t', '30t', '6m', '1j']) {
        expect(api, contains(zeitraum));
      }
    });

    test('nennt die Fehlercodes und die Kopfzeilen der Anmeldung', () {
      for (final String code in <String>['400', '401', '404', '409']) {
        expect(api, contains(code));
      }
      expect(api, contains('{"error": "Text"}'));
      for (final String kopf in <String>[
        'X-API-Key',
        'CF-Access-Client-Id',
        'CF-Access-Client-Secret',
        'client.crt',
        'client.key',
      ]) {
        expect(api, contains(kopf), reason: kopf);
      }
    });

    test('unbekannter Zeitraum: Code und Text wie der Server', () {
      expect(api, contains('400 mit {"error": "Unbekannter Zeitraum"'));
      expect(api, contains('Ohne "zeitraum" gilt 30t'));
    });

    test('Anmeldung: so prüft der Server der Entwickler', () {
      final String anmeldung = aufbauApi
          .firstWhere((ErklaerAbschnitt a) => a.titel == 'Anmeldung')
          .text;
      // Gültiges Client-Zertifikat: kein Key nötig. Sonst immer der Key.
      expect(anmeldung, contains('gültiges Client-Zertifikat'));
      expect(anmeldung, contains('In jedem anderen Fall muss der Key stimmen'));
      expect(anmeldung, contains('401 mit {"error": "Unauthorized"}'));
      // Die Kopfzeilen von Cloudflare prüft der Server nicht selbst.
      expect(anmeldung, contains('Die api.php prüft sie nicht'));
    });

    test('sagt, was der Verlauf ohne Verbindung und bei Fehlern zeigt', () {
      final String ohne = aufbauApi
          .firstWhere((ErklaerAbschnitt a) => a.titel == 'Ohne Verbindung')
          .text;
      expect(ohne, contains('zuletzt geladene Antwort von action=verlauf'));
      expect(
        api,
        contains('die Fehlermeldung des Servers und "Erneut versuchen"'),
      );
      expect(api, contains('Steht in "version" etwas anderes als 1'));
    });

    test('nennt Betriebsarten und Anmeldungen wie die Einstellungen', () {
      for (final Betriebsart art in Betriebsart.values) {
        expect(api, contains('"${art.anzeige}"'), reason: art.anzeige);
      }
      for (final Anmeldeart art in Anmeldeart.values) {
        expect(api, contains('"${art.anzeige}"'), reason: art.anzeige);
      }
    });

    test('beschreibt die Diagramme des Verlaufs', () {
      for (final String wort in <String>[
        '"version": 1',
        '"app": "schlaf"',
        '"achse"',
        '"zusammenfassung"',
        '"diagramme"',
        '"teilweise"',
        'balken',
        'kurve',
        'kreis',
        'data-1',
        'data-6',
        'Schlaf pro Tag',
        'Unterbrechungen pro Nacht',
        'Längster Schlaf am Stück',
        'Gründe der Unterbrechungen',
      ]) {
        expect(api, contains(wort), reason: wort);
      }
    });
  });

  group('Aufbau Datenbank', () {
    test('nennt jede Spalte der Tabelle auf dem Gerät', () {
      final List<String> spalten = lokaleSpalten();
      expect(spalten, <String>[
        'id',
        'beginn',
        'ende',
        'unterbr_stillen',
        'unterbr_windel',
        'unterbr_sonstiges',
        'notiz',
        'created_at',
        'updated_at',
      ], reason: 'der Test liest die Spalten aus LokalService');

      final String geraet = aufbauDatenbank
          .firstWhere(
            (ErklaerAbschnitt a) => (a.titel ?? '').startsWith('Auf diesem'),
          )
          .text;
      for (final String spalte in spalten) {
        expect(geraet, contains('• $spalte\n'), reason: spalte);
      }
      expect(geraet, contains(LokalService.dateiname));
      expect(geraet, contains('Tabelle "schlaf_entries"'));
    });

    test('enthält den Befehl für die Tabelle auf dem Server', () {
      final String server = aufbauDatenbank
          .firstWhere(
            (ErklaerAbschnitt a) => (a.titel ?? '').startsWith('Auf dem'),
          )
          .text;
      expect(server, contains('CREATE TABLE schlaf_entries ('));
      // Spalten aus migrations/009_schlaf_tracker.sql.
      for (final String spalte in <String>[
        'id',
        'beginn',
        'ende',
        'unterbr_stillen',
        'unterbr_windel',
        'unterbr_sonstiges',
        'notiz',
        'laeuft',
        'created_at',
        'updated_at',
      ]) {
        expect(
          RegExp('^  $spalte +[A-Z]', multiLine: true).hasMatch(server),
          isTrue,
          reason: spalte,
        );
      }
      expect(server, contains('UNIQUE KEY'));
      expect(server, contains('utf8mb4'));
      expect(server, contains('"Aufbau API"'));
    });

    test('beschreibt beide Orte und die Sicherung', () {
      final List<String?> titel = <String?>[
        for (final ErklaerAbschnitt a in aufbauDatenbank) a.titel,
      ];
      expect(titel, <String?>[
        null,
        'Auf diesem Gerät (Betriebsart "${Betriebsart.lokal.anzeige}")',
        'Sicherung',
        'Auf dem eigenen Server (Betriebsart "${Betriebsart.server.anzeige}")',
      ]);
      expect(datenbank, contains('Sicherung speichern'));
      expect(datenbank, contains('Sicherung einlesen'));
    });
  });

  group('beide Texte', () {
    test('Beispiele nur mit example.org', () {
      for (final String text in <String>[api, datenbank]) {
        for (final RegExpMatch m in RegExp(
          r'https?://[^\s"),]+',
        ).allMatches(text)) {
          expect(
            m[0],
            anyOf(startsWith('https://example.org/'), 'https://'),
            reason: 'Adresse im Erklärtext',
          );
        }
      }
      expect(api, contains('https://example.org/schlaf-tracker/api.php'));
    });

    test('schlichte Sprache: keine Ausrufe, keine Emojis, keine Tabs', () {
      for (final String text in <String>[api, datenbank]) {
        expect(text, isNot(contains('!')));
        expect(text, isNot(contains('\t')));
        expect(
          text.runes.where((int r) => r > 0x2FFF),
          isEmpty,
          reason: 'Emojis und andere Sonderzeichen',
        );
        expect(
          text.split('\n').where((String z) => z != z.trimRight()),
          isEmpty,
          reason: 'Leerzeichen am Zeilenende',
        );
      }
    });

    test('erklaerText setzt Titel und Text mit Leerzeilen zusammen', () {
      expect(
        erklaerText(const <ErklaerAbschnitt>[
          ErklaerAbschnitt(null, 'Vorweg.'),
          ErklaerAbschnitt('Titel', 'Erster Absatz.\n\nZweiter Absatz.'),
        ]),
        'Vorweg.\n\nTitel\n\nErster Absatz.\n\nZweiter Absatz.',
      );
    });

    test('Absätze: Beispiele und Befehle gelten als Code', () {
      const ErklaerAbschnitt a = ErklaerAbschnitt(
        'Titel',
        'Text.\n\n{"id": 12}\n\nCREATE TABLE x (\n  id INT\n);\n\n• Punkt',
      );
      expect(a.absaetze.map((ErklaerAbsatz p) => p.istCode), <bool>[
        false,
        true,
        true,
        false,
      ]);
      expect(a.absaetze[2].text, 'CREATE TABLE x (\n  id INT\n);');
    });
  });
}
