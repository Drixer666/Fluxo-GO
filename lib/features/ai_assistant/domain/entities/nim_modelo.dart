/// Modelo disponible en NVIDIA NIM (catálogo de `GET /v1/models`).
///
/// El id es el identificador exacto que viaja en `chat/completions`
/// (p. ej. `meta-llama/llama-3.1-70b-instruct`). El proveedor se deriva
/// del prefijo antes de la primera `/` para poder filtrar el catálogo.
class NimModelo {
  const NimModelo({required this.id, this.displayName});

  factory NimModelo.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final display = (json['display_name'] as String?)?.trim();
    return NimModelo(
      id: id,
      displayName: (display == null || display.isEmpty) ? null : display,
    );
  }

  final String id;
  final String? displayName;

  /// Parte tras la última `/` (nombre corto para badges y listas).
  String get nombreCorto {
    final idx = id.lastIndexOf('/');
    return idx >= 0 && idx < id.length - 1 ? id.substring(idx + 1) : id;
  }

  /// Prefijo antes de la primera `/` (agrupa por proveedor en el buscador).
  String get proveedor {
    final idx = id.indexOf('/');
    return idx > 0 ? id.substring(0, idx) : 'nvidia';
  }

  /// Filtro del buscador por nombre corto, id completo o proveedor.
  bool coincide(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return id.toLowerCase().contains(q) ||
        nombreCorto.toLowerCase().contains(q) ||
        proveedor.toLowerCase().contains(q) ||
        (displayName?.toLowerCase().contains(q) ?? false);
  }

  @override
  String toString() => id;
}
