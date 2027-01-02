package com.fluxogo.app

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject

/**
 * Lee ÚNICAMENTE las notificaciones de las apps de pago en whitelist
 * (instrucciones §5.3). El filtrado fino (texto recibido vs enviado,
 * montos, nombre, código, duplicados) ocurre en Dart con los parsers
 * versionados; aquí solo extraemos título/texto visibles y los encolamos.
 *
 * Android puede destruir/recrear este servicio; el sistema vuelve a enlazarlo
 * si el usuario mantiene el permiso de "Acceso a notificaciones".
 */
class PagoListenerService : NotificationListenerService() {

    companion object {
        // Espejo de AppsPago.paquetesVerificados + provisionales.
        // Si se confirma un packageName en dispositivo se actualiza aquí
        // y en lib/.../pago_detectado.dart.
        private val PERMITIDOS = setOf(
            "com.bcp.innovacxion.yapeapp", // Yape (verificado)
            "com.bcp.bank.bcp",           // Banca Móvil BCP (verificado)
            "com.bbva.nxt_peru",          // BBVA Perú (verificado)
            "pe.com.interbank.mobilebanking", // Interbank (provisional)
            "com.scotiabank.peru.app",    // Scotiabank (provisional)
            "pe.com.plin.app"             // Plin (provisional)
        )
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        PagoBus.cargar(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            val n = sbn?.notification ?: return
            val pkg = sbn.packageName ?: return
            if (pkg !in PERMITIDOS) return

            val extras = n.extras
            val titulo = extras?.getCharSequence(Notification.EXTRA_TITLE)
                ?.toString().orEmpty()
            // EXTRA_TEXT suele traer el mensaje completo de Yape; si está
            // vacío (algunas versiones colapsan), se usa el texto grande.
            var texto = extras?.getCharSequence(Notification.EXTRA_TEXT)
                ?.toString().orEmpty()
            if (texto.isBlank()) {
                texto = extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)
                    ?.toString().orEmpty()
            }
            if (texto.isBlank()) return

            val json = JSONObject()
                .put("package", pkg)
                .put("titulo", titulo)
                .put("texto", texto)
                .put("when", sbn.postTime)
                .toString()

            PagoBus.emit(applicationContext, json)
        } catch (_: Exception) {
            // Una notificación malformada nunca debe tumbar el servicio.
        }
    }
}
