import 'package:equatable/equatable.dart';

/// Entidad de dominio: usuario del sistema (fila de la tabla `usuarios`).
///
/// Roles: `admin` (gestión total: usuarios, backup, ajustes de stock)
/// y `cajero` (operación POS/caja/inventario diario).
///
/// El PIN nunca viaja en la entidad: se recibe como argumento en los
/// casos de uso de escritura y se hashea en la capa data.
class Usuario extends Equatable {
  final int? id;
  final String username;
  final String rol; // 'admin' | 'cajero'
  final bool activo;
  final DateTime? createdAt;

  const Usuario({
    this.id,
    required this.username,
    this.rol = 'cajero',
    this.activo = true,
    this.createdAt,
  });

  /// Roles válidos del sistema (orden de presentación).
  static const List<String> roles = ['admin', 'cajero'];

  bool get esAdmin => rol == 'admin';

  Usuario copyWith({
    int? id,
    String? username,
    String? rol,
    bool? activo,
    DateTime? createdAt,
  }) {
    return Usuario(
      id: id ?? this.id,
      username: username ?? this.username,
      rol: rol ?? this.rol,
      activo: activo ?? this.activo,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [id, username, rol, activo, createdAt];
}
