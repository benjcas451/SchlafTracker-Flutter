package org.dwarftsch.schlaf.wear

import org.json.JSONObject

/**
 * Transport zur Handy-App: schickt die Anfrage und liefert die rohe Antwort.
 * Wirft [NichtErreicht], wenn das Handy nicht erreichbar ist.
 */
fun interface HandyFunk {
    fun senden(anfrage: ByteArray): ByteArray
}

/**
 * Der Weg über das Handy: Die Handy-App führt die Anfrage auf der dort
 * eingestellten Betriebsart aus (Datenbank auf dem Gerät oder Server) und
 * antwortet mit dem Stand. Gegenstück: `lib/uhr/uhr_bruecke.dart`.
 *
 * Protokoll (JSON, UTF-8):
 *
 *     Anfrage: {"action": "…", "arguments": {…}}
 *     Antwort: {"ok": true, "data": {…}} oder {"ok": false, "error": "…", "data": {…}}
 *
 * [server]: Hat die Uhr eine Verbindung übernommen und weicht nur aus, nennt
 * sie dem Handy deren Adresse. Nutzt das Handy inzwischen eine andere
 * Datenquelle, lehnt es ab, statt den Tipp woanders einzutragen.
 */
class HandyQuelle(
    private val funk: HandyFunk,
    private val server: String? = null,
) : SchlafQuelle {

    override fun stand(): Antwort = antwort(frage("status"))

    override fun start(): Antwort = antwort(frage("start"))

    override fun stop(): Antwort = antwort(frage("stop"))

    override fun unterbrechung(grund: Grund, schritt: Int): Antwort = antwort(
        frage(
            "unterbrechung",
            JSONObject().put("grund", grund.schluessel).put("schritt", schritt),
        ),
    )

    override fun zuruecknehmen(tipp: Rueckgaengig): Antwort = antwort(
        frage(
            "rueckgaengig",
            JSONObject().put("art", tipp.art.schluessel).put("id", tipp.id),
        ),
    )

    /**
     * Die auf dem Handy eingerichtete Verbindung zum Server, zum Übernehmen
     * auf die Uhr (siehe [ServerVerbindung.ausAntwort]).
     */
    fun verbindung(): JSONObject = daten(frage("verbindung"))

    // --- Protokoll -------------------------------------------------------------

    private fun frage(aktion: String, argumente: JSONObject? = null): JSONObject {
        val anfrage = JSONObject().put("action", aktion)
        val mitServer = argumente ?: if (server == null) null else JSONObject()
        if (mitServer != null) {
            if (server != null) mitServer.put("server", server)
            anfrage.put("arguments", mitServer)
        }
        val roh = funk.senden(anfrage.toString().toByteArray(Charsets.UTF_8))
        return runCatching { JSONObject(String(roh, Charsets.UTF_8)) }.getOrNull()
            ?: throw QuelleFehler("Die Antwort der Handy-App ist nicht lesbar.")
    }

    /** Die Daten einer gelungenen Antwort; sonst [QuelleFehler] mit dem Text des Handys. */
    private fun daten(antwort: JSONObject): JSONObject {
        val daten = antwort.optJSONObject("data")
        if (antwort.optBoolean("ok", false)) return daten ?: JSONObject()
        throw QuelleFehler(
            antwort.optString("error").ifBlank { "Die Handy-App meldet einen Fehler." },
            daten?.let(::lesen),
        )
    }

    private fun antwort(antwort: JSONObject): Antwort = lesen(daten(antwort))

    private fun lesen(daten: JSONObject): Antwort {
        val tipp = daten.optJSONObject("rueckgaengig")
        val art = Rueckgaengig.Art.entries.firstOrNull { it.schluessel == tipp?.optString("art") }
        return Antwort(
            stand = daten.optJSONObject("status")?.let(Stand::ausJson),
            // Das Handy führt selbst Buch, was sich zurücknehmen lässt.
            rueckgaengig = if (tipp != null && art != null && tipp.has("id")) {
                Rueckgaengig(art, tipp.optInt("id"))
            } else {
                null
            },
            wartend = daten.optInt("wartend", 0),
            meldung = if (daten.isNull("meldung")) null else daten.optString("meldung").ifBlank { null },
        )
    }
}
