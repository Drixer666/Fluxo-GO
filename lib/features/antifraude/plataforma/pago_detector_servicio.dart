import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fluxo_go/features/antifraude/dominio/pago_detectado.dart';
import 'package:fluxo_go/features/antifraude/parsers/parser_notificacion.dart';
import 'package:fluxo_go/features/voice/pago_voz_service.dart';

/// Puente único entre el `NotificationListenerService` nativo (Kotlin) y
/// los parsers/voz/cola de Dart.
///
/// - Escucha el `EventChannel` en vivo.
/// - Drena la cola nativa de eventos ocurridos con la app cerrada.
/// - Aplica el parser versionado y el hash de idempotencia (§5.5).
/// - Persiste las huellas para no duplicar al reiniciar.
/// - Encola el aviso de voz y expone [pagos] para la bandeja / cierre de venta.
class PagoDetectorServicio {
  PagoDetectorServicio._();
  static final PagoDetectorServicio instance = PagoDetectorServicio._();

  static const _kMetodos = 'fluxo/pagos/metodos';
  static const _kEventos = 'fluxo/pagos/eventos';
  static const _kHuellas = 'pagos_huellas_v1';
  static const _kActivo = 'antifraude_activo_v1';

  final MethodChannel _metodos = const MethodChannel(_kMetodos);
  final EventChannel _eventos = const EventChannel(_kEventos);
  final StreamController<PagoDetectado> _controlador =
      StreamController<PagoDetectado>.broadcast();

  final Set<String> _huellas = <String>{};
  bool _iniciado = false;
  bool activo = true;

  /// Pagos nuevos detectados en esta sesión (para la UI).
  Stream<PagoDetectado> get pagos => _controlador.stream;

  Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      activo = prefs.getBool(_kActivo) ?? true;
      _huellas.addAll(prefs.getStringList(_kHuellas) ?? const <String>[]);

      // Eventos acumulados por el servicio nativo mientras Dart no estaba vivo.
      final previos =
          await _metodos.invokeListMethod<String>('drenar') ?? const <String>[];
      for (final raw in previos) {
        _procesar(raw, anunciarVoz: false);
      }

      _eventos.receiveBroadcastStream().listen(
        (dynamic e) => _procesar('$e', anunciarVoz: true),
        onError: (Object e) => debugPrint('PagoDetector event: $e'),
      );
    } catch (e) {
      // En plataforma no-Android o sin canal (tests/web): el detector queda
      // inactivo pero no rompe el arranque de la app.
      debugPrint('PagoDetectorServicio.iniciar: $e');
    }
  }

  Future<void> setActivo(bool valor) async {
    activo = valor;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kActivo, valor);
    } catch (_) {}
  }

  void _procesar(String raw, {required bool anunciarVoz}) {
    if (!activo) return;
    try {
      final o = jsonDecode(raw) as Map<String, dynamic>;
      final pkg = '${o['package'] ?? ''}';
      final titulo = o['titulo']?.toString();
      final texto = '${o['texto'] ?? ''}';
      final ms = (o['when'] as num?)?.toInt();
      final t = ms != null
          ? DateTime.fromMillisecondsSinceEpoch(ms)
          : DateTime.now();

      final pago = ParserNotificacionPago.parsear(
        packageName: pkg,
        titulo: titulo,
        texto: texto,
        postTime: t,
      );
      if (pago == null) return;

      final entrada = PagoHuella.entrada(
        paqueteApp: pkg,
        monto: pago.monto,
        codigo: pago.codigoSeguridad,
        postTime: t,
      );
      final huella = sha256.convert(utf8.encode(entrada)).toString();
      if (!_huellas.add(huella)) return; // notificación duplicada
      unawaited(_persistirHuellas());

      final conHuella = pago.copiarConHuella(huella);
      if (anunciarVoz) {
        unawaited(
          PagoVozService.instance.anunciarPago(
            origen: pago.origen,
            nombre: pago.nombreRemitente,
            monto: pago.monto,
          ),
        );
      }
      if (!_controlador.isClosed) _controlador.add(conHuella);
    } catch (e) {
      debugPrint('PagoDetectorServicio._procesar: $e');
    }
  }

  Future<void> _persistirHuellas() async {
    try {
      final p = await SharedPreferences.getInstance();
      final lista = _huellas.toList();
      if (lista.length > 500) {
        lista.removeRange(0, lista.length - 500);
      }
      await p.setStringList(_kHuellas, lista);
    } catch (_) {}
  }

  // ----- Permisos nativos -----

  Future<Map<String, bool>> estadoPermisos() async {
    try {
      final r = await _metodos.invokeMethod<Map<dynamic, dynamic>>('estado');
      if (r == null) return const {};
      return r.map((k, v) => MapEntry('$k', v == true));
    } catch (_) {
      return const {};
    }
  }

  Future<void> abrirAccesoNotificaciones() =>
      _metodos.invokeMethod<void>('abrirAccesoNotificaciones');

  Future<void> solicitarIgnorarBateria() =>
      _metodos.invokeMethod<void>('solicitarBateria');

  Future<void> abrirDetalleApp() =>
      _metodos.invokeMethod<void>('abrirDetalleApp');
}
