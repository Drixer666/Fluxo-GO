import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/licencia/dominio/licencia.dart';

/// Acceso a las RPC de licencia y caché local de respaldo.
///
/// Fuente de verdad: Supabase (`estado_licencia_app` /
/// `registrar_prueba_gratis`). El caché en SharedPreferences solo permite
/// mostrar el plan cuando el dispositivo está sin red (planes Pro/Negocio
/// offline) y conserva un sello del reloj del dispositivo para detectar
/// retrocesos bruscos (intento de congelar la prueba cambiando la hora).
class LicenciaService {
  LicenciaService({SupabaseClient? cliente}) : _cliente = cliente;

  final SupabaseClient? _cliente;

  static const String _kCache = 'licencia_cache_v1';
  static const String _kDevMs = 'licencia_dev_ms_v1';

  /// Margen de retroceso tolerado (24 h): cambios manuales de zona/hora
  /// legítimos no deben disparar la alarma; un reloj congelado/atrasado
  /// varios días sí.
  static const int _margenRetrocesoMs = 24 * 60 * 60 * 1000;

  SupabaseClient? get _sb {
    if (_cliente != null) return _cliente;
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Estado actual desde el servidor. null si el usuario no tiene fila
  /// de licencia (aún no se registró la prueba).
  Future<Licencia?> consultar() async {
    final sb = _sb;
    if (sb == null) return null;
    final data = await sb.rpc('estado_licencia_app');
    final fila = _primeraFila(data);
    if (fila == null) return null;
    final licencia = Licencia.fromJson(fila);
    await _guardarCache(fila);
    return licencia;
  }

  /// Crea la prueba gratuita única (3 días, acceso completo) para el
  /// usuario autenticado. La RPC hace `on conflict do nothing`: si ya
  /// tenía licencia, devuelve la existente sin extenderla.
  Future<Licencia?> registrarPrueba({
    required String negocio,
    String? telefono,
  }) async {
    final sb = _sb;
    if (sb == null) return null;
    final data = await sb.rpc(
      'registrar_prueba_gratis',
      params: {
        'p_negocio': negocio,
        'p_telefono': (telefono == null || telefono.trim().isEmpty)
            ? null
            : telefono.trim(),
      },
    );
    final fila = _primeraFila(data);
    if (fila == null) return null;
    final licencia = Licencia.fromJson(fila);
    await _guardarCache(fila);
    return licencia;
  }

  /// Caché de la última licencia conocida, aplicando detección de
  /// retroceso del reloj del dispositivo.
  Future<Licencia?> leerCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCache);
      if (raw == null || raw.isEmpty) return null;
      final mapa = jsonDecode(raw);
      if (mapa is! Map<String, dynamic>) return null;
      var licencia = Licencia.fromJson(mapa);

      final ultimoDev = prefs.getInt(_kDevMs);
      final ahora = DateTime.now().millisecondsSinceEpoch;
      final retrocedio =
          ultimoDev != null && ahora < ultimoDev - _margenRetrocesoMs;
      if (retrocedio) {
        // Reloj manipulado: no se confía en la vigencia local. La app
        // seguirá pidiendo verificación con el servidor al haber red.
        licencia = licencia.copiarCon(relojSospechoso: true, activa: false);
      }
      return licencia;
    } catch (e) {
      debugPrint('LicenciaService.leerCache: $e');
      return null;
    }
  }

  Future<void> limpiarCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kCache);
      await prefs.remove(_kDevMs);
    } catch (_) {}
  }

  Future<void> _guardarCache(Map<String, dynamic> fila) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCache, jsonEncode(fila));
      await prefs.setInt(_kDevMs, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('LicenciaService._guardarCache: $e');
    }
  }

  Map<String, dynamic>? _primeraFila(dynamic data) {
    if (data is List && data.isNotEmpty && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }
}
