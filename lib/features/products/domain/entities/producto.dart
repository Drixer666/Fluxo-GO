import 'package:equatable/equatable.dart';

/// Entidad de dominio: producto del catálogo.
///
/// Espejo de la tabla `productos` de Drift. No depende de Flutter ni Drift;
/// se mapea desde/hacia la fila de base de datos en la capa data.
///
/// - `codigoBarras` actúa como SKU/código de barras (único en BD).
/// - `stockActual` puede quedar negativo tras una venta: eso se maneja
///   en Ventas con `stockNegativo` por ítem, sin bloquear el cobro.
class Producto extends Equatable {
  final int? id;
  final String codigoBarras;
  final String nombre;
  final String? descripcion;
  final double precioCosto;
  final double precioVenta;
  final double stockActual;
  final double stockMinimo;
  final int? categoriaId;
  final String unidadMedida;
  final bool permiteDecimales;
  final bool esFavorito;
  final int? proveedorId;
  final bool controlaVencimiento;
  final DateTime? fechaVencimiento;
  final bool activo;
  final int version;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const Producto({
    this.id,
    required this.codigoBarras,
    required this.nombre,
    this.descripcion,
    this.precioCosto = 0,
    required this.precioVenta,
    this.stockActual = 0,
    this.stockMinimo = 0,
    this.categoriaId,
    this.unidadMedida = 'und',
    this.permiteDecimales = false,
    this.esFavorito = false,
    this.proveedorId,
    this.controlaVencimiento = false,
    this.fechaVencimiento,
    this.activo = true,
    this.version = 1,
    this.createdAt,
    this.updatedAt,
  });

  /// Stock bajo mínimo (alerta visual en catálogo/POS, no bloqueante).
  bool get stockBajo => stockActual <= stockMinimo;

  /// Alias histórico de [unidadMedida] (compat. de lecturas existentes).
  String get unidad => unidadMedida;

  Producto copyWith({
    int? id,
    String? codigoBarras,
    String? nombre,
    String? descripcion,
    double? precioCosto,
    double? precioVenta,
    double? stockActual,
    double? stockMinimo,
    int? categoriaId,
    String? unidadMedida,
    bool? permiteDecimales,
    bool? esFavorito,
    int? proveedorId,
    bool? controlaVencimiento,
    DateTime? fechaVencimiento,
    bool? activo,
    int? version,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Producto(
      id: id ?? this.id,
      codigoBarras: codigoBarras ?? this.codigoBarras,
      nombre: nombre ?? this.nombre,
      descripcion: descripcion ?? this.descripcion,
      precioCosto: precioCosto ?? this.precioCosto,
      precioVenta: precioVenta ?? this.precioVenta,
      stockActual: stockActual ?? this.stockActual,
      stockMinimo: stockMinimo ?? this.stockMinimo,
      categoriaId: categoriaId ?? this.categoriaId,
      unidadMedida: unidadMedida ?? this.unidadMedida,
      permiteDecimales: permiteDecimales ?? this.permiteDecimales,
      esFavorito: esFavorito ?? this.esFavorito,
      proveedorId: proveedorId ?? this.proveedorId,
      controlaVencimiento: controlaVencimiento ?? this.controlaVencimiento,
      fechaVencimiento: fechaVencimiento ?? this.fechaVencimiento,
      activo: activo ?? this.activo,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    codigoBarras,
    nombre,
    descripcion,
    precioCosto,
    precioVenta,
    stockActual,
    stockMinimo,
    categoriaId,
    unidadMedida,
    permiteDecimales,
    esFavorito,
    activo,
    version,
    createdAt,
    updatedAt,
  ];
}
