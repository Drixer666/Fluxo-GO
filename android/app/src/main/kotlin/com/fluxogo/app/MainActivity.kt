package com.fluxogo.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val metodosChannel = "fluxo/pagos/metodos"
    private val eventosChannel = "fluxo/pagos/eventos"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PagoBus.cargar(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, metodosChannel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "drenar" -> result.success(PagoBus.drenar(applicationContext))
                        "estado" -> result.success(estadoPermisos())
                        "abrirAccesoNotificaciones" -> {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }
                        "solicitarBateria" -> {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }
                        "abrirDetalleApp" -> {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ERROR", e.message ?: "error nativo", null)
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventosChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    PagoBus.setSink { json ->
                        runOnUiThread { sink?.success(json) }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    PagoBus.setSink(null)
                }
            })
    }

    private fun notificacionesHabilitadas(): Boolean {
        // La constante ENABLED_NOTIFICATION_LISTENERS es @hide en el SDK;
        // se consulta la clave segura directamente (formato ':' por usuario).
        val plano = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        return plano.split(":").any { it.contains(packageName) }
    }

    private fun bateriaIgnorada(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun postNotificacionesPermitido(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this, Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

    private fun estadoPermisos(): Map<String, Boolean> = mapOf(
        "accesoNotificaciones" to notificacionesHabilitadas(),
        "bateriaIgnorada" to bateriaIgnorada(),
        "postNotificaciones" to postNotificacionesPermitido()
    )
}
