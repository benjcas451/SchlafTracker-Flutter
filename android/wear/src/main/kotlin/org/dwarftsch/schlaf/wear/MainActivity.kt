package org.dwarftsch.schlaf.wear

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent

class MainActivity : ComponentActivity() {

    private lateinit var modell: UhrModell

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        modell = UhrModell(this, beispiel = bildschirmfotoQuelle(intent))
        setContent { SchlafWearApp(modell, start = bildschirmfotoAnsicht(intent)) }
    }

    /**
     * Beim Öffnen und bei jeder Rückkehr neu laden: Die Uhr merkt sich
     * nichts, und Handy oder ein zweites Gerät können inzwischen getippt haben.
     */
    override fun onResume() {
        super.onResume()
        modell.aktualisieren()
    }

    override fun onDestroy() {
        modell.schliessen()
        super.onDestroy()
    }
}
