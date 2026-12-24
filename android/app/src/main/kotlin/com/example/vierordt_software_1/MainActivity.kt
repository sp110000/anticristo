package com.example.vierordt_software_1

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity: FlutterActivity() {
    private var compartir: Compartir? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "anticristo/vista", VistaFactory(flutterEngine.dartExecutor.binaryMessenger))
        compartir = Compartir(this, flutterEngine.dartExecutor.binaryMessenger)
            .also { it.recibir(intent) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        compartir?.recibir(intent)
    }
}
