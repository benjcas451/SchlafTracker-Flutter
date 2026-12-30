package org.dwarftsch.schlaf.uhr

import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.TaskCompletionSource
import com.google.android.gms.wearable.WearableListenerService

/**
 * Nimmt Anfragen der Wear-OS-App entgegen (`MessageClient.sendRequest`) und
 * antwortet mit dem, was der Dart-Teil der App dazu sagt ([UhrZentrale]).
 *
 * Android startet den Dienst auch, wenn die App nicht läuft. Protokoll:
 * `lib/uhr/uhr_bruecke.dart`.
 */
class UhrAnfrageDienst : WearableListenerService() {

    override fun onRequest(nodeId: String, path: String, data: ByteArray): Task<ByteArray>? {
        if (path != ANFRAGE_PFAD) return null
        val antwort = TaskCompletionSource<ByteArray>()
        UhrZentrale.anfrage(applicationContext, String(data, Charsets.UTF_8)) { text ->
            antwort.trySetResult(text.toByteArray(Charsets.UTF_8))
        }
        return antwort.task
    }

    private companion object {
        /** Muss zu `DatenschichtFunk.ANFRAGE_PFAD` im Modul :wear passen. */
        const val ANFRAGE_PFAD = "/schlaf/anfrage"
    }
}
