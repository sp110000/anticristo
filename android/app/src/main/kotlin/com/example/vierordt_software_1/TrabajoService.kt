package com.example.vierordt_software_1

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Mantiene viva la app mientras el modelo trabaja o se descarga: sin esto,
 * Android congela o cierra la app al salir de ella y la tarea se pierde. No
 * ejecuta nada por su cuenta: la tarea sigue en Dart.
 *
 * Todo ocurre en el hilo principal, así que no hay carreras entre empezar y
 * terminar.
 */
class TrabajoService : Service() {
    private var cerrojo: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android exige mostrar el aviso aunque ya haya que parar.
        val aviso = aviso(this, texto ?: "Terminando…", fijo = true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(AVISO, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(AVISO, aviso)
        }
        enMarcha = true
        if (texto == null) {
            stopSelf()
        } else if (cerrojo == null) {
            // Con la pantalla apagada la CPU se dormiría a mitad de la tarea. El
            // límite evita gastar batería si algo se queda colgado.
            cerrojo = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "anticristo:trabajo")
                .apply { acquire(LIMITE_MS) }
        }
        // Si el sistema cierra la app no hay tarea que retomar aquí: se reanuda
        // desde la propia app.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        enMarcha = false
        cerrojo?.takeIf { it.isHeld }?.release()
        cerrojo = null
        super.onDestroy()
    }

    companion object {
        private const val AVISO = 1
        private const val AVISO_FIN = 2
        private const val CANAL = "trabajo"
        private const val CANAL_FIN = "terminado"
        private const val LIMITE_MS = 6L * 60 * 60 * 1000

        /** Lo que se está haciendo; `null` si no hay nada. */
        var texto: String? = null
            private set
        private var enMarcha = false

        fun empezar(c: Context, que: String) {
            texto = que
            gestor(c).cancel(AVISO_FIN)
            val i = Intent(c, TrabajoService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) c.startForegroundService(i)
            else c.startService(i)
        }

        fun terminar(c: Context, fin: String? = null) {
            texto = null
            // Si aún no ha arrancado, se para solo en onStartCommand: pararlo antes
            // de mostrar el aviso cierra la app.
            if (enMarcha) c.stopService(Intent(c, TrabajoService::class.java))
            if (fin != null) gestor(c).notify(AVISO_FIN, aviso(c, fin, fijo = false))
        }

        private fun gestor(c: Context) =
            c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        private fun aviso(c: Context, que: String, fijo: Boolean): Notification {
            val canal = if (fijo) CANAL else CANAL_FIN
            val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                gestor(c).createNotificationChannel(
                    if (fijo) NotificationChannel(canal, "Trabajo en curso",
                        NotificationManager.IMPORTANCE_LOW)
                    else NotificationChannel(canal, "Trabajo terminado",
                        NotificationManager.IMPORTANCE_DEFAULT))
                Notification.Builder(c, canal)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(c)
            }
            val abrir = PendingIntent.getActivity(c, 0,
                Intent(c, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE)
            return b.setSmallIcon(R.drawable.ic_trabajo)
                .setContentTitle("Intelligence")
                .setContentText(que)
                .setContentIntent(abrir)
                .setOngoing(fijo)
                .setAutoCancel(!fijo)
                .build()
        }
    }
}

/** Lado nativo de `TrabajoEnCurso` (Dart). */
class Trabajo(private val actividad: Activity, mensajero: BinaryMessenger) {
    init {
        MethodChannel(mensajero, "anticristo/trabajo").setMethodCallHandler { c, r ->
            when (c.method) {
                "empezar" -> try {
                    if (c.argument<Boolean>("pedir") == true) pedirAvisos()
                    TrabajoService.empezar(actividad.applicationContext,
                        c.argument<String>("texto")!!)
                    r.success(null)
                } catch (e: IllegalStateException) {
                    // Android no deja empezar con la app ya en segundo plano.
                    r.error("segundo_plano", e.message, null)
                }
                "terminar" -> {
                    TrabajoService.terminar(actividad.applicationContext,
                        c.argument<String>("fin"))
                    r.success(null)
                }
                else -> r.notImplemented()
            }
        }
    }

    /** Sin este permiso la tarea sigue igual, pero no se ve el aviso. */
    private fun pedirAvisos() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val p = Manifest.permission.POST_NOTIFICATIONS
        val yaPedido = actividad.getPreferences(Context.MODE_PRIVATE)
        if (actividad.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED ||
            yaPedido.getBoolean("avisos_pedidos", false)) return
        yaPedido.edit().putBoolean("avisos_pedidos", true).apply()
        actividad.requestPermissions(arrayOf(p), 1)
    }
}
