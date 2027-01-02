package com.fluxogo.app

import android.content.Context
import org.json.JSONArray

/**
 * Bus mínimo entre [PagoListenerService] y MainActivity/Flutter.
 *
 * - El servicio persiste cada notificación interpretada como JSON en
 *   SharedPreferences (cola nativa) aunque Flutter/la app no estén vivos.
 * - Si el EventChannel de Dart está escuchando, se reenvía en vivo por [sink].
 * - Dart drena la cola con el método `drenar` al arrancar y deja el
 *   des-duplicado definitivo del lado de Dart (hash por minuto+monto+código).
 */
object PagoBus {
    private const val PREFS = "fluxo_pagos_queue"
    private const val KEY_EVENTOS = "eventos_json"
    private const val MAX_COLA = 200

    private val eventos = ArrayList<String>()

    @Volatile
    private var sink: ((String) -> Unit)? = null

    fun setSink(s: ((String) -> Unit)?) {
        sink = s
    }

    @Synchronized
    fun cargar(context: Context) {
        try {
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_EVENTOS, null) ?: return
            val arr = JSONArray(raw)
            eventos.clear()
            for (i in 0 until arr.length()) eventos.add(arr.getString(i))
        } catch (_: Exception) {
            // Cola corrupta: se empieza vacía; no afecta al resto de la app.
        }
    }

    @Synchronized
    fun emit(context: Context, json: String) {
        eventos.add(json)
        while (eventos.size > MAX_COLA) eventos.removeAt(0)
        persist(context)
        try {
            sink?.invoke(json)
        } catch (_: Exception) {
            // El canal de Flutter puede no estar listo; queda en la cola.
        }
    }

    @Synchronized
    fun drenar(context: Context): List<String> {
        val copia = ArrayList(eventos)
        eventos.clear()
        persist(context)
        return copia
    }

    @Synchronized
    private fun persist(context: Context) {
        try {
            val arr = JSONArray()
            eventos.forEach { arr.put(it) }
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_EVENTOS, arr.toString())
                .apply()
        } catch (_: Exception) {
            // Sin almacenamiento: la cola en memoria sigue funcionando.
        }
    }
}
