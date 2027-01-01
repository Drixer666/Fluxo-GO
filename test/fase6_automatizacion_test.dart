import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/sales/domain/services/lector_hid.dart';
import 'package:fluxo_go/features/settings/data/datasources/negocio_config_datasource.dart';
import 'package:fluxo_go/features/settings/data/services/impresora_termica_service.dart';
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';

/// Semilla de una secuencia HID: cada carácter llega con su tecla (el
/// scanner solo usa la tecla para terminadores/modificadores) y el
/// carácter resuelto por el framework (`KeyEvent.character`).
String? _semillar(LectorHidScanner s, String codigo, int inicio, int gap) {
  String? resultado;
  var t = inicio;
  for (final c in codigo.split('')) {
    resultado = s.procesarTecla(
      LogicalKeyboardKey.unidentified,
      character: c,
      ahoraMs: t,
    );
    t += gap;
  }
  return resultado;
}

String? _terminar(LectorHidScanner s, int ahoraMs, {bool tab = false}) =>
    s.procesarTecla(
      tab ? LogicalKeyboardKey.tab : LogicalKeyboardKey.enter,
      character: null,
      ahoraMs: ahoraMs,
    );

void main() {
  group('LectorHidScanner (Fase 6.4)', () {
    test('secuencia rápida + Enter devuelve el código completo', () {
      final s = LectorHidScanner();
      const codigo = '7501031391803'; // EAN-13 de prueba
      final parcial = _semillar(s, codigo, 1000, 20); // ~20 ms/carácter
      expect(parcial, isNull); // aún no termina
      expect(_terminar(s, 1000 + codigo.length * 20), codigo);
    });

    test('Tab también termina la secuencia (letras incluidas)', () {
      final s = LectorHidScanner();
      _semillar(s, 'abc123', 0, 15);
      expect(_terminar(s, 90, tab: true), 'abc123');
    });

    test('digitación humana (lenta) NO se confunde con escaneo', () {
      final s = LectorHidScanner();
      _semillar(s, '1234', 0, 300); // persona: ~300 ms por tecla
      expect(_terminar(s, 1200), isNull); // gap 300 > 150 → se descarta
    });

    test('tecla ajena corta la secuencia y el mínimo se exige', () {
      final s = LectorHidScanner();
      var t = 0;
      // 3 dígitos + Escape (sin carácter) + Enter → nada.
      _semillar(s, '123', t, 20);
      t += 60;
      s.procesarTecla(LogicalKeyboardKey.escape, character: null, ahoraMs: t);
      t += 20;
      expect(_terminar(s, t), isNull);
      // Secuencia limpia demasiado corta → null.
      _semillar(s, '1', t, 20);
      t += 20;
      expect(_terminar(s, t), isNull);
    });

    test('modificadores (shift/capsLock) no rompen la secuencia', () {
      final s = LectorHidScanner();
      var t = 0;
      _semillar(s, 'AB12', t, 20); // mayúsculas ya resueltas por el
      t += 80; // framework (KeyEvent.character = 'A', 'B', …)
      s.procesarTecla(
        LogicalKeyboardKey.shiftLeft,
        character: null,
        ahoraMs: t,
      ); // ruido
      t += 20;
      expect(_terminar(s, t), 'AB12');
    });
  });

  group('Impresora térmica — auto-imprimir (Fase 6.3)', () {
    test('guarda y lee el flag autoImprimir (default false)', () async {
      SharedPreferences.setMockInitialValues({});
      final servicio = ImpresoraTermicaService();
      expect(await servicio.leerConfig(), isNull);

      await servicio.guardarConfig(
        const ImpresoraConfig(
          mac: 'AA:BB:CC:DD:EE:FF',
          nombre: 'Printer',
          anchoMm: 58,
          autoImprimir: true,
        ),
      );
      var cfg = await servicio.leerConfig();
      expect(cfg!.autoImprimir, isTrue);
      expect(cfg.anchoMm, 58);

      // Re-elegir impresora sin el flag → vuelve a false.
      await servicio.guardarConfig(
        const ImpresoraConfig(mac: 'AA:BB:CC:DD:EE:FF', nombre: 'Printer'),
      );
      cfg = await servicio.leerConfig();
      expect(cfg!.autoImprimir, isFalse);
    });
  });

  group('Logo del negocio — Storage (Fase 6.2)', () {
    test('guardarRutaLogoStorage / leerRutaLogoStorage (clave sync)', () async {
      final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = NegocioConfigDatasource(db);
      expect(await ds.leerRutaLogoStorage(), isNull);
      await ds.guardarRutaLogoStorage('uid123/logo.png');
      expect(await ds.leerRutaLogoStorage(), 'uid123/logo.png');
      await ds.guardarRutaLogoStorage(null);
      expect(await ds.leerRutaLogoStorage(), isNull);
    });

    test(
      'leer resuelve el logo bajado de la nube si la ruta local no existe',
      () async {
        final dir = await Directory.systemTemp.createTemp('fluxo_logo');
        addTearDown(() {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        });
        final rutaNube = File('${dir.path}/logo_nube.png')
          ..writeAsBytesSync(List.filled(4, 0));
        SharedPreferences.setMockInitialValues({
          NegocioConfigDatasource.kPrefsLogoNubeRuta: rutaNube.path,
          NegocioConfigDatasource.kPrefsLogoNubeStorage: 'uid123/logo.png',
        });

        final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final ds = NegocioConfigDatasource(db);

        // Ruta registrada inexistente en este equipo (la puso otro
        // dispositivo): la resolución debe caer en la copia de la nube.
        await ds.guardar(
          const NegocioConfig(
            nombre: 'Bodega',
            logoRuta: '/ruta/que/no/existe.png',
          ),
        );
        final cfg = await ds.leer();
        expect(cfg.logoRuta, rutaNube.path);

        // Con la ruta registrada existente en este equipo, gana la
        // registrada (la copia de la nube queda como respaldo).
        final rutaLocal = File('${dir.path}/local.png')..writeAsBytesSync([1]);
        await ds.guardar(
          NegocioConfig(nombre: 'Bodega', logoRuta: rutaLocal.path),
        );
        expect((await ds.leer()).logoRuta, rutaLocal.path);
      },
    );
  });
}
