package org.dwarftsch.schlaf.wear

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** Nachgestelltes Handy: merkt sich die Anfragen und antwortet mit [antwort]. */
class FakeFunk(var antwort: String) : HandyFunk {
    val anfragen = mutableListOf<JSONObject>()
    var erreichbar = true

    override fun senden(anfrage: ByteArray): ByteArray {
        if (!erreichbar) throw NichtErreicht(DatenschichtFunk.NICHT_ERREICHBAR)
        anfragen += JSONObject(String(anfrage, Charsets.UTF_8))
        return antwort.toByteArray(Charsets.UTF_8)
    }
}

class HandyQuelleTest {

    private fun ok(status: String, zusatz: String = "") =
        """{"ok": true, "version": 1, "data": {"status": $status, "rueckgaengig": null,
            "wartend": 0, "meldung": null $zusatz}}"""

    @Test
    fun `status fragt ohne Argumente und liest den Stand`() {
        val funk = FakeFunk(ok(Beispiele.WACH))
        val antwort = HandyQuelle(funk).stand()

        assertEquals("status", funk.anfragen.single().getString("action"))
        assertFalse(funk.anfragen.single().has("arguments"))
        assertNotNull(antwort.stand?.wachSeit)
        assertNull(antwort.rueckgaengig)
        assertNull(antwort.meldung)
        assertEquals(0, antwort.wartend)
    }

    @Test
    fun `das Handy führt Buch über Rückgängig, Meldung und wartende Tipps`() {
        val funk = FakeFunk(
            """{"ok": true, "data": {"status": ${Beispiele.SCHLAEFT},
                "rueckgaengig": {"art": "start", "id": -1}, "wartend": 1,
                "meldung": "Schlaf begonnen"}}""",
        )
        val antwort = HandyQuelle(funk).start()

        assertEquals("start", funk.anfragen.single().getString("action"))
        assertEquals(Rueckgaengig(Rueckgaengig.Art.START, -1), antwort.rueckgaengig)
        assertEquals(1, antwort.wartend)
        assertEquals("Schlaf begonnen", antwort.meldung)
    }

    @Test
    fun `Zähler und Rückgängig schicken ihre Argumente`() {
        val funk = FakeFunk(ok(Beispiele.SCHLAEFT))
        val quelle = HandyQuelle(funk)

        quelle.unterbrechung(Grund.WINDEL, -1)
        quelle.zuruecknehmen(Rueckgaengig(Rueckgaengig.Art.STOP, 12))
        quelle.stop()

        assertEquals("unterbrechung", funk.anfragen[0].getString("action"))
        assertEquals("windel", funk.anfragen[0].getJSONObject("arguments").getString("grund"))
        assertEquals(-1, funk.anfragen[0].getJSONObject("arguments").getInt("schritt"))
        assertEquals("rueckgaengig", funk.anfragen[1].getString("action"))
        assertEquals("stop", funk.anfragen[1].getJSONObject("arguments").getString("art"))
        assertEquals(12, funk.anfragen[1].getJSONObject("arguments").getInt("id"))
        assertEquals("stop", funk.anfragen[2].getString("action"))
    }

    @Test
    fun `beim Ausweichen nennt die Uhr dem Handy ihren Server`() {
        val funk = FakeFunk(ok(Beispiele.WACH))
        val quelle = HandyQuelle(funk, server = "https://example.org/schlaf-tracker/api.php")

        quelle.stand()
        quelle.unterbrechung(Grund.STILLEN, 1)

        for (anfrage in funk.anfragen) {
            assertEquals(
                "https://example.org/schlaf-tracker/api.php",
                anfrage.getJSONObject("arguments").getString("server"),
            )
        }
        assertEquals("stillen", funk.anfragen[1].getJSONObject("arguments").getString("grund"))
    }

    @Test
    fun `Fehler des Handys kommt mit dessen Text und dem bekannten Stand`() {
        val funk = FakeFunk(
            """{"ok": false, "error": "Es läuft kein Schlaf.",
                "data": {"status": ${Beispiele.WACH}, "rueckgaengig": null, "wartend": 0, "meldung": null}}""",
        )
        val fehler = assertThrows(QuelleFehler::class.java) {
            HandyQuelle(funk).unterbrechung(Grund.STILLEN, 1)
        }
        assertEquals("Es läuft kein Schlaf.", fehler.message)
        assertNotNull(fehler.antwort?.stand?.wachSeit)
    }

    @Test
    fun `Fehler ohne Stand und unlesbare Antworten`() {
        val ohne = assertThrows(QuelleFehler::class.java) {
            HandyQuelle(FakeFunk("""{"ok": false, "error": "Unauthorized"}""")).stand()
        }
        assertEquals("Unauthorized", ohne.message)
        assertNull(ohne.antwort)

        val unlesbar = assertThrows(QuelleFehler::class.java) {
            HandyQuelle(FakeFunk("<html>")).stand()
        }
        assertEquals("Die Antwort der Handy-App ist nicht lesbar.", unlesbar.message)
    }

    @Test
    fun `ist das Handy nicht erreichbar, wurde nichts geschickt`() {
        val funk = FakeFunk(ok(Beispiele.WACH)).apply { erreichbar = false }
        assertThrows(NichtErreicht::class.java) { HandyQuelle(funk).start() }
        assertTrue(funk.anfragen.isEmpty())
    }

    @Test
    fun `verbindung liefert die rohen Daten zum Übernehmen`() {
        val funk = FakeFunk("""{"ok": true, "data": {"mode": "lokal"}}""")
        assertEquals("lokal", HandyQuelle(funk).verbindung().getString("mode"))
        assertEquals("verbindung", funk.anfragen.single().getString("action"))
    }
}
