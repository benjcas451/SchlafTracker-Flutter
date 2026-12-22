import 'package:shared_preferences/shared_preferences.dart';

import '../models/verlauf.dart';
import 'fehler.dart';

/// Zustand der Ansicht „Verlauf“: lädt, Fehler, Daten oder eine Antwort in
/// einem Format, das diese App noch nicht kennt.
sealed class VerlaufZustand {
  const VerlaufZustand();
}

class VerlaufLaedt extends VerlaufZustand {
  const VerlaufLaedt();
}

/// Ein Satz statt Diagrammen, mit „Erneut versuchen“.
class VerlaufFehler extends VerlaufZustand {
  const VerlaufFehler(this.text, {this.anmeldungNoetig = false});

  final String text;

  /// 401 oder unvollständige Einstellungen: Die Ansicht bietet zusätzlich
  /// den Weg in die Einstellungen an.
  final bool anmeldungNoetig;
}

class VerlaufDaten extends VerlaufZustand {
  const VerlaufDaten(this.verlauf, {this.stand, this.beispiel = false});

  final Verlauf verlauf;

  /// Zeitpunkt der gespeicherten Antwort (UTC), wenn sie ohne Verbindung aus
  /// dem Zwischenspeicher kommt; sonst `null`.
  final DateTime? stand;

  /// Fest mitgelieferte Beispielantwort (Betriebsart „Lokal“).
  final bool beispiel;
}

/// Der Server liefert eine andere `version` des Vertrags: Hinweis auf ein
/// Update der App statt Diagrammen.
class VerlaufNeueresFormat extends VerlaufZustand {
  const VerlaufNeueresFormat();
}

/// Eine gespeicherte Rohantwort mit ihrem Zeitpunkt.
class VerlaufStand {
  const VerlaufStand(this.json, this.zeit);

  final String json;
  final DateTime zeit;
}

/// Ablage für die letzte Antwort je Schlüssel (in Tests im Arbeitsspeicher,
/// in der App [VerlaufSpeicher]).
abstract interface class VerlaufAblage {
  Future<void> speichern(String schluessel, String json, DateTime zeit);

  /// Rohantwort und Zeitpunkt, oder `null`, wenn noch nichts gespeichert ist.
  VerlaufStand? laden(String schluessel);
}

/// Letzte geladene Antwort je Schlüssel (Verbindung und Zeitraum), damit der
/// Verlauf ohne Verbindung den letzten Stand zeigen kann. Gespeichert wird
/// die Rohantwort des Servers samt Zeitpunkt; gerechnet wird nichts.
class VerlaufSpeicher implements VerlaufAblage {
  const VerlaufSpeicher(this._prefs);

  final SharedPreferences _prefs;

  static const String _praefix = 'schlaf.verlauf.';

  static String _json(String schluessel) => '${_praefix}json.$schluessel';
  static String _zeit(String schluessel) => '${_praefix}zeit.$schluessel';

  @override
  Future<void> speichern(String schluessel, String json, DateTime zeit) async {
    await _prefs.setString(_json(schluessel), json);
    await _prefs.setInt(_zeit(schluessel), zeit.millisecondsSinceEpoch);
  }

  @override
  VerlaufStand? laden(String schluessel) {
    final String? json = _prefs.getString(_json(schluessel));
    if (json == null) return null;
    return VerlaufStand(
      json,
      DateTime.fromMillisecondsSinceEpoch(
        _prefs.getInt(_zeit(schluessel)) ?? 0,
        isUtc: true,
      ),
    );
  }
}

/// Der ganze Ablauf für eine Antwort vom Server, wie in den Schwester-Apps:
/// abrufen, lesen, speichern. Scheitert der Abruf an der Verbindung,
/// erscheint der zuletzt gespeicherte Stand dieses Schlüssels (mit seinem
/// Zeitpunkt); gibt es keinen, ein Satz statt leerer Diagramme. Andere Fehler
/// (401, 400, 404 …) werden gemeldet und nie mit einem alten Stand überdeckt.
///
/// [abruf] liefert die Rohantwort des Servers oder wirft [SchlafFehler].
Future<VerlaufZustand> ladeVerlaufVomServer({
  required String schluessel,
  required VerlaufAblage ablage,
  required Future<String> Function() abruf,
  required DateTime Function() jetzt,
}) async {
  final String text;
  try {
    text = await abruf();
  } on SchlafFehler catch (fehler) {
    if (!fehler.istNetzfehler) {
      return VerlaufFehler(
        'Der Verlauf konnte nicht geladen werden. ${fehler.text}',
        anmeldungNoetig: fehler.anmeldungNoetig,
      );
    }
    final VerlaufStand? alt = ablage.laden(schluessel);
    if (alt != null) {
      try {
        return VerlaufDaten(Verlauf.ausText(alt.json), stand: alt.zeit);
      } on FormatException {
        // Ein unlesbarer Stand ist kein Stand.
      }
    }
    return const VerlaufFehler(
      'Keine Verbindung. Für diesen Zeitraum ist noch kein Stand gespeichert.',
    );
  } on Exception {
    // Die Dienste melden sich mit SchlafFehler; alles andere ist unerwartet
    // und soll die Ansicht trotzdem nicht ohne Antwort lassen.
    return const VerlaufFehler('Der Verlauf konnte nicht geladen werden.');
  }
  final Verlauf verlauf;
  try {
    verlauf = Verlauf.ausText(text);
  } on VerlaufVersionFehler {
    return const VerlaufNeueresFormat();
  } on FormatException {
    return const VerlaufFehler(
      'Die Antwort des Servers ließ sich nicht lesen.',
    );
  }
  await ablage.speichern(schluessel, text, jetzt().toUtc());
  return VerlaufDaten(verlauf);
}

/// Betriebsart „Lokal“: die fest mitgelieferte Beispielantwort, als Beispiel
/// gekennzeichnet.
Future<VerlaufZustand> ladeVerlaufBeispiel(
  Future<String> Function() abruf,
) async {
  try {
    return VerlaufDaten(Verlauf.ausText(await abruf()), beispiel: true);
  } on SchlafFehler catch (fehler) {
    return VerlaufFehler(fehler.text);
  } on FormatException {
    return const VerlaufFehler(
      'Für diesen Zeitraum gibt es keine Beispieldaten.',
    );
  }
}
