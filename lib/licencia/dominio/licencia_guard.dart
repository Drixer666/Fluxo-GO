/// Modo de solo lectura por licencia vencida / manipulación de reloj.
///
/// El estado lo publica `LicenciaNotifier` (capa de presentación) y este
/// guard lo expone como singleton síncrono para la **capa de datos**:
/// los repositorios no tienen `Ref` de Riverpod y deben poder frenar una
/// escritura en SQLite antes de ejecutarla (instrucciones §4).
///
/// Regla de negocio: cuando la licencia está vencida (o el reloj del
/// celular fue atrasado), la app sigue permitiendo leer, exportar y
/// respaldar, pero **no** registrar ventas/cobros, editar productos o
/// stock, mover caja ni crear fiados/abonos.
class LicenciaVencidaException implements Exception {
  final String mensaje;

  const LicenciaVencidaException([
    this.mensaje =
        'Tu licencia venció. Renueva para seguir registrando ventas y cambios.',
  ]);

  @override
  String toString() => mensaje;
}

class LicenciaGuard {
  LicenciaGuard._();

  static final LicenciaGuard instance = LicenciaGuard._();

  bool _soloLectura = false;
  String _motivo = '';

  bool get soloLectura => _soloLectura;
  String get motivo => _motivo;

  /// Lo invoca únicamente el puente con Riverpod cuando cambia el estado
  /// de la licencia.
  void actualizar({required bool soloLectura, String motivo = ''}) {
    _soloLectura = soloLectura;
    _motivo = motivo;
  }

  /// Guardia que se coloca al inicio de los métodos de escritura de los
  /// repositorios. Lanza [LicenciaVencidaException] en modo lectura.
  void verificarEscritura() {
    if (!_soloLectura) return;
    throw _motivo.isEmpty
        ? const LicenciaVencidaException()
        : LicenciaVencidaException(_motivo);
  }
}
