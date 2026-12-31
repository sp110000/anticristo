package net.historiasclinicas.lili

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity: FlutterActivity() {
    private var compartir: Compartir? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "lili/vista", VistaFactory(flutterEngine.dartExecutor.binaryMessenger))
        Boveda(flutterEngine.dartExecutor.binaryMessenger)
        Trabajo(this, flutterEngine.dartExecutor.binaryMessenger)
        compartir = Compartir(this, flutterEngine.dartExecutor.binaryMessenger)
            .also { it.recibir(intent) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        compartir?.recibir(intent)
    }

    // «Atrás» cierra la actividad y con ella el motor de Flutter: con una tarea en
    // curso se aparta la app en vez de cerrarla.
    override fun popSystemNavigator(): Boolean =
        TrabajoService.texto != null && moveTaskToBack(true)

    // Sin motor no hay tarea: que no quede el aviso colgado.
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        TrabajoService.terminar(applicationContext)
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
