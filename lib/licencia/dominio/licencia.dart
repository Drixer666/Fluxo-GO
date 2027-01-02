/// Plan de licencia del negocio (espejo de `public.licencias` en Supabase).
///
/// La vigencia se decide con la hora del servidor que devuelve
/// `estado_licencia_app()`; [horaServidor] viaja en cada consulta para
/// que el reloj del celular no pueda usarse para congelar una prueba.
class Licencia {
  const Licencia({
    required this.plan,
    required this.activa,
    required this.prueba,
    required this.diasGracia,
    required this.maxDispositivos,
    this.pagadoHasta,
    this.horaServidor,
    this.negocio = '',
    this.telefono,
    this.relojSospechoso = false,
  });

  /// `basico` | `pro` | `negocio` (cualquier otro valor se muestra tal cual).
  final String plan;
  final bool activa;
  final bool prueba;
  final int diasGracia;
  final int maxDispositivos;

  /// Fecha de corte (date en Postgres → medianoche UTC).
  final DateTime? pagadoHasta;

  /// Hora del servidor al consultar (referencia de verdad).
  final DateTime? horaServidor;

  final String negocio;
  final String? telefono;

  /// true si el reloj del dispositivo retrocedió respecto al último sello
  /// conocido (posible manipulación para congelar la prueba).
  final bool relojSospechoso;

  bool get esBasico => plan == 'basico';
  bool get esPro => plan == 'pro';
  bool get esNegocio => plan == 'negocio';

  String get planEtiqueta {
    switch (plan) {
      case 'basico':
        return 'Básico';
      case 'pro':
        return 'Pro';
      case 'negocio':
        return 'Negocio';
      default:
        return plan.isEmpty ? '—' : plan;
    }
  }

  /// La fecha de pago ya pasó pero los días de gracia mantienen activa la
  /// licencia (banner naranja).
  bool get enGracia {
    final f = pagadoHasta;
    if (f == null) return false;
    final hoy = DateTime.now();
    final dHoy = DateTime(hoy.year, hoy.month, hoy.day);
    final dFin = DateTime(f.year, f.month, f.day);
    final dGracia = dFin.add(Duration(days: diasGracia));
    return dHoy.isAfter(dFin) && !dHoy.isAfter(dGracia);
  }

  /// Días naturales que restan hasta [pagadoHasta], calculados contra la
  /// hora del servidor cuando existe (si no, contra el reloj local).
  int? get diasRestantes {
    final fin = pagadoHasta;
    if (fin == null) return null;
    final ref = horaServidor ?? DateTime.now();
    final hoy = DateTime(ref.year, ref.month, ref.day);
    final vence = DateTime(fin.year, fin.month, fin.day);
    return vence.difference(hoy).inDays;
  }

  Licencia copiarCon({bool? relojSospechoso, bool? activa}) {
    return Licencia(
      plan: plan,
      activa: activa ?? this.activa,
      prueba: prueba,
      diasGracia: diasGracia,
      maxDispositivos: maxDispositivos,
      pagadoHasta: pagadoHasta,
      horaServidor: horaServidor,
      negocio: negocio,
      telefono: telefono,
      relojSospechoso: relojSospechoso ?? this.relojSospechoso,
    );
  }

  factory Licencia.fromJson(Map<String, dynamic> json) {
    DateTime? fecha(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString())?.toLocal();
    }

    return Licencia(
      plan: (json['plan'] ?? '').toString(),
      pagadoHasta: fecha(json['pagado_hasta']),
      diasGracia: (json['dias_gracia'] as num?)?.toInt() ?? 0,
      maxDispositivos: (json['max_dispositivos'] as num?)?.toInt() ?? 1,
      activa: json['activa'] == true,
      horaServidor: fecha(json['hora_servidor']),
      negocio: (json['negocio'] ?? '').toString(),
      telefono: json['telefono']?.toString(),
      prueba: json['prueba'] == true,
    );
  }
}
