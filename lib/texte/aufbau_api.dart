import 'erklaerung.dart';

/// Erklärtext „Aufbau API“ der Einstellungen: was ein eigener Server können
/// muss. Aufbau und Ton wie in den Schwester-Apps.
///
/// Der Inhalt folgt dem, was die App wirklich sendet (`ApiService`), und dem
/// Verhalten des Servers der Entwickler. Ein Test prüft, dass jeder Aufruf
/// aus `ApiService` hier vorkommt. Beispiele nur mit `example.org` und
/// erfundenen Werten.
const List<ErklaerAbschnitt> aufbauApi = <ErklaerAbschnitt>[
  ErklaerAbschnitt('Kurz gesagt', _kurzGesagt),
  ErklaerAbschnitt('Eigenen Server einrichten', _einrichten),
  ErklaerAbschnitt('Grundregeln', _grundregeln),
  ErklaerAbschnitt('So sieht ein Eintrag aus', _eintrag),
  ErklaerAbschnitt('Diese Aufrufe braucht die App', _aufrufe),
  ErklaerAbschnitt('Weitere Aufrufe des Servers', _weitere),
  ErklaerAbschnitt('Ohne Verbindung', _ohneVerbindung),
  ErklaerAbschnitt('Antwort von action=verlauf', _verlauf),
  ErklaerAbschnitt('Anmeldung', _anmeldung),
];

const String _kurzGesagt = r'''In der Betriebsart "Lokal (auf diesem Gerät)" bleibt alles auf diesem Gerät. Dann ist diese Seite nicht nötig.

In der Betriebsart "Server" speichert die App ihre Einträge auf einem eigenen Server, damit mehrere Geräte denselben Stand sehen: Tippt ein Elternteil auf "Schläft jetzt", sieht das andere den laufenden Schlaf. Dafür braucht der Server eine kleine Schnittstelle (API), die die Aufrufe unten beantwortet. Diese Schnittstelle gehört nicht zur App, man richtet sie selbst ein.''';

const String _einrichten = r'''1. Man braucht Webspace oder einen Server mit HTTPS, PHP und einer MariaDB- oder MySQL-Datenbank. Ein übliches Hosting-Paket genügt.
2. In der Datenbank die Tabelle anlegen. Der Befehl dafür steht unter "Aufbau Datenbank".
3. Einen Ordner anlegen, zum Beispiel https://example.org/schlaf-tracker/, und dort eine Datei api.php ablegen, die die Aufrufe unten beantwortet. Diese Seite enthält alles, was ein Entwickler oder eine KI braucht, um die Datei zu schreiben.
4. Einen langen, zufälligen API-Key festlegen. Der Server antwortet nur, wenn die Anfrage ihn im Header "X-API-Key" mitbringt, sonst mit dem Status 401.
5. In der App unter "Einstellungen" die Betriebsart "Server" und die Anmeldung "API - API-Key" wählen. Als Basis-URL die vollständige Adresse der Datei eintragen (https://example.org/schlaf-tracker/api.php) und den Key hinterlegen. "Verbindung testen" zeigt, ob es klappt.''';

const String _grundregeln = r'''• Die Basis-URL ist die vollständige Adresse der api.php. Die App hängt nur "?action=..." an. Sie nimmt nur Adressen an, die mit https:// beginnen.
• Alle Antworten sind JSON in UTF-8. Schreibende Aufrufe sind POST und schicken ihre Angaben als JSON im Body.
• Fehler kommen als {"error": "Text"} mit passendem HTTP-Status. Den Text zeigt die App an, er sollte also ein verständlicher Satz sein.
  400: ungültige Eingabe, zum Beispiel Ende vor Beginn, über 24 Stunden, Zukunft, Zähler außerhalb 0 bis 20 oder Notiz über 200 Zeichen
  401: fehlende oder falsche Anmeldung. Die App bietet dann den Weg in die Einstellungen an.
  404: unbekannte "id" oder unbekannter Aufruf
  409: Es läuft schon ein Schlaf, es läuft keiner, der Zeitraum überschneidet sich mit einem anderen Eintrag, oder es soll ein Eintrag wieder geöffnet werden, der nicht der neueste ist.
• Zeiten speichert der Server in UTC auf volle Minuten. In Antworten stehen sie als ISO 8601 mit Berliner Versatz, zum Beispiel "2026-12-01T20:05:00+01:00". Die App schickt Zeiten als ISO 8601 in UTC, zum Beispiel "2026-12-01T19:05:00Z". Der Server der Entwickler nimmt auch Berliner Ortszeit ohne Zeitzone an ("2026-12-01T20:05"), lehnt sie aber ab, wenn es sie wegen der Zeitumstellung nicht oder doppelt gibt.
• Tagesgrenzen, "heute" und die Frage Nacht oder Tag rechnet der Server in der Zeitzone Europe/Berlin.
• Diese Regeln setzt der Server durch: Es läuft höchstens ein Schlaf. Einträge überschneiden sich nicht. Ein Schlaf dauert höchstens 24 Stunden und liegt nicht in der Zukunft (5 Minuten Spielraum für Uhren, die vorgehen). Jeder Zähler liegt zwischen 0 und 20.''';

const String _eintrag = r'''Überall, wo ein Eintrag vorkommt, hat er diese Form:

{"id": 12, "beginn": "2026-12-01T20:05:00+01:00", "ende": "2026-12-02T06:40:00+01:00",
 "laeuft": false, "ueberfaellig": false, "dauer_minuten": 635, "art": "nacht",
 "unterbr_stillen": 3, "unterbr_windel": 1, "unterbr_sonstiges": 0, "unterbrechungen": 4, "notiz": null}

• "ende" ist null und "laeuft" ist wahr, solange der Schlaf läuft.
• "dauer_minuten" zählt bis zum Ende, beim laufenden Schlaf bis jetzt, höchstens 1440.
• "ueberfaellig" ist wahr, wenn ein Schlaf seit über 24 Stunden läuft. Vermutlich fehlt dann das Ende. Die App zeigt in dem Fall "Ende eintragen" und "Eintrag löschen".
• "art" ist "nacht", wenn der Beginn zwischen 19:00 und 05:59 Berliner Zeit liegt, sonst "tag".
• "unterbr_stillen", "unterbr_windel" und "unterbr_sonstiges" zählen die Unterbrechungen je Grund, "unterbrechungen" ist ihre Summe.
• "notiz" ist ein Text bis 200 Zeichen oder null.''';

const String _aufrufe = r'''• GET <Basis-URL>?action=status
  Füllt den oberen Teil der Startseite. Die App ruft ihn beim Öffnen, beim Zurückkehren in die App, nach Änderungen und bei "Verbindung testen" auf.
  Antwort: {"laeuft": true, "eintrag": {...}, "wach_seit": null, "heute": {"minuten": 580, "tag_minuten": 125, "schlaefchen": 2}}
  "eintrag" ist der laufende Schlaf oder null. "wach_seit" ist das Ende des zuletzt beendeten Schlafs. Es ist null, solange einer läuft oder es noch keinen Eintrag gibt.
  "heute" zählt allen Schlaf am heutigen Berliner Kalendertag in Minuten (an Mitternacht geteilt, der laufende bis jetzt), davon am Tag ("tag_minuten"), und die Schläfchen am Tag, die heute begannen ("schlaefchen").

• GET <Basis-URL>?action=list&limit=30
  Füllt die Liste "Letzte Einträge", neueste zuerst. "limit" darf 1 bis 200 sein.
  Antwort: {"eintraege": [{...}, {...}], "weitere": true}
  "weitere" sagt, ob es ältere Einträge gibt. "Ältere anzeigen" holt dann die nächste Seite mit "&vor=<id>", der "id" des letzten gezeigten Eintrags.

• POST <Basis-URL>?action=start
  "Schläft jetzt": beginnt einen Schlaf. Ohne Body gilt die Uhrzeit des Servers.
  Body, nur wenn die App einen Tipp nachreicht: {"beginn": "2026-12-01T19:05:00Z"}
  Antwort: {"ok": true, "eintrag": {...}}
  Läuft schon ein Schlaf, kommt 409. Die App lädt dann den Stand neu, denn meist hat das andere Gerät schon getippt.

• POST <Basis-URL>?action=stop
  "Aufgewacht": beendet den laufenden Schlaf. Ohne Body gilt die Uhrzeit des Servers.
  Body beim Nachreichen und bei "Ende eintragen": {"ende": "2026-12-02T05:40:00Z"}
  Antwort: {"ok": true, "eintrag": {...}}
  Läuft kein Schlaf, kommt 409. Liegt das Ende noch in der Minute des Beginns, kommt 400, denn zum Verwerfen löscht man den Eintrag. Bei einem überfälligen Schlaf kommt ohne "ende" ebenfalls 400.

• POST <Basis-URL>?action=unterbrechung
  Plus und Minus an den drei Zählern des laufenden Schlafs. Jeder Tipp ist ein Aufruf.
  Body: {"grund": "stillen", "schritt": 1}
  Gründe: stillen, windel, sonstiges. "schritt" ist 1 oder -1. Mit "id" gilt der Aufruf einem bestimmten Eintrag. Die App lässt "id" weg und meint damit den laufenden Schlaf.
  Antwort: {"ok": true, "eintrag": {...}}
  Unter 0 geht es nicht: Ein Minus bei 0 bleibt 0. Über 20 kommt 400. Läuft kein Schlaf, kommt 409.

• POST <Basis-URL>?action=add
  "Nachtragen": trägt einen fertigen Schlaf ein.
  Body: {"beginn": "2026-12-01T12:10:00Z", "ende": "2026-12-01T13:25:00Z", "unterbr_stillen": 0, "unterbr_windel": 1, "unterbr_sonstiges": 0, "notiz": "im Kinderwagen"}
  "beginn" und "ende" sind Pflicht, die Zähler und "notiz" dürfen fehlen.
  Antwort: {"ok": true, "eintrag": {...}}
  Überschneidet sich der Zeitraum mit einem anderen Eintrag, kommt 409.

• POST <Basis-URL>?action=update
  "Bearbeiten": ändert einen Eintrag. Nur die genannten Felder ändern sich.
  Body: {"id": 12, "ende": "2026-12-02T05:55:00Z", "unterbr_stillen": 2}
  Mit {"id": 12, "ende": null} läuft der Eintrag wieder. So arbeiten "Schläft weiter" und "Rückgängig" nach "Aufgewacht". Das geht nur beim neuesten Eintrag und nur, wenn kein anderer läuft, sonst kommt 409.
  Antwort: {"ok": true, "eintrag": {...}}

• POST <Basis-URL>?action=delete
  Löscht einen Eintrag. So arbeitet auch "Rückgängig" nach "Schläft jetzt".
  Body: {"id": 12}
  Antwort: {"ok": true, "removed": 12}. Gibt es den Eintrag nicht, kommt 404.

• GET <Basis-URL>?action=verlauf&zeitraum=7t
  Liefert die fertig gerechneten Diagramme für die Ansicht "Verlauf". Zeiträume: 7t, 30t, 6m, 1j. Ohne "zeitraum" gilt 30t. Bei einem anderen Wert kommt 400 mit {"error": "Unbekannter Zeitraum", "erlaubt": ["7t", "30t", "6m", "1j"]}.
  Der Aufbau der Antwort steht weiter unten. Fehlt dieser Aufruf auf dem Server, zeigt nur die Ansicht "Verlauf" die Fehlermeldung des Servers und "Erneut versuchen", alles andere funktioniert.''';

const String _weitere = r'''Die App nutzt ihn nicht. Er ist praktisch für andere Programme, etwa eine Haussteuerung.

• GET <Basis-URL>?action=last
  Der neueste Eintrag: {"eintrag": {...}}. Ohne Einträge: {"eintrag": null}''';

const String _ohneVerbindung = r'''Ist der Server nicht erreichbar, merkt sich die App diese Tipps mit ihrer Uhrzeit: "Schläft jetzt", "Aufgewacht", Plus und Minus an den Zählern und "Rückgängig" nach "Schläft jetzt". Die Startseite zeigt solange den erwarteten Stand und den Hinweis, dass Tipps auf die Verbindung warten.

Sobald der Server wieder antwortet, reicht die App die Tipps der Reihe nach nach: start mit "beginn", stop mit "ende". Lehnt der Server einen Tipp ab (400, 404 oder 409), verwirft die App ihn, zeigt den Stand des Servers und meldet das.

Nachtragen, Bearbeiten und das Löschen älterer Einträge gehen nur mit Verbindung.

Die Ansicht "Verlauf" merkt sich je Zeitraum die zuletzt geladene Antwort von action=verlauf. Ohne Verbindung zeigt sie diesen Stand mit Datum und Uhrzeit. Wurde der Zeitraum noch nie geladen, steht dort ein Satz statt leerer Diagramme.''';

const String _verlauf =
    r'''Der Server rechnet alles aus, die App zeichnet nur. Beispiel, gekürzt:

{"version": 1, "app": "schlaf", "zeitraum": "7t", "zeitzone": "Europe/Berlin",
 "von": "2026-11-26", "bis": "2026-12-02", "buendel": "tag",
 "achse": [{"von": "2026-11-26", "bis": "2026-11-26", "label": "Do", "lang": "Donnerstag, 26.11.2026", "teilweise": false}],
 "zusammenfassung": [{"name": "Ø Schlaf pro Tag", "wert": 13.2, "einheit": "Std."}],
 "diagramme": [{"id": "schlaf", "art": "balken", "titel": "Schlaf pro Tag", "einheit": "Std.", "gestapelt": true,
   "reihen": [{"id": "nacht", "name": "Nacht", "farbe": "data-3", "werte": [9.5, 10, null]}]}]}

• "achse" hat einen Eintrag je Balken, von alt nach neu. Bei 7t und 30t ist das ein Tag, bei 6m eine Kalenderwoche (26 Wochen), bei 1j ein Monat (12 Monate). "label" ist die kurze Beschriftung, "lang" die ausgeschriebene. "teilweise" ist wahr beim Abschnitt, der noch läuft: heute, die laufende Woche oder der laufende Monat.
• Bei Woche und Monat stehen die Werte als Durchschnitt pro Tag.
• "zusammenfassung" sind die Kennzahlen über den Diagrammen. "wert" darf null sein, wenn es im Zeitraum nichts zu rechnen gibt.
• Jedes Diagramm hat "id", "art", "titel" und "einheit".
  art "balken": "gestapelt" (wahr oder falsch) und "reihen". Jede Reihe hat "id", "name", "farbe" und "werte" mit genau so vielen Zahlen wie "achse". null bedeutet Lücke, 0 bedeutet nichts an diesem Tag.
  art "kurve": wie Balken, als Linie gezeichnet.
  art "kreis": "segmente" mit "id", "name", "farbe" und "wert".
• "farbe" ist ein Name von "data-1" bis "data-6", kein Farbwert.

Der Server der Entwickler liefert für den Schläfchen-Tracker: Balken "Schlaf pro Tag" in Stunden (gestapelt nach Nacht und Tag), Balken "Unterbrechungen pro Nacht" (gestapelt nach Stillen, Windel, Sonstiges) und Kurve "Längster Schlaf am Stück" in Stunden. Gab es im Zeitraum Unterbrechungen, kommt der Kreis "Gründe der Unterbrechungen" dazu. Die App zeichnet jedes Diagramm, das der Server schickt, in dieser Reihenfolge. Arten, die sie nicht kennt, überspringt sie. Steht in "version" etwas anderes als 1, zeigt sie statt der Diagramme den Hinweis, die App zu aktualisieren.

"Schlaf pro Tag" teilt jeden Schlaf an Mitternacht auf die Kalendertage. Die übrigen Auswertungen ordnen einen Schlaf dem Tag seines Beginns zu, bei Beginn vor 06:00 dem Vortag. So bleibt eine Nacht beisammen.''';

const String _anmeldung = r'''• Die App sendet den Header "X-API-Key: <Key>" bei jeder der drei Anmeldungen mit, sobald ein Key eingetragen ist.
• So prüft der Server der Entwickler: Hat der Webserver ein gültiges Client-Zertifikat gesehen, ist kein Key nötig. In jedem anderen Fall muss der Key stimmen. Sonst kommt 401 mit {"error": "Unauthorized"}.
• "API - API-Key": Der Key ist der einzige Schutz. Deshalb nimmt die App nur Adressen mit https:// an.
• "API - mTLS (optional +API-Key)": zusätzlich ein Client-Zertifikat. In den Einstellungen wählt man die Dateien client.crt und client.key aus (PEM, der Schlüssel ohne Passwort). Die App übernimmt sie in ihren eigenen Speicher. Das Zertifikat prüft der Webserver, nicht die api.php. Er sagt ihr nur, ob es gültig war.
• "Cloudflare Access Header": zusätzlich die Header "CF-Access-Client-Id: <ID>" und "CF-Access-Client-Secret: <Secret>" eines Service-Tokens. Cloudflare prüft sie, bevor die Anfrage den Server erreicht. Die api.php prüft sie nicht. Der Key bleibt hier deshalb nötig.''';
