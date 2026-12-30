#!/usr/bin/env bash
# Prüft im Android-Emulator (oder an einem Gerät mit Debug-Build), dass die
# Handy-App Anfragen der Uhr beantwortet, auch wenn sie nicht läuft.
#
# Aufruf: tool/uhr_probe.sh [build/app/outputs/flutter-apk/app-debug.apk]
#
# Der Debug-Build hat dafür den Eingang UhrProbe: Er reicht eine Anfrage so
# an UhrZentrale, wie es sonst der Dienst für die Wear-OS-App tut, und
# schreibt die Antwort ins Protokoll. Geprüft wird in der Betriebsart
# „Lokal“ einer frisch installierten App, mit erfundenen Tipps:
#
#   1. App läuft nicht: status, start und ein Zähler über den Motor ohne
#      Oberfläche (Einstieg uhrMain).
#   2. App wird geöffnet: Dieselbe Datenbank, die offene App antwortet selbst.
#   3. App wieder beendet: „Rückgängig“ über einen neuen Motor ohne Oberfläche.
set -euo pipefail

APK=${1:-build/app/outputs/flutter-apk/app-debug.apk}
PAKET=org.dwarftsch.schlaf
nummer=0

# Schickt eine Anfrage und gibt die Antwort aus (wartet bis zu 60 Sekunden).
frage() {
  nummer=$((nummer + 1))
  local kennung="probe-$nummer-$RANDOM"
  adb shell am broadcast -n "$PAKET/.uhr.UhrProbe" \
    --es anfrage "'$1'" --es kennung "$kennung" > /dev/null
  for _ in $(seq 1 60); do
    local zeile
    zeile=$(adb logcat -d -s UhrProbe:I | grep -F "$kennung" | tail -n 1 || true)
    if [ -n "$zeile" ]; then
      echo "${zeile#*"$kennung" }"
      return 0
    fi
    sleep 1
  done
  echo "keine Antwort auf $1" >&2
  adb logcat -d | tail -n 80 >&2
  return 1
}

# Erwartet, dass die Antwort den Text enthält.
erwarte() {
  local antwort=$1 text=$2
  if [[ "$antwort" != *"$text"* ]]; then
    echo "FEHLER: erwartet $text" >&2
    echo "        bekommen $antwort" >&2
    exit 1
  fi
}

adb install -r "$APK" > /dev/null
adb shell pm clear "$PAKET" > /dev/null
adb logcat -c

echo "1. Die App läuft nicht"
adb shell am force-stop "$PAKET"
antwort=$(frage '{"action":"status"}'); echo "   status: $antwort"
erwarte "$antwort" '"ok":true'
erwarte "$antwort" '"laeuft":false'
antwort=$(frage '{"action":"start"}'); echo "   start: $antwort"
erwarte "$antwort" '"laeuft":true'
erwarte "$antwort" '"rueckgaengig":{"art":"start"'
antwort=$(frage '{"action":"unterbrechung","arguments":{"grund":"stillen","schritt":1}}')
echo "   unterbrechung: $antwort"
erwarte "$antwort" '"unterbr_stillen":1'

echo "2. Die App ist offen"
adb shell am start -n "$PAKET/.MainActivity" > /dev/null
sleep 12
antwort=$(frage '{"action":"status"}'); echo "   status: $antwort"
erwarte "$antwort" '"laeuft":true'
erwarte "$antwort" '"unterbr_stillen":1'
antwort=$(frage '{"action":"verbindung"}'); echo "   verbindung: $antwort"
erwarte "$antwort" '"mode":"lokal"'

echo "3. Die App ist wieder beendet"
adb shell am force-stop "$PAKET"
# „Rückgängig“ statt „Aufgewacht“: In der Minute des Beginns lässt sich ein
# Schlaf nicht beenden, und so lange soll die Probe nicht warten.
antwort=$(frage '{"action":"rueckgaengig","arguments":{"art":"start","id":1}}')
echo "   rueckgaengig: $antwort"
erwarte "$antwort" '"ok":true'
erwarte "$antwort" '"laeuft":false'
erwarte "$antwort" '"meldung":"Zurückgenommen"'
antwort=$(frage '{"action":"tanzen"}'); echo "   unbekannt: $antwort"
erwarte "$antwort" '"ok":false'

echo "Die Handy-App beantwortet die Uhr mit und ohne Oberfläche."
