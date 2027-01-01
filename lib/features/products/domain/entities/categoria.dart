/// Categoría del catálogo (Fase 3.2): agrupa productos para los chips
/// del POS. `orden` define el orden de los chips.
class Categoria {
  const Categoria({
    this.id,
    required this.nombre,
    this.colorHex,
    this.activo = true,
    this.orden = 0,
  });

  final int? id;
  final String nombre;
  final String? colorHex;
  final bool activo;
  final int orden;
}
