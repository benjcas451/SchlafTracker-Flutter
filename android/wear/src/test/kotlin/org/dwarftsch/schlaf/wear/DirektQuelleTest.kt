package org.dwarftsch.schlaf.wear

import java.time.Instant
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

/** Nachgestellter Server: beantwortet die Aufrufe der Reihe nach. */
class FakeHttp(vararg antworten: HttpAntwort) : Http {
    private val antworten = ArrayDeque(antworten.toList())
    val aufrufe = mutableListOf<String>()
    val koerper = mutableListOf<JSONObject?>()

    override fun senden(methode: String, adresse: String, koerper: String?): HttpAntwort {
        aufrufe += "$methode ${adresse.substringAfter("action=")}"
        this.koerper += koerper?.let(::JSONObject)
        return antworten.removeFirst()
    }
}

class DirektQuelleTest {

    private val adresse = "https://example.org/schlaf-tracker/api.php"

    private fun ok(text: String) = HttpAntwort(200, text)

    private fun geschrieben(eintrag: String) = ok("""{"ok": true, "eintrag": $eintrag}""")

    @Test
    fun `status hängt die Aktion an die Adresse der api php`() {
        val gesehen = mutableListOf<String>()
        val quelle = DirektQuelle(adresse) { _, ziel, _ ->
            gesehen += ziel
            ok(Beispiele.WACH)
        }
        val antwort = quelle.stand()

        assertEquals(listOf("$adresse?action=status"), gesehen)
        assertEquals(Instant.parse("2026-12-02T13:05:00Z"), antwort.stand?.wachSeit)
        assertNull(antwort.rueckgaengig)
    }

    @Test
    fun `Schläft jetzt beginnt, lädt den Stand und merkt sich Rückgängig`() {
        val http = FakeHttp(
            geschrieben(Beispiele.eintrag(12, "2026-12-02T20:14:00+01:00", null, 0)),
            ok(Beispiele.SCHLAEFT),
        )
        val antwort = DirektQuelle(adresse, http).start()

        assertEquals(listOf("POST start", "GET status"), http.aufrufe)
        assertNull(http.koerper.first())
        assertEquals(Rueckgaengig(Rueckgaengig.Art.START, 12), antwort.rueckgaengig)
        assertEquals(12, antwort.stand?.laufender?.id)
    }

    @Test
    fun `Aufgewacht sagt die Dauer und merkt sich das Ende`() {
        val http = FakeHttp(
            geschrieben(Beispiele.eintrag(12, "2026-12-02T12:55:00+01:00", "2026-12-02T14:05:00+01:00", 70)),
            ok(Beispiele.WACH),
        )
        val antwort = DirektQuelle(adresse, http).stop()

        assertEquals(listOf("POST stop", "GET status"), http.aufrufe)
        assertEquals("Aufgewacht nach 1 Std 10 Min", antwort.meldung)
        assertEquals(
            Rueckgaengig(Rueckgaengig.Art.STOP, 12, Instant.parse("2026-12-02T13:05:00Z")),
            antwort.rueckgaengig,
        )
        // Genau dieser Tipp passt zum neuen Stand und lässt sich zurücknehmen.
        assertEquals(true, antwort.rueckgaengig?.passtZu(antwort.stand))
    }

    @Test
    fun `Zähler schickt Grund und Schritt`() {
        val http = FakeHttp(
            geschrieben(Beispiele.eintrag(12, "2026-12-02T20:14:00+01:00", null, 70)),
            ok(Beispiele.SCHLAEFT),
        )
        DirektQuelle(adresse, http).unterbrechung(Grund.STILLEN, 1)

        assertEquals(listOf("POST unterbrechung", "GET status"), http.aufrufe)
        assertEquals("stillen", http.koerper.first()?.getString("grund"))
        assertEquals(1, http.koerper.first()?.getInt("schritt"))
    }

    @Test
    fun `Rückgängig nach dem Start löscht den Eintrag`() {
        val http = FakeHttp(ok("""{"ok": true, "removed": 12}"""), ok(Beispiele.WACH))
        val antwort = DirektQuelle(adresse, http)
            .zuruecknehmen(Rueckgaengig(Rueckgaengig.Art.START, 12))

        assertEquals(listOf("POST delete", "GET status"), http.aufrufe)
        assertEquals(12, http.koerper.first()?.getInt("id"))
        assertEquals("Zurückgenommen", antwort.meldung)
    }

    @Test
    fun `Rückgängig nach dem Aufwachen öffnet den Eintrag wieder`() {
        val http = FakeHttp(
            geschrieben(Beispiele.eintrag(12, "2026-12-02T20:14:00+01:00", null, 70)),
            ok(Beispiele.SCHLAEFT),
        )
        val antwort = DirektQuelle(adresse, http)
            .zuruecknehmen(Rueckgaengig(Rueckgaengig.Art.STOP, 12))

        assertEquals(listOf("POST update", "GET status"), http.aufrufe)
        assertEquals(12, http.koerper.first()?.getInt("id"))
        // "ende": null öffnet den Eintrag; das Feld muss ausdrücklich dastehen.
        assertEquals(true, http.koerper.first()?.has("ende"))
        assertEquals(true, http.koerper.first()?.isNull("ende"))
        assertEquals("Schläft weiter", antwort.meldung)
    }

    @Test
    fun `409 lädt den Stand neu und sagt es, statt nur zu scheitern`() {
        val http = FakeHttp(
            HttpAntwort(409, """{"error": "Es läuft bereits ein Schlaf."}"""),
            ok(Beispiele.SCHLAEFT),
        )
        val antwort = DirektQuelle(adresse, http).start()

        assertEquals(listOf("POST start", "GET status"), http.aufrufe)
        assertEquals("Es läuft bereits ein Schlaf. Der Stand wurde neu geladen.", antwort.meldung)
        assertNull(antwort.rueckgaengig)
        assertEquals(12, antwort.stand?.laufender?.id)
    }

    @Test
    fun `Fehlertext des Servers wird gezeigt`() {
        val fehler = assertThrows(QuelleFehler::class.java) {
            DirektQuelle(adresse, FakeHttp(HttpAntwort(400, """{"error": "Das Ende liegt in der Zukunft."}""")))
                .stop()
        }
        assertEquals("Das Ende liegt in der Zukunft.", fehler.message)
    }

    @Test
    fun `abgelehnte Anmeldung führt zurück zum Handy`() {
        val fehler = assertThrows(QuelleFehler::class.java) {
            DirektQuelle(adresse, FakeHttp(HttpAntwort(401, """{"error": "Unauthorized"}"""))).stand()
        }
        assertEquals(
            "Die Anmeldung wurde abgelehnt (401). Bitte die Verbindung am Handy prüfen und " +
                "auf der Uhr neu übernehmen.",
            fehler.message,
        )
    }

    @Test
    fun `Cloudflare Access am Rand heißt, der Server hat nichts gesehen`() {
        val anmeldung = HttpAntwort(302, "", ziel = "https://team.cloudflareaccess.com/cdn-cgi/access/login")
        assertThrows(NichtErreicht::class.java) {
            DirektQuelle(adresse, FakeHttp(anmeldung)).start()
        }
        val verboten = HttpAntwort(403, "<html>", ueberCloudflare = true)
        assertThrows(NichtErreicht::class.java) {
            DirektQuelle(adresse, FakeHttp(verboten)).start()
        }
        // Ein 403 der Schnittstelle selbst ist dagegen eine Antwort des Servers.
        val vomServer = HttpAntwort(403, """{"error": "Forbidden"}""", ueberCloudflare = true)
        assertThrows(QuelleFehler::class.java) {
            DirektQuelle(adresse, FakeHttp(vomServer)).start()
        }
    }

    @Test
    fun `kein JSON und andere Weiterleitungen sind Fehler`() {
        assertEquals(
            "Die Antwort des Servers war kein JSON.",
            assertThrows(QuelleFehler::class.java) {
                DirektQuelle(adresse, FakeHttp(HttpAntwort(200, "<html>Wartung</html>"))).stand()
            }.message,
        )
        assertEquals(
            "Der Server leitet weiter (301).",
            assertThrows(QuelleFehler::class.java) {
                DirektQuelle(adresse, FakeHttp(HttpAntwort(301, "", ziel = "https://example.org/neu"))).stand()
            }.message,
        )
        assertEquals(
            "Der Server meldet einen Fehler (500).",
            assertThrows(QuelleFehler::class.java) {
                DirektQuelle(adresse, FakeHttp(HttpAntwort(500, ""))).stand()
            }.message,
        )
    }
}
