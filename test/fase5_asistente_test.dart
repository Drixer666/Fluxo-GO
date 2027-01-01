import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/ai_assistant/data/datasources/ai_messages_datasource.dart';
import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/data/services/business_data_context_service.dart';
import 'package:fluxo_go/features/ai_assistant/domain/entities/ai_message.dart';
import 'package:fluxo_go/features/ai_assistant/domain/services/system_prompt_builder.dart';

void main() {
  /// Base sembrada: venta de hoy 2×5=10 en efectivo (costo unitario 3),
  /// producto Arroz con stock 2 y mínimo 10, control de vencimiento con
  /// fecha mañana, una caja.
  Future<app_db.AppDatabase> sembrar() async {
    final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    final usuarioId = await db
        .into(db.usuarios)
        .insert(
          const app_db.UsuariosCompanion(
            username: Value('admin'),
            rol: Value('admin'),
            pinHash: Value('x'),
          ),
        );
    final cajaId = await db
        .into(db.cajas)
        .insert(
          app_db.CajasCompanion(
            nombre: const Value('Caja 1'),
            usuarioId: Value(usuarioId),
            // fechaApertura de HOY: el resumen de reportes solo incluye
            // cajas abiertas dentro del período (desde/hasta del día).
            fechaApertura: Value(DateTime.now()),
          ),
        );
    final productoId = await db
        .into(db.productos)
        .insert(
          const app_db.ProductosCompanion(
            codigoBarras: Value('p1'),
            nombre: Value('Arroz'),
            precioVenta: Value(5),
            stockActual: Value(2),
            stockMinimo: Value(10),
            controlaVencimiento: Value(true),
          ),
        );
    await (db.update(
      db.productos,
    )..where((t) => t.id.equals(productoId))).write(
      app_db.ProductosCompanion(
        fechaVencimiento: Value(DateTime.now().add(const Duration(days: 1))),
      ),
    );
    final ventaId = await db
        .into(db.ventas)
        .insert(
          app_db.VentasCompanion(
            folio: const Value('F-1'),
            tipo: const Value('venta'),
            cajaId: Value(cajaId),
            usuarioId: Value(usuarioId),
            metodoPago: const Value('efectivo'),
            total: const Value(10),
            subtotal: const Value(10),
          ),
        );
    await db
        .into(db.itemsVenta)
        .insert(
          app_db.ItemsVentaCompanion(
            ventaId: Value(ventaId),
            productoId: Value(productoId),
            codigoBarrasSnapshot: const Value('p1'),
            nombreSnapshot: const Value('Arroz'),
            precioUnitario: const Value(5),
            cantidad: const Value(2),
            subtotal: const Value(10),
            costoUnitario: const Value(3),
          ),
        );
    await db
        .into(db.pagosVenta)
        .insert(
          app_db.PagosVentaCompanion(
            ventaId: Value(ventaId),
            metodoCodigo: const Value('efectivo'),
            monto: const Value(10),
          ),
        );
    return db;
  }

  group('Historial local ai_messages (Fase 5)', () {
    test('agregar, listar en orden y limpiar', () async {
      final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final ds = AiMessagesDatasource(db);
      await ds.agregar(role: 'user', content: '¿Cómo me fue hoy?');
      await ds.agregar(
        role: 'assistant',
        content: 'Vendiste S/ 10.',
        modelo: 'modelo/x',
        fuentes: '["resumen_ventas_hoy"]',
      );
      final lista = await ds.listar();
      expect(lista, hasLength(2));
      expect(lista.first.role, 'user');
      expect(lista.last.modelo, 'modelo/x');
      expect(lista.last.obtenerFuentes(), ['resumen_ventas_hoy']);
      await ds.limpiar();
      expect(await ds.listar(), isEmpty);
    });

    test('obtenerFuentes tolera JSON corrupto o vacío', () {
      final roto = AiMessage(
        role: 'assistant',
        content: 'x',
        fuentes: '{corrupto',
        createdAt: DateTime.now(),
      );
      expect(roto.obtenerFuentes(), isEmpty);
      final vacio = AiMessage(
        role: 'assistant',
        content: 'x',
        createdAt: DateTime.now(),
      );
      expect(vacio.obtenerFuentes(), isEmpty);
    });
  });

  group('SystemPromptBuilder (política anti-alucinación)', () {
    test('identidad del negocio, moneda, fecha y reglas estrictas', () {
      final ahora = DateTime(2026, 12, 31, 22, 40);
      final p = SystemPromptBuilder.construir(
        nombreNegocio: 'Bodega La Esquina',
        simboloMoneda: 'S/',
        ahora: ahora,
      );
      expect(p, contains('Bodega La Esquina'));
      expect(p, contains('S/'));
      expect(p, contains('31 de diciembre de 2026'));
      expect(p, contains('22:40'));
      expect(p, contains('SOLO LECTURA'));
      expect(p, contains(SystemPromptBuilder.fraseSinDatos));
    });

    test('la frase exacta cuando no hay datos', () {
      expect(
        SystemPromptBuilder.fraseSinDatos,
        'No tengo ese dato registrado en FluxoGO.',
      );
    });

    test('negocio vacío usa un nombre genérico sin romper el prompt', () {
      final p = SystemPromptBuilder.construir(
        nombreNegocio: '  ',
        simboloMoneda: '',
        ahora: DateTime(2026, 1, 5, 9, 5),
      );
      expect(p, contains('mi negocio'));
      expect(p, contains('S/'));
      expect(p, contains('5 de enero de 2026'));
    });
  });

  group('BusinessDataContextService (solo lectura)', () {
    test('expone exactamente 8 funciones de lectura', () {
      final defs = BusinessDataContextService.definicionesHerramientas();
      expect(defs, hasLength(8));
      for (final d in defs) {
        expect(d['type'], 'function');
        final fn = d['function'] as Map<String, dynamic>;
        expect(fn['name'], isA<String>());
        expect(fn['description'], isA<String>());
      }
      expect(
        BusinessDataContextService.nombresHerramientas,
        containsAll([
          'resumen_ventas_hoy',
          'rentabilidad_dia',
          'buscar_productos',
          'productos_bajo_minimo',
          'vencimientos_proximos',
          'ventas_por_dia',
          'productos_mas_vendidos',
          'estado_cajas_hoy',
        ]),
      );
    });

    test(
      'resumen, rentabilidad, búsqueda, reposición, series, top y cajas',
      () async {
        final db = await sembrar();
        addTearDown(db.close);
        final ctx = BusinessDataContextService(db);

        final resumen = await ctx.ejecutarHerramienta(
          'resumen_ventas_hoy',
          const {},
        );
        expect(resumen['numVentas'], 1);
        expect(resumen['totalVentas'], 10);
        expect((resumen['porMetodo'] as Map<String, dynamic>)['efectivo'], 10);

        final rent = await ctx.ejecutarHerramienta(
          'rentabilidad_dia',
          const {},
        );
        expect(rent['ventasBrutas'], 10);
        expect(rent['costoMercaderia'], 6); // 2 × 3
        expect(rent['utilidadBruta'], 4);
        expect(rent['gananciaNeta'], 4);

        final busqueda = await ctx.ejecutarHerramienta('buscar_productos', {
          'consulta': 'Arroz',
        });
        final productos = busqueda['productos'] as List<dynamic>;
        expect(productos, hasLength(1));
        final arroz = productos.first as Map<String, dynamic>;
        expect(arroz['stock'], 2);
        expect(arroz['stockMinimo'], 10);
        expect(arroz['precioVenta'], 5);

        final reposicion = await ctx.ejecutarHerramienta(
          'productos_bajo_minimo',
          const {},
        );
        expect(reposicion['cantidad'], 1);
        final falta =
            (reposicion['productos'] as List<dynamic>).first
                as Map<String, dynamic>;
        expect(falta['faltaParaMinimo'], 8);

        final porDia = await ctx.ejecutarHerramienta('ventas_por_dia', {
          'dias': 7,
        });
        expect(porDia['totalPeriodo'], 10);
        expect((porDia['serie'] as List<dynamic>).length, 7);

        final top = await ctx.ejecutarHerramienta('productos_mas_vendidos', {
          'dias': 7,
        });
        final tops = top['productos'] as List<dynamic>;
        expect(tops, hasLength(1));
        expect((tops.first as Map<String, dynamic>)['nombre'], 'Arroz');
        expect((tops.first as Map<String, dynamic>)['total'], 10);

        final cajas = await ctx.ejecutarHerramienta(
          'estado_cajas_hoy',
          const {},
        );
        expect(cajas['cajas'], isNotEmpty);

        final venc = await ctx.ejecutarHerramienta('vencimientos_proximos', {
          'dias': 7,
        });
        final vencen = venc['productos'] as List<dynamic>;
        expect(vencen, hasLength(1));
        expect((vencen.first as Map<String, dynamic>)['diasRestantes'], 1);

        final snapshot = await ctx.construirSnapshot();
        expect(snapshot['hoy'], isA<Map<String, dynamic>>());
        expect(snapshot['inventario'], isA<Map<String, dynamic>>());
        expect(
          (snapshot['inventario'] as Map<String, dynamic>)['bajoMinimo'],
          1,
        );
      },
    );

    test(
      'herramienta desconocida y args inválidos: error sin lanzar',
      () async {
        final db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final ctx = BusinessDataContextService(db);
        final r1 = await ctx.ejecutarHerramienta('no_existe', const {});
        expect(r1['error'], contains('desconocida'));
        final r2 = await ctx.ejecutarHerramienta('buscar_productos', const {});
        expect(r2['error'], isNotNull);
      },
    );
  });

  group('Cliente NIM: URL base y detalle de errores', () {
    test('resolverBaseUrl sanea la URL base (sin dobles slashes)', () {
      expect(NimClient.resolverBaseUrl(null), NimClient.baseUrlPorDefecto);
      expect(NimClient.resolverBaseUrl(''), NimClient.baseUrlPorDefecto);
      expect(
        NimClient.resolverBaseUrl('https://proxy.local/v1/'),
        'https://proxy.local/v1',
      );
      expect(
        NimClient.resolverBaseUrl('  https://proxy.local/v1  '),
        'https://proxy.local/v1',
      );
    });

    test('detalleTecnico y extractoCuerpo son breves y útiles', () {
      final detalle = NimClient.detalleTecnico(StateError('x' * 300));
      expect(detalle, contains('StateError'));
      expect(detalle.length, lessThan(200));
      expect(NimClient.extractoCuerpo(''), '');
      expect(NimClient.extractoCuerpo('a' * 300).length, lessThan(180));
    });
  });

  group('DNS independiente (fallback Failed host lookup)', () {
    test('parsearRespuestaA extrae el registro A', () {
      // Pregunta 'ejemplo.com' + respuesta con puntero de compresión.
      final nombreQ = <int>[];
      for (final parte in 'ejemplo.com'.split('.')) {
        nombreQ.add(parte.length);
        nombreQ.addAll(parte.codeUnits);
      }
      nombreQ.add(0);
      final cabecera = <int>[
        0x12, 0x34, 0x81, 0x80, // ID + flags
        0x00, 0x01, // QDCOUNT = 1
        0x00, 0x01, // ANCOUNT = 1
        0x00, 0x00, 0x00, 0x00,
      ];
      final pregunta = <int>[...nombreQ, 0x00, 0x01, 0x00, 0x01];
      final respuesta = <int>[
        ...cabecera,
        ...pregunta,
        0xC0, 0x0C, // nombre = puntero a la pregunta
        0x00, 0x01, // tipo A
        0x00, 0x01, // clase IN
        0x00, 0x00, 0x01, 0x2C, // TTL 300
        0x00, 0x04, // RDLENGTH 4
        93, 184, 216, 34, // 93.184.216.34
      ];
      expect(
        NimClient.parsearRespuestaA(Uint8List.fromList(respuesta)),
        '93.184.216.34',
      );
      // Sin respuestas (ANCOUNT = 0): null.
      final sinRespuesta = <int>[...cabecera, ...pregunta];
      expect(
        NimClient.parsearRespuestaA(Uint8List.fromList(sinRespuesta)),
        isNull,
      );
      // Basura: null sin lanzar.
      expect(
        NimClient.parsearRespuestaA(Uint8List.fromList(<int>[1, 2, 3])),
        isNull,
      );
    });

    test('esFalloDns reconoce los errores de lookup', () {
      expect(
        NimClient.esFalloDns(
          const SocketException(
            'Failed host lookup: integrate.api.nvidia.com '
            '(OS Error: No address associated with hostname)',
          ),
        ),
        isTrue,
      );
      expect(
        NimClient.esFalloDns(const SocketException('Connection reset by peer')),
        isFalse,
      );
      expect(NimClient.esFalloDns(StateError('otro')), isFalse);
    });
  });

  group('Cliente NIM: parser SSE puro', () {
    test('esLineaFin reconoce el final del stream', () {
      expect(NimClient.esLineaFin('data: [DONE]'), isTrue);
      expect(NimClient.esLineaFin('data:[DONE]'), isTrue);
      expect(NimClient.esLineaFin('event: ping'), isFalse);
      expect(NimClient.esLineaFin(': comment'), isFalse);
    });

    test('deltaDeLineaSse extrae el contenido del delta', () {
      expect(
        NimClient.deltaDeLineaSse(
          'data: {"choices":[{"delta":{"content":"hola"}}]}',
        ),
        'hola',
      );
      expect(NimClient.deltaDeLineaSse('data: [DONE]'), isNull);
      expect(NimClient.deltaDeLineaSse('event: ping'), isNull);
      expect(NimClient.deltaDeLineaSse('data: {roto'), isNull);
      expect(
        NimClient.deltaDeLineaSse(
          'data: {"choices":[{"delta":{"tool_calls":[]}}]}',
        ),
        isNull,
      );
    });
  });
}
