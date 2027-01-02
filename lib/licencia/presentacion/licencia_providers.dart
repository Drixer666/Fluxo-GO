import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/licencia/datos/licencia_service.dart';
import 'package:fluxo_go/licencia/dominio/licencia.dart';
import 'package:fluxo_go/licencia/dominio/licencia_guard.dart';

final licenciaServiceProvider = Provider<LicenciaService>((ref) {
  return LicenciaService();
});

class LicenciaEstado {
  const LicenciaEstado({
    this.licencia,
    this.cargando = false,
    this.intentado = false,
    this.error,
  });

  final Licencia? licencia;
  final bool cargando;

  /// true cuando ya se intentó registrar/consultar al menos una vez.
  final bool intentado;
  final String? error;

  bool get activa => licencia?.activa ?? false;

  /// Modo solo lectura real: licencia cargada y vencida, o reloj
  /// manipulado. Sin licencia cargada todavía NO se bloquea (arranque).
  bool get soloLectura {
    final l = licencia;
    if (l == null) return false;
    return !l.activa || l.relojSospechoso;
  }

  /// Texto corto para el banner fijo.
  String get motivoLectura {
    final l = licencia;
    if (l == null) return '';
    if (l.relojSospechoso) {
      return 'Revisa la fecha y hora del celular y conéctate a internet.';
    }
    if (!l.activa) {
      return 'Tu licencia venció. Renueva para seguir registrando ventas y cambios.';
    }
    return '';
  }
}

class LicenciaNotifier extends StateNotifier<LicenciaEstado> {
  LicenciaNotifier(this._service) : super(const LicenciaEstado());

  final LicenciaService _service;
  bool _enVuelo = false;

  /// Puente Riverpod → guard singleton que leen los repositorios.
  @override
  set state(LicenciaEstado value) {
    super.state = value;
    LicenciaGuard.instance.actualizar(
      soloLectura: value.soloLectura,
      motivo: value.motivoLectura,
    );
  }

  /// Se llama al pasar la sesión a autenticado (login OTP exitoso o sesión
  /// persistida): consulta la licencia y, si no existe, registra la prueba
  /// gratuita única de 3 días. NUNCA lanza hacia la UI: ante fallo de red
  /// usa el caché local y conserva el login.
  Future<void> alAutenticarse({
    required String negocio,
    String? telefono,
  }) async {
    if (_enVuelo) return;
    _enVuelo = true;
    state = const LicenciaEstado(cargando: true);
    try {
      var licencia = await _service.consultar();
      licencia ??= await _service.registrarPrueba(
        negocio: negocio,
        telefono: telefono,
      );
      licencia ??= await _service.leerCache();
      state = LicenciaEstado(licencia: licencia, intentado: true);
    } catch (e) {
      final cache = await _service.leerCache();
      state = LicenciaEstado(licencia: cache, intentado: true, error: '$e');
    } finally {
      _enVuelo = false;
    }
  }

  /// Re-consulta con el servidor (botón reintentar / reanudar app).
  Future<void> refrescar() async {
    final actual = state.licencia;
    state = LicenciaEstado(licencia: actual, cargando: true, intentado: true);
    try {
      final licencia = await _service.consultar();
      state = LicenciaEstado(licencia: licencia ?? actual, intentado: true);
    } catch (e) {
      state = LicenciaEstado(
        licencia: actual,
        cargando: false,
        intentado: true,
        error: '$e',
      );
    }
  }

  void limpiar() {
    state = const LicenciaEstado();
  }
}

final licenciaProvider =
    StateNotifierProvider<LicenciaNotifier, LicenciaEstado>((ref) {
      return LicenciaNotifier(ref.watch(licenciaServiceProvider));
    });
