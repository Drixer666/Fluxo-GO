import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/backup/domain/entities/backup_info.dart';
import 'package:path/path.dart' as p;

/// Implementación local (ZIP + SHA-256) de backup/restore de la BD.
class BackupLocalDatasource {
  final db.AppDatabase _database;
  final Future<File> Function() _dbFileProvider;

  BackupLocalDatasource({
    required db.AppDatabase database,
    required Future<File> Function() dbFileProvider,
  })  : _database = database,
        _dbFileProvider = dbFileProvider;

  static const String _dbEntry = 'fluxo_go.db';
  static const String _manifestEntry = 'manifest.json';

  Future<BackupInfo> exportar({required String directorioDestino}) async {
    final destino = Directory(directorioDestino);
    await destino.create(recursive: true);

    final dbFile = await _dbFileProvider();
    if (!await dbFile.exists()) {
      throw DatabaseException(
        'No existe la base de datos actual: ${dbFile.path}',
      );
    }

    // Vuelca el WAL al archivo principal para copiar una foto consistente.
    try {
      await _database.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // Sin WAL abierto el checkpoint no aplica; la copia sigue siendo válida.
    }

    final dbBytes = await dbFile.readAsBytes();
    final checksum = sha256.convert(dbBytes).toString();
    final ahora = DateTime.now();

    final manifest = utf8.encode(
      jsonEncode({
        'app': 'Fluxo GO',
        'paquete': 'com.fluxogo.app',
        'creadoEn': ahora.toIso8601String(),
        'archivoDb': _dbEntry,
        'tamanoDb': dbBytes.length,
        'sha256Db': checksum,
      }),
    );

    final archive = Archive()
      ..addFile(ArchiveFile(_dbEntry, dbBytes.length, dbBytes))
      ..addFile(ArchiveFile(_manifestEntry, manifest.length, manifest));

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw DatabaseException('No se pudo generar el archivo ZIP');
    }

    final nombreArchivo =
        'fluxo_go_backup_${_sello(ahora)}.zip';
    final zipFile = File(p.join(destino.path, nombreArchivo));
    await zipFile.writeAsBytes(zipBytes, flush: true);

    final id = await _database.into(_database.backups).insert(
          db.BackupsCompanion(
            nombreArchivo: Value(nombreArchivo),
            ruta: Value(zipFile.path),
            tipo: const Value('exportar'),
            tamano: Value(zipBytes.length),
            checksum: Value(checksum),
            fecha: Value(ahora),
          ),
        );

    return BackupInfo(
      id: id,
      nombreArchivo: nombreArchivo,
      ruta: zipFile.path,
      tipo: 'exportar',
      tamano: zipBytes.length,
      checksum: checksum,
      fecha: ahora,
    );
  }

  Future<BackupInfo> restaurar({required String rutaZip}) async {
    final zipFile = File(rutaZip);
    if (!await zipFile.exists()) {
      throw DatabaseException('No existe el archivo de backup: $rutaZip');
    }

    // 1) Validar integridad ANTES de tocar la base actual.
    final zipBytes = await zipFile.readAsBytes();
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (e, s) {
      throw DatabaseException('El archivo no es un ZIP válido: $e', s);
    }

    final dbEntry = archive.findFile(_dbEntry);
    if (dbEntry == null) {
      throw DatabaseException(
        'El ZIP no contiene $_dbEntry; no parece un backup de Fluxo GO',
      );
    }
    final manifestEntry = archive.findFile(_manifestEntry);
    if (manifestEntry == null) {
      throw DatabaseException(
        'El ZIP no contiene $_manifestEntry; no se puede verificar',
      );
    }

    final Map<String, dynamic> manifest;
    try {
      manifest = jsonDecode(
        utf8.decode(manifestEntry.content as List<int>),
      ) as Map<String, dynamic>;
    } catch (_) {
      throw DatabaseException('El manifest.json del backup está dañado');
    }
    final checksumEsperado = manifest['sha256Db'] as String?;
    if (checksumEsperado == null || checksumEsperado.isEmpty) {
      throw DatabaseException('El manifest no declara checksum SHA-256');
    }

    final dbBytes = dbEntry.content as List<int>;
    final checksumReal = sha256.convert(dbBytes).toString();
    if (checksumReal != checksumEsperado) {
      throw ValidationException(
        'La copia está corrupta: el checksum no coincide. '
        'No se restauró nada.',
      );
    }

    final creadoEn = DateTime.tryParse(
      (manifest['creadoEn'] as String?) ?? '',
    );

    // 2) Respaldo de seguridad + cierre + reemplazo del archivo.
    final dbFile = await _dbFileProvider();
    await dbFile.parent.create(recursive: true);
    if (await dbFile.exists()) {
      final seguridad = File('${dbFile.path}.pre_restore');
      await dbFile.copy(seguridad.path);
    }

    await _database.close();
    await dbFile.writeAsBytes(dbBytes, flush: true);

    return BackupInfo(
      nombreArchivo: p.basename(rutaZip),
      ruta: rutaZip,
      tipo: 'restaurar',
      tamano: zipBytes.length,
      checksum: checksumEsperado,
      fecha: creadoEn ?? DateTime.now(),
    );
  }

  /// Backups registrados, del más reciente al más antiguo.
  Future<List<BackupInfo>> listar() async {
    final rows = await _database.select(_database.backups).get();
    final backups = rows.map(_toEntity).toList();
    backups.sort((a, b) => b.fecha.compareTo(a.fecha));
    return backups;
  }

  String _sello(DateTime fecha) {
    String dos(int v) => v.toString().padLeft(2, '0');
    return '${fecha.year}${dos(fecha.month)}${dos(fecha.day)}'
        '_${dos(fecha.hour)}${dos(fecha.minute)}${dos(fecha.second)}';
  }

  BackupInfo _toEntity(db.Backup row) {
    return BackupInfo(
      id: row.id,
      nombreArchivo: row.nombreArchivo,
      ruta: row.ruta,
      tipo: row.tipo,
      tamano: row.tamano,
      checksum: row.checksum,
      fecha: row.fecha,
    );
  }
}
