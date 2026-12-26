package com.example.vierordt_software_1

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

/**
 * «Compartir con Intelligence»: copia lo recibido a la caché de la app (el permiso
 * sobre el original dura lo que la actividad) y se lo entrega a Dart cuando lo
 * pide. No sale nada del teléfono.
 */
class Compartir(private val actividad: Activity, mensajero: BinaryMessenger) {
    private val canal = MethodChannel(mensajero, "anticristo/compartir")
    private val carpeta = File(actividad.cacheDir, "compartidos")
    private val pendientes = mutableListOf<Map<String, Any>>()
    private val principal = Handler(Looper.getMainLooper())
    private val maximo = 200L * 1024 * 1024

    init {
        // Lo que quedó de otra vez ya está importado o descartado.
        carpeta.deleteRecursively()
        canal.setMethodCallHandler { c, r ->
            when (c.method) {
                "recoger" -> synchronized(pendientes) {
                    r.success(pendientes.toList())
                    pendientes.clear()
                }
                "leer" -> {
                    val f = File(c.arguments as String)
                    if (f.canonicalFile.parentFile != carpeta.canonicalFile) {
                        r.error("ruta", "Fuera de la carpeta de compartidos", null)
                    } else Thread {
                        val b = try { f.readBytes().also { f.delete() } } catch (e: Exception) { null }
                        principal.post {
                            if (b == null) r.error("leer", "No se pudo leer", null) else r.success(b)
                        }
                    }.start()
                }
                else -> r.notImplemented()
            }
        }
    }

    fun recibir(intento: Intent?) {
        if (intento == null) return
        // Al volver desde «recientes», Android repite el mismo intento.
        if (intento.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val uris: List<Uri> = when (intento.action) {
            Intent.ACTION_SEND -> listOfNotNull(uno(intento))
            Intent.ACTION_SEND_MULTIPLE -> varios(intento)
            else -> return
        }
        val texto = if (uris.isEmpty()) intento.getStringExtra(Intent.EXTRA_TEXT) else null
        val asunto = intento.getStringExtra(Intent.EXTRA_SUBJECT)
        intento.action = Intent.ACTION_MAIN
        Thread {
            val nuevos = mutableListOf<Map<String, Any>>()
            for (u in uris.take(50)) copiar(u)?.let { nuevos.add(it) }
            if (!texto.isNullOrBlank()) nuevos.add(guardar(texto, asunto))
            if (nuevos.isEmpty()) return@Thread
            synchronized(pendientes) { pendientes.addAll(nuevos) }
            principal.post { canal.invokeMethod("nuevo", null) }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun uno(i: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else i.getParcelableExtra(Intent.EXTRA_STREAM)

    @Suppress("DEPRECATION")
    private fun varios(i: Intent): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) i.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else i.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)) ?: emptyList()

    private fun copiar(u: Uri): Map<String, Any>? = try {
        // Solo contenidos que otra app ofrece: una ruta file:// podría apuntar
        // a los datos privados de esta misma app.
        if (u.scheme != "content" || u.authority?.startsWith(actividad.packageName) == true) null
        else {
            val destino = nuevo()
            var total = 0L
            actividad.contentResolver.openInputStream(u)!!.use { e ->
                destino.outputStream().use { s ->
                    val b = ByteArray(1 shl 16)
                    while (total <= maximo) {
                        val n = e.read(b)
                        if (n < 0) break
                        s.write(b, 0, n)
                        total += n
                    }
                }
            }
            mapOf("nombre" to nombreDe(u), "bytes" to total, "ruta" to destino.path)
        }
    } catch (e: Exception) { null }

    private fun guardar(texto: String, asunto: String?): Map<String, Any> {
        val f = nuevo()
        f.writeText(texto)
        val t = (asunto ?: texto).lineSequence().first().take(40)
            .replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "Texto compartido" }
        return mapOf("nombre" to "$t.txt", "bytes" to f.length(), "ruta" to f.path)
    }

    private fun nuevo(): File { carpeta.mkdirs(); return File(carpeta, UUID.randomUUID().toString()) }

    private fun nombreDe(u: Uri): String {
        var n: String? = null
        try {
            actividad.contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) n = it.getString(0) }
        } catch (e: Exception) { /* hay proveedores que no lo dan */ }
        val nombre = (n ?: u.lastPathSegment ?: "archivo").substringAfterLast('/')
        if (nombre.contains('.')) return nombre
        val ext = android.webkit.MimeTypeMap.getSingleton()
            .getExtensionFromMimeType(actividad.contentResolver.getType(u))
        return if (ext == null) nombre else "$nombre.$ext"
    }
}
