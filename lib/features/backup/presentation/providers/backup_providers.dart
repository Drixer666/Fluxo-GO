import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/database/app_database.dart' show flujoDatabaseFile;
import 'package:fluxo_go/features/backup/data/datasources/backup_local_datasource.dart';
import 'package:fluxo_go/features/backup/data/repositories/backup_repository_impl.dart';
import 'package:fluxo_go/features/backup/domain/entities/backup_info.dart';
import 'package:fluxo_go/features/backup/domain/repositories/backup_repository.dart';
import 'package:fluxo_go/features/backup/domain/usecases/exportar_backup.dart';
import 'package:fluxo_go/features/backup/domain/usecases/restaurar_backup.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Datasource de backup sobre la única base de datos de la app.
final backupDatasourceProvider = Provider<BackupLocalDatasource>((ref) {
  return BackupLocalDatasource(
    database: ref.watch(appDatabaseProvider),
    dbFileProvider: flujoDatabaseFile,
  );
});

/// Repositorio de backup (implementación data).
final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepositoryImpl(ref.watch(backupDatasourceProvider));
});

/// Caso de uso: exportar backup ZIP.
final exportarBackupProvider = Provider<ExportarBackup>((ref) {
  return ExportarBackup(ref.watch(backupRepositoryProvider));
});

/// Caso de uso: restaurar backup ZIP.
final restaurarBackupProvider = Provider<RestaurarBackup>((ref) {
  return RestaurarBackup(ref.watch(backupRepositoryProvider));
});

/// Historial de backups exportados desde esta base.
final backupsProvider = FutureProvider<List<BackupInfo>>((ref) {
  return ref.watch(backupRepositoryProvider).listar();
});
