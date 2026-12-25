package com.misapps.calendario

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        Actualizador.alAbrir(this, "danieldiaz06/calendario")
    }

    override fun onStop() {
        super.onStop()
        Actualizador.alSalir(this)
    }
}
