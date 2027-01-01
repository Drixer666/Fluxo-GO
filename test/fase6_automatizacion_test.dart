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

/// Tecla lógica de un dígito (para sembrar secuencias HID en tests).
LogicalKeyboardKey _teclaDigito(String d) {
  switch (d) {
    case '0':
      return LogicalKeyboardKey.digit0;
    case '1':
      return LogicalKeyboardKey.digit1;
    case '2':
      return LogicalKeyboardKey.digit2;
    case '3':
      return LogicalKeyboardKey.digit3;
    case '4':
      return LogicalKeyboardKey.digit4;
    case '5':
      return LogicalKeyboardKey.digit5;
    case '6':
      return LogicalKeyboardKey.digit6;
    case '7':
      return LogicalKeyboardKey.digit7;
    case '8':
      return LogicalKeyboardKey.digit8;
    default:
      return LogicalKeyboardKey.digit9;
  }
}

void main() {
  group('LectorHidScanner (Fase 6.4)', () {
    test('secuencia rápida + Enter devuelve el código completo', () {
      final s = LectorHidScanner();
      const codigo = '7501031391803'; // EAN-13 de prueba
      String? resultado;
      var t = 1000;
      for (final c in codigo.split('')) {
        resultado = s.procesarTecla(_teclaDigito(c), shift: false, ahoraMs: t);
        t += 20; // lector HID: ~20 ms por carácter
      }
      expect(resultado, isNull); // aún no termina
      resultado = s.procesarTecla(
        LogicalKeyboardKey.enter,
        shift: false,
        ahoraMs: t,
      );
      expect(resultado, codigo);
    });

    test('Tab también termina la secuencia', () {
      final s = LectorHidScanner();
      var t = 0;
      String? resultado;
      for (final c in 'abc123'.split('')) {
        final tecla = c == 'a'
            ? LogicalKeyboardKey.keyA
            : c == 'b'
            ? LogicalKeyboardKey.keyB
            : c == 'c'
            ? LogicalKeyboardKey.keyC
            : _teclaDigito(c);
        resultado = s.procesarTecla(tecla, shift: false, ahoraMs: t);
        t += 15;
      }
      resultado = s.procesarTecla(
        LogicalKeyboardKey.tab,
        shift: false,
        ahoraMs: t,
      );
      expect(resultado, 'abc123');
    });

    test('digitación humana (lenta) NO se confunde con escaneo', () {
      final s = LectorHidScanner();
      var t = 0;
      String? resultado;
      for (final c in '1234'.split('')) {
        resultado = s.procesarTecla(_teclaDigito(c), shift: false, ahoraMs: t);
        t += 300; // persona: ~300 ms por tecla
      }
      resultado = s.procesarTecla(
        LogicalKeyboardKey.enter,
        shift: false,
        ahoraMs: t,
      );
      expect(resultado, isNull); // gap 300 > 150 → se descarta
    });

    test('tecla ajena corta la secuencia y el código mínimo se exige', () {
      final s = LectorHidScanner();
      var t = 0;
      // 3 dígitos (mínimo) + Escape + Enter → nada.
      for (final c in '123'.split('')) {
        s.procesarTecla(_teclaDigito(c), shift: false, ahoraMs: t);
        t += 20;
      }
      s.procesarTecla(LogicalKeyboardKey.escape, shift: false, ahoraMs: t);
      t += 20;
      expect(
        s.procesarTecla(LogicalKeyboardKey.enter, shift: false, ahoraMs: t),
        isNull,
      );
      // Secuencia limpia demasiado corta → null.
      s.procesarTecla(_teclaDigito('1'), shift: false, ahoraMs: t);
      t += 20;
      expect(
        s.procesarTecla(LogicalKeyboardKey.enter, shift: false, ahoraMs: t),
        isNull,
      );
    });

    test('shift produce mayúsculas', () {
      expect(
        LectorHidScanner.caracterDe(LogicalKeyboardKey.keyA, shift: true),
        'A',
      );
      expect(
        LectorHidScanner.caracterDe(LogicalKeyboardKey.keyA, shift: false),
        'a',
      );
      expect(
        LectorHidScanner.caracterDe(LogicalKeyboardKey.escape, shift: false),
        isNull,
      );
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
