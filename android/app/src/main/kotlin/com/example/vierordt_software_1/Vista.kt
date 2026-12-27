package com.example.vierordt_software_1

import android.annotation.SuppressLint
import android.content.Context
import android.net.Uri
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream

/**
 * Vista previa de Intelligence Code. La página llega entera desde Dart y se
 * carga en un origen que no existe (`vista.invalid`): sin red, sin archivos del
 * teléfono, sin cookies y sin ningún objeto de la app a su alcance.
 */
class VistaFactory(private val mensajero: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, id: Int, args: Any?): PlatformView =
        Vista(context, MethodChannel(mensajero, "anticristo/vista/$id"))
}

@SuppressLint("SetJavaScriptEnabled")
private class Vista(context: Context, private val canal: MethodChannel) : PlatformView {
    private val base = "https://vista.invalid/"
    private val web = WebView(context)

    init {
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            blockNetworkLoads = true
            allowFileAccess = false
            allowContentAccess = false
            setGeolocationEnabled(false)
            mediaPlaybackRequiresUserGesture = false
        }
        web.webViewClient = object : WebViewClient() {
            // Todo lo que no sea data: o blob: se responde vacío, sin salir.
            override fun shouldInterceptRequest(v: WebView, r: WebResourceRequest): WebResourceResponse? =
                if (r.isForMainFrame || r.url.scheme == "data" || r.url.scheme == "blob") null
                else WebResourceResponse("text/plain", "utf-8", 404, "Sin red", emptyMap(),
                    ByteArrayInputStream(ByteArray(0)))

            override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean {
                val u: Uri = r.url
                if (u.host == "vista.invalid") {
                    canal.invokeMethod("ir", mapOf("ruta" to (u.path ?: "/").trimStart('/')))
                } else {
                    avisar("warn", "La vista previa no tiene internet: $u")
                }
                return true
            }
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onConsoleMessage(m: ConsoleMessage): Boolean {
                val nivel = when (m.messageLevel()) {
                    ConsoleMessage.MessageLevel.ERROR -> "error"
                    ConsoleMessage.MessageLevel.WARNING -> "warn"
                    else -> "log"
                }
                val origen = m.sourceId() ?: ""
                val donde = if (nivel == "error" && origen.isNotEmpty() && !origen.startsWith("data:") &&
                    !origen.startsWith(base)) "\n  en $origen:${m.lineNumber()}" else ""
                avisar(nivel, m.message() + donde)
                return true
            }
        }
        canal.setMethodCallHandler { l, r ->
            if (l.method == "cargar") {
                web.loadDataWithBaseURL(base, l.arguments as String, "text/html", "utf-8", null)
                r.success(null)
            } else {
                r.notImplemented()
            }
        }
    }

    private fun avisar(nivel: String, texto: String) =
        canal.invokeMethod("consola", mapOf("nivel" to nivel, "texto" to texto.take(20000)))

    override fun getView(): View = web

    override fun dispose() {
        canal.setMethodCallHandler(null)
        web.destroy()
    }
}
