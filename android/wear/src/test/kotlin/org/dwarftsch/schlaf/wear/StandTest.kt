package org.dwarftsch.schlaf.wear

import java.time.Instant
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Erfundene Antworten in der Form, in der Server und Handy-App sie liefern. */
object Beispiele {
    const val WACH = """
        {"laeuft": false, "eintrag": null, "wach_seit": "2026-12-02T14:05:00+01:00",
         "heute": {"minuten": 580, "tag_minuten": 125, "schlaefchen": 2}}"""

    const val SCHLAEFT = """
        {"laeuft": true,
         "eintrag": {"id": 12, "beginn": "2026-12-02T20:14:00+01:00", "ende": null,
                     "laeuft": true, "ueberfaellig": false, "dauer_minuten": 70, "art": "nacht",
                     "unterbr_stillen": 2, "unterbr_windel": 1, "unterbr_sonstiges": 0,
                     "unterbrechungen": 3, "notiz": null},
         "wach_seit": null,
         "heute": {"minuten": 70, "tag_minuten": 0, "schlaefchen": 0}}"""

    const val LEER = """
        {"laeuft": false, "eintrag": null, "wach_seit": null,
         "heute": {"minuten": 0, "tag_minuten": 0, "schlaefchen": 0}}"""

    fun eintrag(id: Int, beginn: String, ende: String?, dauer: Int): String = JSONObject()
        .put("id", id)
        .put("beginn", beginn)
        .put("ende", ende ?: JSONObject.NULL)
        .put("dauer_minuten", dauer)
        .toString()

    fun stand(text: String): Stand = Stand.ausJson(JSONObject(text))
}

class StandTest {

    @Test
    fun `wach mit Summe von heute`() {
        val stand = Beispiele.stand(Beispiele.WACH)
        assertNull(stand.laufender)
        assertEquals(Instant.parse("2026-12-02T13:05:00Z"), stand.wachSeit)
        assertEquals(Heute(580, 125, 2), stand.heute)
    }

    @Test
    fun `laufender Schlaf mit seinen Zählern`() {
        val schlaf = Beispiele.stand(Beispiele.SCHLAEFT).laufender!!
        assertEquals(12, schlaf.id)
        assertEquals(Instant.parse("2026-12-02T19:14:00Z"), schlaf.beginn)
        assertNull(schlaf.ende)
        assertFalse(schlaf.ueberfaellig)
        assertEquals(2, schlaf.zaehler(Grund.STILLEN))
        assertEquals(1, schlaf.zaehler(Grund.WINDEL))
        assertEquals(0, schlaf.zaehler(Grund.SONSTIGES))
    }

    @Test
    fun `noch kein Eintrag`() {
        val stand = Beispiele.stand(Beispiele.LEER)
        assertNull(stand.laufender)
        assertNull(stand.wachSeit)
        assertEquals(Heute.LEER, stand.heute)
    }

    @Test
    fun `Zeiten in UTC mit Z werden genauso gelesen`() {
        val schlaf = Schlaf.ausJson(JSONObject(Beispiele.eintrag(3, "2026-12-01T19:05:00Z", null, 0)))!!
        assertEquals(Instant.parse("2026-12-01T19:05:00Z"), schlaf.beginn)
    }

    @Test
    fun `ohne id oder Beginn gibt es keinen Eintrag`() {
        assertNull(Schlaf.ausJson(null))
        assertNull(Schlaf.ausJson(JSONObject("""{"beginn": "2026-12-01T19:05:00Z"}""")))
        assertNull(Schlaf.ausJson(JSONObject("""{"id": 1, "beginn": "gestern"}""")))
    }

    @Test
    fun `Rückgängig nach dem Start gilt, solange dieser Schlaf läuft`() {
        val tipp = Rueckgaengig(Rueckgaengig.Art.START, 12)
        assertTrue(tipp.passtZu(Beispiele.stand(Beispiele.SCHLAEFT)))
        assertFalse(Rueckgaengig(Rueckgaengig.Art.START, 11).passtZu(Beispiele.stand(Beispiele.SCHLAEFT)))
        assertFalse(tipp.passtZu(Beispiele.stand(Beispiele.WACH)))
        assertFalse(tipp.passtZu(null))
    }

    @Test
    fun `Rückgängig nach dem Aufwachen gilt, solange es das letzte Ende ist`() {
        val ende = Instant.parse("2026-12-02T13:05:00Z")
        val tipp = Rueckgaengig(Rueckgaengig.Art.STOP, 12, ende)
        assertTrue(tipp.passtZu(Beispiele.stand(Beispiele.WACH)))
        // Ein anderes Gerät hat inzwischen einen neuen Schlaf begonnen.
        assertFalse(tipp.passtZu(Beispiele.stand(Beispiele.SCHLAEFT)))
        // Oder der Schlaf endete anders als von der Uhr getippt.
        assertFalse(tipp.copy(ende = ende.plusSeconds(60)).passtZu(Beispiele.stand(Beispiele.WACH)))
    }
}
