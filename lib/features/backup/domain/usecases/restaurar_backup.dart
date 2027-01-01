import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/backup_info.dart';
import '../repositories/backup_repository.dart';

/// Caso de uso: restaurar la BD desde un ZIP previamente exportado.
class RestaurarBackup {
  final BackupRepository _repository;

  RestaurarBackup(this._repository);

  Future<BackupInfo> call({required String rutaZip}) {
    if (rutaZip.trim().isEmpty) {
      throw ValidationException('La ruta del ZIP es obligatoria');
    }
    return _repository.restaurar(rutaZip: rutaZip);
  }
}
