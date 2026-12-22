import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:schlaf/models/eintrag.dart';

/// Das Beispiel aus dem Auftrag (erfundene Werte).
const String beispielEintrag = '''
{"id": 12, "beginn": "2026-12-01T20:05:00+01:00", "ende": "2026-12-02T06:40:00+01:00",
 "laeuft": false, "ueberfaellig": false, "dauer_minuten": 635, "art": "nacht",
 "unterbr_stillen": 3, "unterbr_windel": 1, "unterbr_sonstiges": 0, "unterbrechungen": 4, "notiz": null}
''';

Map<String, dynamic> json(String text) =>
    jsonDecode(text) as Map<String, dynamic>;

void main() {
  group('Eintrag', () {
    test('liest das Beispiel aus dem Auftrag', () {
      final Eintrag e = Eintrag.fromJson(json(beispielEintrag));
      expect(e.id, 12);
      expect(e.beginn, DateTime.utc(2026, 12, 1, 19, 5));
      expect(e.beginn.isUtc, isTrue);
      expect(e.ende, DateTime.utc(2026, 12, 2, 5, 40));
      expect(e.laeuft, isFalse);
      expect(e.ueberfaellig, isFalse);
      expect(e.dauerMinuten, 635);
      expect(e.art, Art.nacht);
      expect(e.unterbrStillen, 3);
      expect(e.unterbrWindel, 1);
      expect(e.unterbrSonstiges, 0);
      expect(e.unterbrechungen, 4);
      expect(e.notiz, isNull);
      expect(e.zaehler(Grund.stillen), 3);
      expect(e.zaehler(Grund.windel), 1);
      expect(e.zaehler(Grund.sonstiges), 0);
    });

    test('liest einen laufenden Schlaf mit Notiz', () {
      final Eintrag e = Eintrag.fromJson(
        json('''
{"id": 13, "beginn": "2026-07-01T13:10:00+02:00", "ende": null, "laeuft": true,
 "ueberfaellig": true, "dauer_minuten": 1440, "art": "tag", "unterbr_stillen": 0,
 "unterbr_windel": 0, "unterbr_sonstiges": 2, "unterbrechungen": 2, "notiz": "im Kinderwagen"}
'''),
      );
      expect(e.beginn, DateTime.utc(2026, 7, 1, 11, 10));
      expect(e.ende, isNull);
      expect(e.laeuft, isTrue);
      expect(e.ueberfaellig, isTrue);
      expect(e.dauerMinuten, 1440);
      expect(e.art, Art.tag);
      expect(e.notiz, 'im Kinderwagen');
    });

    test('fehlende Felder werden aus Beginn und Ende abgeleitet', () {
      final Eintrag fertig = Eintrag.fromJson(
        json(
          '{"id": 1, "beginn": "2026-12-01T19:05:00Z", "ende": "2026-12-02T05:40:00Z"}',
        ),
      );
      expect(fertig.laeuft, isFalse);
      expect(fertig.ueberfaellig, isFalse);
      expect(fertig.dauerMinuten, 635);
      expect(fertig.art, Art.nacht);
      expect(fertig.unterbrechungen, 0);
      expect(fertig.notiz, isNull);

      final Eintrag offen = Eintrag.fromJson(
        json('{"id": 2, "beginn": "2026-12-01T12:00:00+01:00"}'),
      );
      expect(offen.laeuft, isTrue);
      expect(offen.ende, isNull);
      expect(offen.dauerMinuten, 0);
      expect(offen.art, Art.tag);
    });

    test('Zahlen als Text und leere Notiz werden vertragen', () {
      final Eintrag e = Eintrag.fromJson(
        json(
          '{"id": "7", "beginn": "2026-12-01T12:00:00+01:00", "ende": null, '
          '"unterbr_stillen": "2", "dauer_minuten": 30.0, "notiz": "  "}',
        ),
      );
      expect(e.id, 7);
      expect(e.unterbrStillen, 2);
      expect(e.dauerMinuten, 30);
      expect(e.notiz, isNull);
    });

    test('ohne id oder Beginn ist die Antwort unbrauchbar', () {
      expect(
        () => Eintrag.fromJson(json('{"beginn": "2026-12-01T12:00:00+01:00"}')),
        throwsFormatException,
      );
      expect(() => Eintrag.fromJson(json('{"id": 3}')), throwsFormatException);
      expect(
        () => Eintrag.fromJson(json('{"id": 3, "beginn": "gestern"}')),
        throwsFormatException,
      );
    });

    test('toJson ergibt wieder die Form des Servers', () {
      final Eintrag e = Eintrag.fromJson(json(beispielEintrag));
      expect(e.toJson(), json(beispielEintrag));
      expect(Eintrag.fromJson(e.toJson()), e);
    });

    test('copyWith kann das Ende entfernen', () {
      final Eintrag e = Eintrag.fromJson(json(beispielEintrag));
      final Eintrag offen = e.copyWith(ende: const Wert<DateTime?>(null));
      expect(offen.ende, isNull);
      expect(offen.id, 12);
      expect(e.copyWith(unterbrWindel: 2).unterbrechungen, 5);
    });
  });

  group('Status', () {
    test('wach, mit letztem Ende und Tagessumme', () {
      final Status s = Status.fromJson(
        json('''
{"laeuft": false, "eintrag": null, "wach_seit": "2026-12-02T06:40:00+01:00",
 "heute": {"minuten": 580, "tag_minuten": 125, "schlaefchen": 2}}
'''),
      );
      expect(s.laeuft, isFalse);
      expect(s.eintrag, isNull);
      expect(s.wachSeit, DateTime.utc(2026, 12, 2, 5, 40));
      expect(s.heute.minuten, 580);
      expect(s.heute.tagMinuten, 125);
      expect(s.heute.schlaefchen, 2);
    });

    test('schläft', () {
      final Status s = Status.fromJson(
        json('''
{"laeuft": true, "eintrag": {"id": 13, "beginn": "2026-12-02T12:10:00+01:00", "ende": null,
 "laeuft": true, "ueberfaellig": false, "dauer_minuten": 20, "art": "tag", "unterbr_stillen": 0,
 "unterbr_windel": 0, "unterbr_sonstiges": 0, "unterbrechungen": 0, "notiz": null},
 "wach_seit": null, "heute": {"minuten": 420, "tag_minuten": 20, "schlaefchen": 1}}
'''),
      );
      expect(s.laeuft, isTrue);
      expect(s.eintrag!.id, 13);
      expect(s.wachSeit, isNull);
    });

    test('leere Datenbank: alles null', () {
      final Status s = Status.fromJson(
        json(
          '{"laeuft": false, "eintrag": null, "wach_seit": null, '
          '"heute": {"minuten": 0, "tag_minuten": 0, "schlaefchen": 0}}',
        ),
      );
      expect(s.laeuft, isFalse);
      expect(s.eintrag, isNull);
      expect(s.wachSeit, isNull);
      expect(s.heute, Heute.leer);
    });

    test('fehlende Felder', () {
      final Status s = Status.fromJson(json('{}'));
      expect(s.laeuft, isFalse);
      expect(s.eintrag, isNull);
      expect(s.heute, Heute.leer);
    });
  });

  group('Liste', () {
    test('mit Einträgen', () {
      final Liste l = Liste.fromJson(
        json('{"eintraege": [$beispielEintrag], "weitere": true}'),
      );
      expect(l.eintraege, hasLength(1));
      expect(l.eintraege.single.id, 12);
      expect(l.weitere, isTrue);
    });

    test('leer', () {
      final Liste l = Liste.fromJson(
        json('{"eintraege": [], "weitere": false}'),
      );
      expect(l.eintraege, isEmpty);
      expect(l.weitere, isFalse);
    });

    test('fehlende Felder', () {
      final Liste l = Liste.fromJson(json('{}'));
      expect(l.eintraege, isEmpty);
      expect(l.weitere, isFalse);
    });
  });

  group('Antworten auf Schreiben und „last“', () {
    test('ok mit Eintrag', () {
      final Eintrag e = eintragAusAntwort(
        json('{"ok": true, "eintrag": $beispielEintrag}'),
      );
      expect(e.id, 12);
    });

    test('ok ohne Eintrag ist unbrauchbar', () {
      expect(
        () => eintragAusAntwort(json('{"ok": true}')),
        throwsFormatException,
      );
    });

    test('last mit und ohne Eintrag', () {
      expect(letzterAusAntwort(json('{"eintrag": null}')), isNull);
      expect(letzterAusAntwort(json('{"eintrag": $beispielEintrag}'))!.id, 12);
    });

    test('delete', () {
      expect(entfernteIdAusAntwort(json('{"ok": true, "removed": 12}')), 12);
    });
  });

  group('Eingaben', () {
    test('add: Zeiten in UTC, nur genannte Zusatzfelder', () {
      final EintragEingabe eingabe = EintragEingabe(
        beginn: DateTime.utc(2026, 12, 1, 19, 5, 30),
        ende: DateTime.utc(2026, 12, 2, 5, 40),
      );
      expect(eingabe.toJson(), <String, dynamic>{
        'beginn': '2026-12-01T19:05:00Z',
        'ende': '2026-12-02T05:40:00Z',
      });

      final EintragEingabe voll = EintragEingabe(
        beginn: DateTime.utc(2026, 12, 1, 19, 5),
        ende: DateTime.utc(2026, 12, 2, 5, 40),
        unterbrStillen: 3,
        unterbrWindel: 1,
        unterbrSonstiges: 0,
        notiz: 'unruhig',
      );
      expect(voll.toJson(), <String, dynamic>{
        'beginn': '2026-12-01T19:05:00Z',
        'ende': '2026-12-02T05:40:00Z',
        'unterbr_stillen': 3,
        'unterbr_windel': 1,
        'unterbr_sonstiges': 0,
        'notiz': 'unruhig',
      });
    });

    test('update: ein nicht genanntes Feld fehlt im Körper', () {
      const EintragAenderung nurZaehler = EintragAenderung(unterbrWindel: 2);
      expect(nurZaehler.toJson(12), <String, dynamic>{
        'id': 12,
        'unterbr_windel': 2,
      });
      expect(nurZaehler.toJson(12).containsKey('ende'), isFalse);
      expect(nurZaehler.istLeer, isFalse);
      expect(const EintragAenderung().istLeer, isTrue);
    });

    test('update: „ende: null“ steht ausdrücklich im Körper', () {
      const EintragAenderung oeffnen = EintragAenderung.wiederOeffnen();
      final Map<String, dynamic> koerper = oeffnen.toJson(12);
      expect(koerper, <String, dynamic>{'id': 12, 'ende': null});
      expect(koerper.containsKey('ende'), isTrue);
      expect(jsonEncode(koerper), '{"id":12,"ende":null}');
      expect(oeffnen.oeffnetWieder, isTrue);
      expect(const EintragAenderung(unterbrWindel: 2).oeffnetWieder, isFalse);
    });

    test('update: neues Ende, neue Notiz, Notiz leeren', () {
      final EintragAenderung a = EintragAenderung(
        beginn: DateTime.utc(2026, 12, 1, 19),
        ende: Wert<DateTime?>(DateTime.utc(2026, 12, 2, 5, 40)),
        notiz: const Wert<String?>(null),
      );
      expect(a.toJson(4), <String, dynamic>{
        'id': 4,
        'beginn': '2026-12-01T19:00:00Z',
        'ende': '2026-12-02T05:40:00Z',
        'notiz': null,
      });
      expect(a.oeffnetWieder, isFalse);
    });
  });

  group('Grund', () {
    test('Schlüssel, Spalte und Name wie auf dem Server', () {
      expect(Grund.stillen.schluessel, 'stillen');
      expect(Grund.windel.spalte, 'unterbr_windel');
      expect(Grund.sonstiges.anzeige, 'Sonstiges');
      expect(Grund.ausSchluessel('windel'), Grund.windel);
      expect(Grund.ausSchluessel('anderes'), isNull);
    });
  });
}
