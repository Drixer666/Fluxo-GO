import '../entities/backup_info.dart';

/// Contrato de backup/restore local. Sin Flutter ni Drift.
///
/// El ZIP contiene `fluxo_go.db` + `manifest.json` (metadatos y
/// SHA-256 de la BD). La restauración valida el checksum **antes**
/// de cerrar/tocar la base actual, guarda una copia
/// `.pre_restore` de seguridad y cierra la conexión para reemplazar
/// el archivo; quien llama debe descartar la instancia de DB
/// (invalidar el provider de base de datos) tras restaurar.
abstract class BackupRepository {
  /// Exporta la BD actual a un ZIP en [directorioDestino] y registra
  /// la fila en `backups`. Devuelve la info del backup creado.
  Future<BackupInfo> exportar({required String directorioDestino});

  /// Restaura la BD desde [rutaZip] tras validar integridad.
  ///
  /// Devuelve la info leída del manifiesto (no se persiste: la BD
  /// restaurada reemplaza el historial local). Tras restaurar, la
  /// conexión usada quedó cerrada: hay que reabrir la base.
  Future<BackupInfo> restaurar({required String rutaZip});

  /// Backups registrados en esta BD, del más reciente al más antiguo.
  Future<List<BackupInfo>> listar();
}
