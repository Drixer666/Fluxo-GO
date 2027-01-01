import 'package:fluxo_go/core/errors/app_exception.dart';

import '../entities/backup_info.dart';
import '../repositories/backup_repository.dart';

/// Caso de uso: exportar backup completo (ZIP) a un directorio local.
class ExportarBackup {
  final BackupRepository _repository;

  ExportarBackup(this._repository);

  Future<BackupInfo> call({required String directorioDestino}) {
    if (directorioDestino.trim().isEmpty) {
      throw ValidationException('El directorio destino es obligatorio');
    }
    return _repository.exportar(directorioDestino: directorioDestino);
  }
}
