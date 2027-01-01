/// Proveedor de reposición (Fase 4.2): origen agrupado de la lista de
/// pedido («Qué falta reponer»).
class Proveedor {
  const Proveedor({this.id, required this.nombre, this.telefono, this.nota});

  final int? id;
  final String nombre;
  final String? telefono;
  final String? nota;
}
