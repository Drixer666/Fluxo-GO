import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/audio/sound_feedback.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/sales/data/datasources/carrito_pausado_datasource.dart';
import 'package:fluxo_go/features/sales/data/datasources/venta_local_datasource.dart';
import 'package:fluxo_go/features/sales/domain/entities/carrito_pausado.dart';
import 'package:fluxo_go/features/sales/data/repositories/venta_repository_impl.dart';
import 'package:fluxo_go/features/sales/domain/entities/item_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/pago_venta.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/repositories/venta_repository.dart';
import 'package:fluxo_go/features/sales/domain/usecases/anular_venta.dart';
import 'package:fluxo_go/features/sales/domain/usecases/listar_ventas.dart';
import 'package:fluxo_go/features/sales/domain/usecases/obtener_venta_por_folio.dart';
import 'package:fluxo_go/features/sales/domain/usecases/registrar_venta.dart';

/// Base de datos local (única instancia de la app).
final appDatabaseProvider = Provider<db.AppDatabase>((ref) {
  final database = db.AppDatabase();
  ref.onDispose(() => unawaited(database.close()));
  return database;
});

/// Datasource local de ventas sobre Drift.
final ventaDatasourceProvider = Provider<VentaLocalDatasource>((ref) {
  return VentaLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Repositorio de ventas (implementación data).
final ventaRepositoryProvider = Provider<VentaRepository>((ref) {
  return VentaRepositoryImpl(ref.watch(ventaDatasourceProvider));
});

/// Caso de uso: registrar venta.
final registrarVentaProvider = Provider<RegistrarVenta>((ref) {
  return RegistrarVenta(ref.watch(ventaRepositoryProvider));
});

/// Caso de uso: obtener venta por folio.
final obtenerVentaPorFolioProvider = Provider<ObtenerVentaPorFolio>((ref) {
  return ObtenerVentaPorFolio(ref.watch(ventaRepositoryProvider));
});

/// Caso de uso: listar ventas (resumen ligero).
final listarVentasProvider = Provider<ListarVentas>((ref) {
  return ListarVentas(ref.watch(ventaRepositoryProvider));
});

/// Caso de uso: anular venta (reversión atómica de stock/caja/fiados).
final anularVentaProvider = Provider<AnularVenta>((ref) {
  return AnularVenta(ref.watch(ventaRepositoryProvider));
});

/// Contador de refresco del historial: la pantalla de detalle lo
/// incrementa tras una anulación y [HistorialVentasPage] se recarga
/// al escucharlo (sin acoplar navegación entre pantallas).
final historialRefreshProvider = StateProvider<int>((ref) => 0);

/// Feedback sonoro del POS (éxito / error / alerta).
final soundFeedbackProvider = Provider<SoundFeedback>((ref) {
  final sound = SoundFeedback();
  ref.onDispose(() => unawaited(sound.dispose()));
  return sound;
});

/// Línea del carrito del POS.
///
/// `stockDisponible` es opcional (null = no controlado al agregar).
/// Si la cantidad supera el stock, la línea se marca en rojo en la UI
/// y el ítem se persiste con `stockNegativo = true`, **sin bloquear** el cobro.
class CartLine extends Equatable {
  final int productoId;
  final String? codigoBarras;
  final String nombre;
  final double precioUnitario;
  final double cantidad;
  final double? stockDisponible;
  final String unidadMedida;
  final bool permiteDecimales;

  /// Costo del producto al agregar (Fase 4.1): se congela en el ítem
  /// vendido como `costo_unitario` histórico.
  final double costoUnitario;

  const CartLine({
    required this.productoId,
    this.codigoBarras,
    required this.nombre,
    required this.precioUnitario,
    this.cantidad = 1,
    this.stockDisponible,
    this.unidadMedida = 'und',
    this.permiteDecimales = false,
    this.costoUnitario = 0,
  });

  double get subtotal => precioUnitario * cantidad;

  /// Cantidad por encima del stock disponible (alerta no bloqueante).
  bool get excedeStock =>
      stockDisponible != null && cantidad > stockDisponible!;

  CartLine copyWith({double? cantidad, double? stockDisponible}) {
    return CartLine(
      productoId: productoId,
      codigoBarras: codigoBarras,
      nombre: nombre,
      precioUnitario: precioUnitario,
      cantidad: cantidad ?? this.cantidad,
      stockDisponible: stockDisponible ?? this.stockDisponible,
      unidadMedida: unidadMedida,
      permiteDecimales: permiteDecimales,
      costoUnitario: costoUnitario,
    );
  }

  ItemVenta toItemVenta() {
    return ItemVenta(
      productoId: productoId,
      codigoBarrasSnapshot: codigoBarras,
      nombreSnapshot: nombre,
      precioUnitario: precioUnitario,
      cantidad: cantidad,
      subtotal: CurrencyUtils.round2(subtotal),
      descuentoLinea: 0,
      stockNegativo: excedeStock,
      costoUnitario: costoUnitario,
    );
  }

  @override
  List<Object?> get props => [
    productoId,
    codigoBarras,
    nombre,
    precioUnitario,
    cantidad,
    stockDisponible,
    unidadMedida,
    permiteDecimales,
    costoUnitario,
  ];
}

/// Estado del cobro en el POS.
class PosState extends Equatable {
  final List<CartLine> lines;
  final double descuento;
  final String metodoPago;
  final double montoRecibidoEfectivo;
  final String referencia;
  final double pagoInicialFiado;
  final double mixtoEfectivo;
  final double mixtoDigital;
  final bool isSubmitting;

  const PosState({
    this.lines = const [],
    this.descuento = 0,
    this.metodoPago = 'efectivo',
    this.montoRecibidoEfectivo = 0,
    this.referencia = '',
    this.pagoInicialFiado = 0,
    this.mixtoEfectivo = 0,
    this.mixtoDigital = 0,
    this.isSubmitting = false,
  });

  double get subtotal =>
      CurrencyUtils.round2(lines.fold<double>(0, (a, l) => a + l.subtotal));

  double get baseImponible {
    final base = subtotal - descuento;
    return base < 0 ? 0 : CurrencyUtils.round2(base);
  }

  /// Los precios ya incluyen los impuestos: no se cobra nada adicional
  /// (decisión del negocio, Paso 19). El campo se conserva en 0 por
  /// compatibilidad con el esquema y los reportes históricos.
  double get impuesto => 0;

  double get total => baseImponible;

  bool get tieneStockNegativo => lines.any((l) => l.excedeStock);

  PosState copyWith({
    List<CartLine>? lines,
    double? descuento,
    String? metodoPago,
    double? montoRecibidoEfectivo,
    String? referencia,
    double? pagoInicialFiado,
    double? mixtoEfectivo,
    double? mixtoDigital,
    bool? isSubmitting,
  }) {
    return PosState(
      lines: lines ?? this.lines,
      descuento: descuento ?? this.descuento,
      metodoPago: metodoPago ?? this.metodoPago,
      montoRecibidoEfectivo:
          montoRecibidoEfectivo ?? this.montoRecibidoEfectivo,
      referencia: referencia ?? this.referencia,
      pagoInicialFiado: pagoInicialFiado ?? this.pagoInicialFiado,
      mixtoEfectivo: mixtoEfectivo ?? this.mixtoEfectivo,
      mixtoDigital: mixtoDigital ?? this.mixtoDigital,
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }

  @override
  List<Object?> get props => [
    lines,
    descuento,
    metodoPago,
    montoRecibidoEfectivo,
    referencia,
    pagoInicialFiado,
    mixtoEfectivo,
    mixtoDigital,
    isSubmitting,
  ];
}

/// Notifier del carrito y del cobro del POS.
class PosCartNotifier extends Notifier<PosState> {
  @override
  PosState build() => const PosState();

  void addLine(CartLine line) {
    final lines = List<CartLine>.of(state.lines);
    final index = lines.indexWhere((l) => l.productoId == line.productoId);
    if (index >= 0) {
      final existing = lines[index];
      lines[index] = existing.copyWith(
        cantidad: existing.cantidad + line.cantidad,
        stockDisponible: line.stockDisponible ?? existing.stockDisponible,
      );
    } else {
      lines.add(line);
    }
    state = state.copyWith(lines: lines);
  }

  void removeLine(int productoId) {
    state = state.copyWith(
      lines: state.lines.where((l) => l.productoId != productoId).toList(),
    );
  }

  void setCantidad(int productoId, double cantidad) {
    CartLine? linea;
    for (final l in state.lines) {
      if (l.productoId == productoId) {
        linea = l;
        break;
      }
    }
    var valor = cantidad;
    // Productos sin decimales: cantidad siempre entera (Fase 3).
    if (linea != null && !linea.permiteDecimales) {
      valor = cantidad.roundToDouble();
    }
    if (valor <= 0) {
      removeLine(productoId);
      return;
    }
    state = state.copyWith(
      lines: state.lines
          .map(
            (l) => l.productoId == productoId ? l.copyWith(cantidad: valor) : l,
          )
          .toList(),
    );
  }

  void setDescuento(double value) =>
      state = state.copyWith(descuento: value < 0 ? 0 : value);

  void setMetodoPago(String metodo) =>
      state = state.copyWith(metodoPago: metodo);

  void setMontoRecibidoEfectivo(double value) =>
      state = state.copyWith(montoRecibidoEfectivo: value < 0 ? 0 : value);

  void setReferencia(String value) => state = state.copyWith(referencia: value);

  void setPagoInicialFiado(double value) =>
      state = state.copyWith(pagoInicialFiado: value < 0 ? 0 : value);

  void setMixtoEfectivo(double value) =>
      state = state.copyWith(mixtoEfectivo: value < 0 ? 0 : value);

  void setMixtoDigital(double value) =>
      state = state.copyWith(mixtoDigital: value < 0 ? 0 : value);

  void setSubmitting(bool value) => state = state.copyWith(isSubmitting: value);

  void clearCart() => state = const PosState();

  /// Arma la [Venta] completa lista para `RegistrarVenta`.
  ///
  /// - Efectivo: `montoRecibido` vacío = total exacto; vuelto por línea.
  /// - Yape/Plin/Tarjeta/Transferencia: pago único por el total, con
  ///   referencia opcional (verificación posterior si queda `pendiente`).
  /// - Fiado: exige cliente; fiado 100% = sin pagos, parcial = pago inicial.
  /// - Mixto: dos líneas (efectivo + Yape); si queda saldo, pasa a fiado
  ///   parcial y exige cliente.
  ///
  /// `cajaId`/`usuarioId` vienen del turno activo (`ObtenerCajaActiva`);
  /// el datasource valida que la caja exista y esté abierta.
  /// `PagoVenta.ventaId` va en 0: el datasource usa el id generado al insertar.
  Venta buildVenta({
    required int cajaId,
    required int usuarioId,
    int? clienteId,
  }) {
    if (state.lines.isEmpty) {
      throw ValidationException('Agrega al menos un producto al carrito');
    }
    if (state.descuento > state.subtotal) {
      throw ValidationException('El descuento no puede superar el subtotal');
    }

    final total = state.total;
    final fecha = DateTime.now();
    final folio = 'V-${fecha.millisecondsSinceEpoch}';
    final items = state.lines.map((l) => l.toItemVenta()).toList();
    final refTrim = state.referencia.trim();

    PagoVenta pagoEfectivo(double monto, double recibido) {
      final vuelto = recibido > monto
          ? CurrencyUtils.round2(recibido - monto)
          : 0.0;
      return PagoVenta(
        ventaId: 0,
        metodoCodigo: 'efectivo',
        monto: CurrencyUtils.round2(monto),
        montoRecibido: CurrencyUtils.round2(recibido),
        vuelto: vuelto,
        estadoVerificacion: 'verificado',
        fecha: fecha,
      );
    }

    PagoVenta pagoDigital(String codigo, double monto) {
      return PagoVenta(
        ventaId: 0,
        metodoCodigo: codigo,
        monto: CurrencyUtils.round2(monto),
        montoRecibido: 0,
        vuelto: 0,
        referencia: refTrim.isEmpty ? null : refTrim,
        estadoVerificacion: codigo == 'tarjeta' ? 'verificado' : 'pendiente',
        fecha: fecha,
      );
    }

    int clienteRequerido() {
      if (clienteId == null || clienteId <= 0) {
        throw ValidationException('Selecciona un cliente válido para el fiado');
      }
      return clienteId;
    }

    final List<PagoVenta> pagos;
    final double montoPagado;
    final double saldoPendiente;
    var tipo = 'venta';
    int? clienteIdVenta;
    final metodo = state.metodoPago;

    switch (metodo) {
      case 'efectivo':
        final recibido = state.montoRecibidoEfectivo > 0
            ? state.montoRecibidoEfectivo
            : total;
        if (recibido < total) {
          throw ValidationException(
            'El monto recibido no alcanza el total. '
            'Para vender a crédito usa el método Fiado.',
          );
        }
        pagos = [pagoEfectivo(total, recibido)];
        montoPagado = total;
        saldoPendiente = 0;
      case 'yape':
      case 'plin':
      case 'tarjeta':
      case 'transferencia':
        pagos = [pagoDigital(metodo, total)];
        montoPagado = total;
        saldoPendiente = 0;
      case 'fiado':
        clienteIdVenta = clienteRequerido();
        tipo = 'fiado';
        final inicial = CurrencyUtils.round2(state.pagoInicialFiado);
        if (inicial < 0 || inicial > total) {
          throw ValidationException(
            'El pago inicial del fiado debe estar entre 0 y el total',
          );
        }
        montoPagado = inicial;
        saldoPendiente = CurrencyUtils.round2(total - inicial);
        pagos = inicial > 0 ? [pagoEfectivo(inicial, inicial)] : const [];
      case 'mixto':
        final efe = CurrencyUtils.round2(state.mixtoEfectivo);
        final dig = CurrencyUtils.round2(state.mixtoDigital);
        final suma = CurrencyUtils.round2(efe + dig);
        if (suma <= 0) {
          throw ValidationException(
            'Ingresa al menos un monto en el pago mixto',
          );
        }
        if (suma > total) {
          throw ValidationException('La suma mixta supera el total');
        }
        pagos = [
          if (efe > 0) pagoEfectivo(efe, efe),
          if (dig > 0) pagoDigital('yape', dig),
        ];
        montoPagado = suma;
        saldoPendiente = CurrencyUtils.round2(total - suma);
        if (saldoPendiente > 0.01) {
          tipo = 'fiado';
          clienteIdVenta = clienteRequerido();
        }
      default:
        throw ValidationException('Método de pago no soportado: $metodo');
    }

    final vueltoTotal = pagos.fold<double>(0, (a, p) => a + p.vuelto);

    return Venta(
      folio: folio,
      tipo: tipo,
      clienteId: clienteIdVenta,
      cajaId: cajaId,
      usuarioId: usuarioId,
      subtotal: CurrencyUtils.round2(state.subtotal),
      descuento: CurrencyUtils.round2(state.descuento),
      impuesto: state.impuesto,
      total: total,
      metodoPago: metodo,
      montoPagado: CurrencyUtils.round2(montoPagado),
      saldoPendiente: CurrencyUtils.round2(saldoPendiente),
      vuelto: CurrencyUtils.round2(vueltoTotal),
      estado: 'completada',
      sincronizado: false,
      fecha: fecha,
      items: items,
      pagos: pagos,
    );
  }
}

/// Estado del carrito/cobro del POS.
final posCartProvider = NotifierProvider<PosCartNotifier, PosState>(
  PosCartNotifier.new,
);

/// Datasource de carritos pausados (Fase 3.3) sobre la misma conexión.
final carritoPausadoDatasourceProvider = Provider<CarritoPausadoDatasource>((
  ref,
) {
  return CarritoPausadoDatasource(ref.watch(appDatabaseProvider));
});

/// Carritos pausados (badge del POS + panel retomar/eliminar).
final carritosPausadosProvider = FutureProvider<List<CarritoPausado>>((ref) {
  return ref.watch(carritoPausadoDatasourceProvider).listar();
});
