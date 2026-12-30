import 'package:equatable/equatable.dart';

/// Entidad de dominio: cliente de la tienda.
///
/// Espejo de la tabla `clientes`. `telefono` es nullable y sin UNIQUE:
/// un cliente puede existir sin número (el autoguardado solo deduplica
/// cuando sí hay teléfono).
class Cliente extends Equatable {
  final int? id;
  final String nombre;
  final String? telefono;
  final String? direccion;
  final double creditoDisponible;
  final double deudaTotal;
  final bool activo;
  final DateTime? createdAt;

  const Cliente({
    this.id,
    required this.nombre,
    this.telefono,
    this.direccion,
    this.creditoDisponible = 0,
    this.deudaTotal = 0,
    this.activo = true,
    this.createdAt,
  });

  bool get tieneDeuda => deudaTotal > 0;

  Cliente copyWith({
    int? id,
    String? nombre,
    String? telefono,
    String? direccion,
    double? creditoDisponible,
    double? deudaTotal,
    bool? activo,
    DateTime? createdAt,
  }) {
    return Cliente(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      telefono: telefono ?? this.telefono,
      direccion: direccion ?? this.direccion,
      creditoDisponible: creditoDisponible ?? this.creditoDisponible,
      deudaTotal: deudaTotal ?? this.deudaTotal,
      activo: activo ?? this.activo,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        nombre,
        telefono,
        direccion,
        creditoDisponible,
        deudaTotal,
        activo,
        createdAt,
      ];
}
