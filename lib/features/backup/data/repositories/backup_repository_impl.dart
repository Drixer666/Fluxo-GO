import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/backup/data/datasources/backup_local_datasource.dart';
import 'package:fluxo_go/features/backup/domain/entities/backup_info.dart';
import 'package:fluxo_go/features/backup/domain/repositories/backup_repository.dart';

/// Implementación de [BackupRepository] sobre [BackupLocalDatasource].
class BackupRepositoryImpl implements BackupRepository {
  final BackupLocalDatasource _datasource;

  BackupRepositoryImpl(this._datasource);

  @override
  Future<BackupInfo> exportar({required String directorioDestino}) async {
    try {
      return await _datasource.exportar(
        directorioDestino: directorioDestino,
      );
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error exportando backup: $e', s);
    }
  }

  @override
  Future<BackupInfo> restaurar({required String rutaZip}) async {
    try {
      return await _datasource.restaurar(rutaZip: rutaZip);
    } on DatabaseException {
      rethrow;
    } on ValidationException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error restaurando backup: $e', s);
    }
  }

  @override
  Future<List<BackupInfo>> listar() async {
    try {
      return await _datasource.listar();
    } on DatabaseException {
      rethrow;
    } catch (e, s) {
      throw DatabaseException('Error listando backups: $e', s);
    }
  }
}
