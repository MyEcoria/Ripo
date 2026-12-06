package app.ripo.ripo_eleve

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

/**
 * Activité unique de Ripo. FLAG_SECURE interdit les captures et les enregistrements d'écran
 * (et masque l'aperçu dans les applis récentes) : les questions des jeux ne peuvent pas être
 * photographiées depuis le téléphone pour être envoyées à une IA.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
    }
}
