import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/backup/data/datasources/backup_local_datasource.dart';
import 'package:fluxo_go/features/backup/data/repositories/backup_repository_impl.dart';
import 'package:fluxo_go/features/backup/domain/repositories/backup_repository.dart';
import 'package:fluxo_go/features/backup/domain/usecases/exportar_backup.dart';
import 'package:fluxo_go/features/backup/domain/usecases/restaurar_backup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late BackupRepository repo;
  late Directory tmp;
  late File dbArchivo;

  setUp(() async {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    tmp = await Directory.systemTemp.createTemp('fluxo_go_backup_test');
    // "BD actual" simulada: archivo físico que el backup copiará.
    dbArchivo = File('${tmp.path}/fluxo_go.db')
      ..writeAsBytesSync(utf8.encode('base simulada fluxo go'), flush: true);
    repo = BackupRepositoryImpl(
      BackupLocalDatasource(
        database: db,
        dbFileProvider: () async => dbArchivo,
      ),
    );
    await db
        .into(db.usuarios)
        .insert(
          const app_db.UsuariosCompanion(
            username: Value('cajero'),
            pinHash: Value('x'),
          ),
        );
  });

  tearDown(() async {
    await db.close();
    if (await tmp.exists()) {
      await tmp.delete(recursive: true);
    }
  });

  test('exportar genera ZIP con manifiesto SHA-256 y lo registra', () async {
    final info = await ExportarBackup(repo).call(directorioDestino: tmp.path);

    expect(info.nombreArchivo, startsWith('fluxo_go_backup_'));
    expect(File(info.ruta).existsSync(), isTrue);
    expect(info.checksum, hasLength(64));
    expect(await repo.listar(), hasLength(1));

    final zip = ZipDecoder().decodeBytes(File(info.ruta).readAsBytesSync());
    expect(zip.findFile('fluxo_go.db'), isNotNull);
    expect(zip.findFile('manifest.json'), isNotNull);
  });

  test('restaurar un ZIP válido pasa la verificación de checksum', () async {
    await ExportarBackup(repo).call(directorioDestino: tmp.path);
    final info = await repo.listar();

    final restaurado = await RestaurarBackup(repo)
        .call(rutaZip: info.first.ruta);

    expect(restaurado.checksum, info.first.checksum);
    expect(restaurado.tipo, 'restaurar');
  });

  test('restaurar rechaza ZIP corrupto sin tocar la base actual', () async {
    await ExportarBackup(repo).call(directorioDestino: tmp.path);
    final antes = await repo.listar();

    final corrupto = File('${tmp.path}/corrupto.zip');
    await corrupto.writeAsBytes(utf8.encode('esto no es un zip'), flush: true);

    expect(
      () => RestaurarBackup(repo).call(rutaZip: corrupto.path),
      throwsA(isA<DatabaseException>()),
    );
    expect(await repo.listar(), antes);
  });

  test(
    'restaurar rechaza ZIP sin manifiesto (verificación imposible)',
    () async {
      await ExportarBackup(repo).call(directorioDestino: tmp.path);
      final antes = await repo.listar();

      // ZIP válido pero con solo la BD (sin manifest.json).
      final soloDb = File('${tmp.path}/solo_db.zip');
      final archivoDb = File('${tmp.path}/solo_db.bin')
        ..writeAsBytesSync(utf8.encode('datos'));
      final archive = Archive()
        ..addFile(
          ArchiveFile(
            'fluxo_go.db',
            archivoDb.lengthSync(),
            archivoDb.readAsBytesSync(),
          ),
        );
      await soloDb.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);

      expect(
        () => RestaurarBackup(repo).call(rutaZip: soloDb.path),
        throwsA(isA<DatabaseException>()),
      );
      expect(await repo.listar(), antes);
    },
  );

  test(
    'restaurar rechaza ZIP cuyo checksum no coincide (manifiesto falso)',
    () async {
      await ExportarBackup(repo).call(directorioDestino: tmp.path);
      final antes = await repo.listar();

      // ZIP válido con manifiesto, pero con SHA-256 falso.
      final archivoDb = utf8.encode('base distinta');
      final manifest = utf8.encode(
        jsonEncode({
          'app': 'Fluxo GO',
          'creadoEn': DateTime.now().toIso8601String(),
          'archivoDb': 'fluxo_go.db',
          'tamanoDb': archivoDb.length,
          'sha256Db': sha256.convert(utf8.encode('OTRA COSA')).toString(),
        }),
      );
      final archive = Archive()
        ..addFile(ArchiveFile('fluxo_go.db', archivoDb.length, archivoDb))
        ..addFile(ArchiveFile('manifest.json', manifest.length, manifest));
      final falso = File('${tmp.path}/falso.zip')
        ..writeAsBytes(ZipEncoder().encode(archive)!, flush: true);

      expect(
        () => RestaurarBackup(repo).call(rutaZip: falso.path),
        throwsA(isA<ValidationException>()),
      );
      expect(await repo.listar(), antes);
    },
  );
}
