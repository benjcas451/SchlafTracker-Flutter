/// Die Rechen- und Prüfregeln des Servers (`inc/app.php`), für den lokalen
/// Modus und für den erwarteten Stand ohne Verbindung. Fehlertexte und
/// Statuscodes stimmen wörtlich mit dem Server überein.
library;

import '../models/eintrag.dart';
import '../util/berlin_zeit.dart';
import 'fehler.dart';

/// Zähler je Grund: 0 bis 20.
const int zaehlerMax = 20;

/// Notiz: höchstens 200 Zeichen.
const int notizMax = 200;

/// Längster Schlaf; auch: so weit darf der Beginn eines laufenden Schlafs zurückliegen.
const Duration maxDauer = Duration(hours: 24);

/// Toleranz für Uhren, die leicht vorgehen.
const Duration zukunftToleranz = Duration(minutes: 5);

/// Ein Eintrag, wie er in der Datenbank steht (Zeiten in UTC, volle Minuten).
class Zeile {
  const Zeile({
    required this.id,
    required this.beginn,
    required this.ende,
    this.unterbrStillen = 0,
    this.unterbrWindel = 0,
    this.unterbrSonstiges = 0,
    this.notiz,
  });

  final int id;
  final DateTime beginn;
  final DateTime? ende;
  final int unterbrStillen;
  final int unterbrWindel;
  final int unterbrSonstiges;
  final String? notiz;

  int zaehler(Grund grund) => switch (grund) {
    Grund.stillen => unterbrStillen,
    Grund.windel => unterbrWindel,
    Grund.sonstiges => unterbrSonstiges,
  };

  Zeile mit({
    DateTime? beginn,
    Wert<DateTime?>? ende,
    int? unterbrStillen,
    int? unterbrWindel,
    int? unterbrSonstiges,
    Wert<String?>? notiz,
  }) => Zeile(
    id: id,
    beginn: beginn ?? this.beginn,
    ende: ende == null ? this.ende : ende.wert,
    unterbrStillen: unterbrStillen ?? this.unterbrStillen,
    unterbrWindel: unterbrWindel ?? this.unterbrWindel,
    unterbrSonstiges: unterbrSonstiges ?? this.unterbrSonstiges,
    notiz: notiz == null ? this.notiz : notiz.wert,
  );

  Zeile mitZaehler(Grund grund, int wert) => switch (grund) {
    Grund.stillen => mit(unterbrStillen: wert),
    Grund.windel => mit(unterbrWindel: wert),
    Grund.sonstiges => mit(unterbrSonstiges: wert),
  };
}

/// Ein laufender Schlaf, der seit über 24 Stunden nicht beendet wurde.
bool istUeberfaellig(DateTime beginn, DateTime? ende, DateTime jetzt) =>
    ende == null && jetzt.difference(beginn).inSeconds > maxDauer.inSeconds;

/// Ende für Anzeige und Auswertung: Läuft der Schlaf noch, zählt er bis
/// jetzt, höchstens 24 Stunden.
DateTime wirksamesEnde(DateTime beginn, DateTime? ende, DateTime jetzt) {
  if (ende != null) return ende;
  final DateTime grenze = beginn.add(maxDauer);
  DateTime bis = aufMinute(jetzt);
  if (bis.isBefore(beginn)) bis = beginn;
  return bis.isAfter(grenze) ? grenze : bis;
}

/// Der Eintrag, wie ihn der Server ausgibt.
Eintrag eintragAusZeile(Zeile z, DateTime jetzt) {
  final DateTime bis = wirksamesEnde(z.beginn, z.ende, jetzt);
  final int minuten = bis.difference(z.beginn).inMinutes;
  return Eintrag(
    id: z.id,
    beginn: z.beginn,
    ende: z.ende,
    laeuft: z.ende == null,
    ueberfaellig: istUeberfaellig(z.beginn, z.ende, jetzt),
    dauerMinuten: minuten < 0 ? 0 : minuten,
    art: Art.ausBeginn(z.beginn),
    unterbrStillen: z.unterbrStillen,
    unterbrWindel: z.unterbrWindel,
    unterbrSonstiges: z.unterbrSonstiges,
    notiz: z.notiz,
  );
}

/// „Heute“: aller Schlaf am heutigen Berliner Kalendertag (an Mitternacht
/// geteilt, der laufende bis jetzt), davon am Tag, und die Zahl der
/// Tagschläfchen, die heute begannen.
Heute heuteAusZeilen(Iterable<Zeile> zeilen, DateTime jetzt) {
  final String heute = berlinTag(jetzt);
  int minuten = 0;
  int tagMinuten = 0;
  int schlaefchen = 0;
  for (final Zeile z in zeilen) {
    final DateTime bis = wirksamesEnde(z.beginn, z.ende, jetzt);
    final int anteil = teileNachTagen(z.beginn, bis)[heute] ?? 0;
    minuten += anteil;
    if (!istNachtschlaf(z.beginn)) {
      tagMinuten += anteil;
      if (berlinTag(z.beginn) == heute) schlaefchen++;
    }
  }
  return Heute(
    minuten: minuten,
    tagMinuten: tagMinuten,
    schlaefchen: schlaefchen,
  );
}

/// Der Stand, wie ihn `action=status` ausgibt, aus allen (oder den jüngsten)
/// Zeilen gerechnet.
Status statusAusZeilen(Iterable<Zeile> zeilen, DateTime jetzt) {
  Zeile? laufend;
  DateTime? letztesEnde;
  for (final Zeile z in zeilen) {
    final DateTime? ende = z.ende;
    if (ende == null) {
      if (laufend == null || z.id > laufend.id) laufend = z;
    } else if (letztesEnde == null || ende.isAfter(letztesEnde)) {
      letztesEnde = ende;
    }
  }
  // Für „Heute“ reichen Einträge, die frühestens 24 Stunden vor dem heutigen
  // Tagesbeginn begonnen haben.
  final DateTime tagesbeginn = berlinTagesbeginn(jetzt);
  final DateTime von = tagesbeginn.subtract(maxDauer);
  final DateTime bis = berlinNaechsteMitternacht(jetzt);
  return Status(
    laeuft: laufend != null,
    eintrag: laufend == null ? null : eintragAusZeile(laufend, jetzt),
    wachSeit: laufend == null ? letztesEnde : null,
    heute: heuteAusZeilen(
      zeilen.where(
        (Zeile z) => !z.beginn.isBefore(von) && z.beginn.isBefore(bis),
      ),
      jetzt,
    ),
  );
}

final DateTime _jahr2000 = DateTime.utc(2000);

/// Prüft Beginn und Ende eines neuen oder geänderten Schlafs. Wirft
/// [SchlafFehler] (400) mit dem Text des Servers.
void pruefeSpanne(DateTime beginn, DateTime? ende, DateTime jetzt) {
  final DateTime spaetestens = jetzt.add(zukunftToleranz);
  if (beginn.isBefore(_jahr2000)) {
    throw const SchlafFehler('Der Beginn liegt vor dem Jahr 2000.', 400);
  }
  if (beginn.isAfter(spaetestens)) {
    throw const SchlafFehler('Der Beginn liegt in der Zukunft.', 400);
  }
  if (ende == null) {
    if (jetzt.difference(beginn).inSeconds > maxDauer.inSeconds) {
      throw const SchlafFehler(
        'Ein laufender Schlaf kann höchstens 24 Stunden zurückliegen. '
        'Bitte Beginn und Ende eintragen.',
        400,
      );
    }
    return;
  }
  if (!ende.isAfter(beginn)) {
    throw const SchlafFehler('Das Ende muss nach dem Beginn liegen.', 400);
  }
  if (ende.isAfter(spaetestens)) {
    throw const SchlafFehler('Das Ende liegt in der Zukunft.', 400);
  }
  if (ende.difference(beginn).inSeconds > maxDauer.inSeconds) {
    throw const SchlafFehler(
      'Ein Schlaf kann höchstens 24 Stunden dauern.',
      400,
    );
  }
}

/// Zähler 0 bis 20, sonst [SchlafFehler] (400).
int pruefeZaehler(Object? wert, Grund grund) {
  if (wert is! int || wert < 0 || wert > zaehlerMax) {
    throw SchlafFehler(
      '${grund.anzeige}: ganze Zahl von 0 bis $zaehlerMax erwartet',
      400,
    );
  }
  return wert;
}

final RegExp _steuerzeichen = RegExp(r'[\x00-\x1F\x7F]');

/// Notiz ohne Leerraum am Rand; leer wird `null`. Steuerzeichen und mehr als
/// 200 Zeichen ergeben [SchlafFehler] (400).
String? pruefeNotiz(Object? wert) {
  if (wert == null) return null;
  if (wert is! String) {
    throw const SchlafFehler('Notiz: Text erwartet', 400);
  }
  if (_steuerzeichen.hasMatch(wert)) {
    throw const SchlafFehler('Notiz: ungültige Zeichen', 400);
  }
  final String text = wert.trim();
  if (text.isEmpty) return null;
  if (text.runes.length > notizMax) {
    throw const SchlafFehler('Notiz: höchstens $notizMax Zeichen', 400);
  }
  return text;
}

/// Neuer Zählerstand nach einem Tipp: nie unter 0, über 20 [SchlafFehler] (400).
int zaehlerNachSchritt(int bisher, int schritt, Grund grund) {
  if (schritt != 1 && schritt != -1) {
    throw const SchlafFehler('schritt: 1 oder -1 erwartet', 400);
  }
  final int neu = bisher + schritt < 0 ? 0 : bisher + schritt;
  if (neu > zaehlerMax) {
    throw SchlafFehler('${grund.anzeige}: höchstens $zaehlerMax', 400);
  }
  return neu;
}

/// Fehlertext bei Überschneidung mit einem anderen Eintrag.
String ueberschneidungText(DateTime andererBeginn, DateTime? anderesEnde) {
  final String von =
      '${berlinTagMonat(andererBeginn)} ${berlinUhrzeit(andererBeginn)}';
  final String bis = anderesEnde == null
      ? 'läuft noch'
      : 'bis ${berlinUhrzeit(anderesEnde)}';
  return 'Der Zeitraum überschneidet sich mit einem anderen Eintrag ($von, $bis).';
}

/// Texte, die Server und lokaler Dienst gleich verwenden.
abstract final class Fehlertext {
  static const String laeuftBereits = 'Es läuft bereits ein Schlaf.';
  static const String laeuftKeiner = 'Es läuft kein Schlaf.';
  static const String gibtEsNicht = 'Diesen Eintrag gibt es nicht (mehr).';
  static const String nurDerNeueste =
      'Nur der neueste Eintrag lässt sich wieder öffnen.';
  static const String ueberfaellig =
      'Der Schlaf läuft seit über 24 Stunden. Bitte das Ende eintragen.';
  static const String geradeBegonnen =
      'Der Schlaf hat gerade erst begonnen. Zum Verwerfen bitte den Eintrag löschen.';
}
