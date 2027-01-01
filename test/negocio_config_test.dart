import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/settings/data/datasources/negocio_config_datasource.dart';
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';

void main() {
  group('NegocioConfigDatasource (Fase 1)', () {
    late app_db.AppDatabase db;
    late NegocioConfigDatasource ds;

    setUp(() {
      db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      ds = NegocioConfigDatasource(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('sin datos devuelve los valores por defecto sin configurar', () async {
      final cfg = await ds.leer();
      expect(cfg.configurada, isFalse);
      expect(cfg.nombre, '');
      expect(cfg.simboloMoneda, 'S/');
      expect(cfg.codigoMoneda, 'PEN');
      expect(cfg.telefono, '');
      expect(cfg.logoRuta, isNull);
    });

    test('guardar y leer hace roundtrip y marca configurada', () async {
      await ds.guardar(
        const NegocioConfig(
          nombre: 'Bodega La Esquina',
          simboloMoneda: '\$',
          codigoMoneda: 'USD',
          telefono: '+51 999 888 777',
          logoRuta: '/docs/negocio/logo_1.png',
        ),
      );
      final cfg = await ds.leer();
      expect(cfg.nombre, 'Bodega La Esquina');
      expect(cfg.simboloMoneda, '\$');
      expect(cfg.codigoMoneda, 'USD');
      expect(cfg.telefono, '+51 999 888 777');
      expect(cfg.logoRuta, '/docs/negocio/logo_1.png');
      expect(cfg.configurada, isTrue);
    });

    test('marcarConfigurada (omitir) no borra lo ya guardado', () async {
      await ds.guardar(
        const NegocioConfig(nombre: 'Mi Tiendita', simboloMoneda: 'S/'),
        marcarConfigurada: false,
      );
      expect((await ds.leer()).configurada, isFalse);
      await ds.marcarConfigurada();
      final cfg = await ds.leer();
      expect(cfg.configurada, isTrue);
      expect(cfg.nombre, 'Mi Tiendita');
    });

    test('guardar dos veces actualiza sin duplicar claves', () async {
      await ds.guardar(const NegocioConfig(nombre: 'Primera'));
      await ds.guardar(const NegocioConfig(nombre: 'Segunda'));
      final cfg = await ds.leer();
      expect(cfg.nombre, 'Segunda');
      final rows = await db.select(db.configuracion).get();
      expect(rows.where((r) => r.clave == 'negocio_nombre'), hasLength(1));
    });
  });
}
