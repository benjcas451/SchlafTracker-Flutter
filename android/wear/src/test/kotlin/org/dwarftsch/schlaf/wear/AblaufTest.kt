package org.dwarftsch.schlaf.wear

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** Quelle, die mit [antwort] antwortet oder [fehler] wirft und mitzählt. */
class FakeQuelle(var antwort: Antwort = Antwort(null), var fehler: Exception? = null) : SchlafQuelle {
    val aufrufe = mutableListOf<String>()

    private fun aufruf(name: String): Antwort {
        aufrufe += name
        fehler?.let { throw it }
        return antwort
    }

    override fun stand() = aufruf("stand")
    override fun start() = aufruf("start")
    override fun stop() = aufruf("stop")
    override fun unterbrechung(grund: Grund, schritt: Int) = aufruf("unterbrechung ${grund.schluessel} $schritt")
    override fun zuruecknehmen(tipp: Rueckgaengig) = aufruf("rueckgaengig ${tipp.art.schluessel} ${tipp.id}")
}

class AblaufTest {

    private val schlaeft = Beispiele.stand(Beispiele.SCHLAEFT)
    private val wach = Beispiele.stand(Beispiele.WACH)

    // --- Wegewahl --------------------------------------------------------------

    @Test
    fun `ohne übernommene Verbindung geht alles über das Handy`() {
        val handy = FakeQuelle(Antwort(wach))
        val ergebnis = Wegewahl(null, handy).ausfuehren { it.start() }

        assertTrue(ergebnis.ueberHandy)
        assertNull(ergebnis.hinweis)
        assertEquals(listOf("start"), handy.aufrufe)
    }

    @Test
    fun `mit Verbindung geht es direkt, das Handy bleibt außen vor`() {
        val direkt = FakeQuelle(Antwort(schlaeft))
        val handy = FakeQuelle()
        val ergebnis = Wegewahl(direkt, handy).ausfuehren { it.start() }

        assertFalse(ergebnis.ueberHandy)
        assertTrue(handy.aufrufe.isEmpty())
    }

    @Test
    fun `nie gesendet - ausweichen auf das Handy, mit Hinweis`() {
        val direkt = FakeQuelle(fehler = NichtErreicht("Der Server ist von der Uhr aus nicht erreichbar."))
        val handy = FakeQuelle(Antwort(schlaeft))
        val ergebnis = Wegewahl(direkt, handy).ausfuehren { it.start() }

        assertTrue(ergebnis.ueberHandy)
        assertEquals(
            "Der Server ist von der Uhr aus nicht erreichbar. Über das Handy erledigt.",
            ergebnis.hinweis,
        )
        assertEquals(listOf("start"), handy.aufrufe)
    }

    @Test
    fun `unklarer Ausgang - kein zweiter Versuch, sonst droht ein doppelter Eintrag`() {
        val direkt = FakeQuelle(fehler = QuelleFehler("Die Verbindung zum Server wurde unterbrochen."))
        val handy = FakeQuelle(Antwort(schlaeft))

        assertThrows(QuelleFehler::class.java) { Wegewahl(direkt, handy).ausfuehren { it.start() } }
        assertTrue(handy.aufrufe.isEmpty())
    }

    @Test
    fun `weder Server noch Handy erreichbar`() {
        val direkt = FakeQuelle(fehler = NichtErreicht("Der Server ist von der Uhr aus nicht erreichbar."))
        val handy = FakeQuelle(fehler = NichtErreicht(DatenschichtFunk.NICHT_ERREICHBAR))

        val fehler = assertThrows(QuelleFehler::class.java) {
            Wegewahl(direkt, handy).ausfuehren { it.stand() }
        }
        assertEquals(
            "Der Server ist von der Uhr aus nicht erreichbar. Auch das Handy ist nicht erreichbar.",
            fehler.message,
        )
    }

    // --- Anzeige ---------------------------------------------------------------

    private fun vomHandy(antwort: Antwort) = Wegewahl.Ergebnis(antwort, ueberHandy = true)

    private fun direkt(antwort: Antwort) = Wegewahl.Ergebnis(antwort, ueberHandy = false)

    @Test
    fun `über das Handy gilt dessen Rückgängig, auch für Tipps, die noch warten`() {
        // Ein Start ohne Verbindung trägt auf dem Handy eine vorläufige id.
        val tipp = Rueckgaengig(Rueckgaengig.Art.START, -1)
        val mit = Ablauf.nachAntwort(Anzeige(), vomHandy(Antwort(schlaeft, tipp, wartend = 1)))
        assertEquals(tipp, mit.rueckgaengig)
        assertEquals(1, mit.wartend)

        // Nachgereicht: Das Handy nennt den Tipp jetzt mit der id des Servers.
        val danach = Ablauf.nachAntwort(mit, vomHandy(Antwort(schlaeft, tipp.copy(id = 12))))
        assertEquals(12, danach.rueckgaengig?.id)
        assertEquals(0, danach.wartend)
    }

    @Test
    fun `startet die Handy-App neu, bleibt Rückgängig, solange der Stand passt`() {
        val tipp = Rueckgaengig(Rueckgaengig.Art.START, 12)
        val nachStart = Ablauf.nachAntwort(Anzeige(), vomHandy(Antwort(schlaeft, tipp)))

        // Die neu gestartete App weiß von dem Tipp nichts mehr.
        val spaeter = Ablauf.nachAntwort(nachStart, vomHandy(Antwort(schlaeft)))
        assertEquals(tipp, spaeter.rueckgaengig)

        // Hat inzwischen jemand „Aufgewacht“ getippt, ist er überholt.
        assertNull(Ablauf.nachAntwort(spaeter, vomHandy(Antwort(wach))).rueckgaengig)
    }

    @Test
    fun `nach Aufgewacht merkt sich die Uhr das Ende aus dem Stand des Handys`() {
        val tipp = Rueckgaengig(Rueckgaengig.Art.STOP, 12)
        val nachStop = Ablauf.nachAntwort(Anzeige(stand = schlaeft), vomHandy(Antwort(wach, tipp)))
        assertEquals(wach.wachSeit, nachStop.rueckgaengig?.ende)

        // Auch dieser Tipp übersteht einen Neustart der Handy-App …
        val spaeter = Ablauf.nachAntwort(nachStop, vomHandy(Antwort(wach)))
        assertEquals(12, spaeter.rueckgaengig?.id)
        // … aber keinen neuen Schlaf.
        assertNull(Ablauf.nachAntwort(spaeter, vomHandy(Antwort(schlaeft))).rueckgaengig)
    }

    @Test
    fun `direkt bleibt der Tipp, solange der Stand zu ihm passt`() {
        val tipp = Rueckgaengig(Rueckgaengig.Art.START, 12)
        val nachStart = Ablauf.nachAntwort(Anzeige(), direkt(Antwort(schlaeft, tipp)))
        assertEquals(tipp, nachStart.rueckgaengig)

        // Ein Zähler-Tipp ändert daran nichts.
        val nachZaehler = Ablauf.nachAntwort(nachStart, direkt(Antwort(schlaeft)))
        assertEquals(tipp, nachZaehler.rueckgaengig)

        // Das andere Gerät hat „Aufgewacht“ getippt: Der Tipp ist überholt.
        val nachAnderem = Ablauf.nachAntwort(nachZaehler, direkt(Antwort(wach)))
        assertNull(nachAnderem.rueckgaengig)
    }

    @Test
    fun `nach dem Zurücknehmen ist nichts mehr zurückzunehmen`() {
        val tipp = Rueckgaengig(Rueckgaengig.Art.START, 12)
        val vorher = Anzeige(stand = schlaeft, rueckgaengig = tipp)
        val danach = Ablauf.nachAntwort(vorher, direkt(Antwort(wach, meldung = "Zurückgenommen")))

        assertNull(danach.rueckgaengig)
        assertEquals("Zurückgenommen", danach.meldung)
    }

    @Test
    fun `Meldung und Hinweis des Ausweichens stehen untereinander`() {
        val ergebnis = Wegewahl.Ergebnis(
            Antwort(wach, meldung = "Aufgewacht nach 45 Min"),
            ueberHandy = true,
            hinweis = "Über das Handy erledigt.",
        )
        assertEquals(
            "Aufgewacht nach 45 Min\nÜber das Handy erledigt.",
            Ablauf.nachAntwort(Anzeige(), ergebnis).meldung,
        )
    }

    @Test
    fun `eine Antwort löscht den alten Fehler, ein Fehler behält den Stand`() {
        val mitFehler = Ablauf.nachFehler(Anzeige(stand = wach), NichtErreicht("Das Handy ist nicht erreichbar."))
        assertEquals("Das Handy ist nicht erreichbar.", mitFehler.fehler)
        assertEquals(wach, mitFehler.stand)

        assertNull(Ablauf.nachAntwort(mitFehler, vomHandy(Antwort(wach))).fehler)
    }

    @Test
    fun `lehnt das Handy ab, gilt der Stand, den es mitschickt`() {
        val vorher = Anzeige(stand = schlaeft, rueckgaengig = Rueckgaengig(Rueckgaengig.Art.START, 12))
        val danach = Ablauf.nachFehler(vorher, QuelleFehler("Es läuft kein Schlaf.", Antwort(wach)))

        assertEquals("Es läuft kein Schlaf.", danach.fehler)
        assertEquals(wach, danach.stand)
        assertNull(danach.rueckgaengig)
    }

    @Test
    fun `Unerwartetes bekommt einen eigenen Satz statt einer Java-Meldung`() {
        val danach = Ablauf.nachFehler(Anzeige(), IllegalStateException("null"))
        assertEquals("Das hat nicht geklappt. Bitte noch einmal versuchen.", danach.fehler)
    }

    @Test
    fun `die Dauer läuft mit der Uhr und endet bei 24 Stunden`() {
        val anzeige = Anzeige(stand = schlaeft)
        val beginn = schlaeft.laufender!!.beginn

        assertEquals(70, anzeige.schlafMinuten(beginn.plusSeconds(70 * 60)))
        assertFalse(anzeige.ueberfaellig(beginn.plusSeconds(24 * 3600)))
        assertTrue(anzeige.ueberfaellig(beginn.plusSeconds(24 * 3600 + 60)))
        assertEquals(1440, anzeige.schlafMinuten(beginn.plusSeconds(30 * 3600)))
        assertNull(anzeige.wachMinuten(Instant.parse("2026-12-02T20:00:00Z")))
        assertEquals(
            125,
            Anzeige(stand = wach).wachMinuten(wach.wachSeit!!.plusSeconds(125 * 60)),
        )
    }
}
