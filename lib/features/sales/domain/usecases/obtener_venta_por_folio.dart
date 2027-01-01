import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/venta.dart';
import '../repositories/venta_repository.dart';

/// Caso de uso: obtener una venta completa por su folio.
///
/// Retorna la entidad [Venta] con sus ítems y pagos detallados, o `null` si
/// no existe. Consulta ligera de lectura; no modifica datos.
///
/// Validaciones de dominio (sin Flutter ni Drift):
/// - `folio` no puede estar vacío ni solo espacios (se usa folio.trim()).
/// - El folio se normaliza (trim) antes de delegar al repositorio.
class ObtenerVentaPorFolio {
  final VentaRepository _repository;

  ObtenerVentaPorFolio(this._repository);

  /// Ejecuta la consulta por folio.
  ///
  /// Lanza [ValidationException] si el folio está vacío o solo contiene espacios.
  /// Lanza [DatabaseException] si la consulta falla.
  Future<Venta?> call(String folio) async {
    final folioNormalizado = folio.trim();
    if (folioNormalizado.isEmpty) {
      throw ValidationException('El folio de la venta es obligatorio');
    }

    return _repository.obtenerVentaPorFolio(folioNormalizado);
  }
}
