package org.dwarftsch.schlaf.wear

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Test

class TexteTest {

    @Test
    fun `Dauer im Wortlaut der Handy-App`() {
        assertEquals("0 Min", Texte.dauer(0))
        assertEquals("45 Min", Texte.dauer(45))
        assertEquals("2 Std", Texte.dauer(120))
        assertEquals("9 Std 40 Min", Texte.dauer(580))
        assertEquals("0 Min", Texte.dauer(-5))
    }

    @Test
    fun `Minuten zwischen zwei Zeitpunkten sind nie negativ`() {
        val beginn = Instant.parse("2026-12-02T13:00:00Z")
        assertEquals(70, Texte.minutenZwischen(beginn, Instant.parse("2026-12-02T14:10:59Z")))
        assertEquals(0, Texte.minutenZwischen(beginn, Instant.parse("2026-12-02T12:00:00Z")))
    }

    @Test
    fun `heute nur die Uhrzeit, in Berliner Zeit`() {
        val jetzt = Instant.parse("2026-12-02T14:00:00Z")
        // 13:14 UTC ist im Winter 14:14 in Berlin.
        assertEquals("14:14", Texte.zeitMitTag(Instant.parse("2026-12-02T13:14:00Z"), jetzt))
        // Im Sommer sind es zwei Stunden.
        assertEquals(
            "20:05",
            Texte.zeitMitTag(Instant.parse("2026-07-01T18:05:00Z"), Instant.parse("2026-07-01T19:00:00Z")),
        )
    }

    @Test
    fun `an anderen Tagen mit Wochentag und Datum`() {
        val jetzt = Instant.parse("2026-12-22T07:00:00Z")
        assertEquals(
            "Mo., 21.12., 20:14",
            Texte.zeitMitTag(Instant.parse("2026-12-21T19:14:00Z"), jetzt),
        )
    }

    @Test
    fun `der Tag wechselt um Mitternacht in Berlin, nicht in UTC`() {
        // 23:30 UTC am 1. ist in Berlin schon der 2. Dezember.
        val jetzt = Instant.parse("2026-12-01T23:30:00Z")
        assertEquals("00:10", Texte.zeitMitTag(Instant.parse("2026-12-01T23:10:00Z"), jetzt))
        assertEquals(
            "Di., 01.12., 23:50",
            Texte.zeitMitTag(Instant.parse("2026-12-01T22:50:00Z"), jetzt),
        )
    }
}
