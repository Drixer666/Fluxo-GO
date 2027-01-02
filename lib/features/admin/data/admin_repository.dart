import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';

/// Licencia vista por el panel de administración (fila de
/// `public.licencias` tal como la devuelve `admin_listar_licencias`).
class LicenciaAdmin {
  const LicenciaAdmin({
    required this.id,
    required this.userId,
    required this.negocio,
    required this.plan,
    required this.maxDispositivos,
    required this.pagadoHasta,
    required this.diasGracia,
    this.telefono,
    this.notas,
  });

  final String id;
  final String userId;
  final String negocio;
  final String plan;
  final int maxDispositivos;
  final DateTime? pagadoHasta;
  final int diasGracia;
  final String? telefono;
  final String? notas;

  DateTime? get _hoy => DateTime.now();

  /// 'activa' | 'gracia' | 'vencida' (cálculo de presentación en el
  /// celular del dueño; la verdad legal sigue en Postgres).
  String get estado {
    final f = pagadoHasta;
    final hoy = _hoy;
    if (f == null || hoy == null) return 'vencida';
    final dHoy = DateTime(hoy.year, hoy.month, hoy.day);
    final dFin = DateTime(f.year, f.month, f.day);
    if (!dHoy.isAfter(dFin)) return 'activa';
    final dGracia = dFin.add(Duration(days: diasGracia));
    if (!dHoy.isAfter(dGracia)) return 'gracia';
    return 'vencida';
  }

  int? get diasParaVencer {
    final f = pagadoHasta;
    final hoy = _hoy;
    if (f == null || hoy == null) return null;
    final dHoy = DateTime(hoy.year, hoy.month, hoy.day);
    final dFin = DateTime(f.year, f.month, f.day);
    return dFin.difference(dHoy).inDays;
  }

  String get planEtiqueta => switch (plan) {
    'basico' => 'Básico',
    'pro' => 'Pro',
    'negocio' => 'Negocio',
    _ => plan,
  };

  static LicenciaAdmin fromJson(Map<String, dynamic> j) => LicenciaAdmin(
    id: '${j['id']}',
    userId: '${j['user_id']}',
    negocio: '${j['negocio'] ?? ''}',
    plan: '${j['plan'] ?? 'basico'}',
    maxDispositivos: (j['max_dispositivos'] as num?)?.toInt() ?? 1,
    pagadoHasta: j['pagado_hasta'] == null
        ? null
        : DateTime.tryParse('${j['pagado_hasta']}'),
    diasGracia: (j['dias_gracia'] as num?)?.toInt() ?? 5,
    telefono: j['telefono_contacto']?.toString(),
    notas: j['notas']?.toString(),
  );
}

class AdminResumen {
  const AdminResumen({
    required this.activos,
    required this.enGracia,
    required this.vencidos,
    required this.ingresosMes,
  });

  final int activos;
  final int enGracia;
  final int vencidos;
  final double ingresosMes;

  factory AdminResumen.fromJson(Map<String, dynamic> j) => AdminResumen(
    activos: (j['activos'] as num?)?.toInt() ?? 0,
    enGracia: (j['en_gracia'] as num?)?.toInt() ?? 0,
    vencidos: (j['vencidos'] as num?)?.toInt() ?? 0,
    ingresosMes: (j['ingresos_mes'] as num?)?.toDouble() ?? 0,
  );
}

/// Acceso a las funciones `admin_*` (SECURITY DEFINER + es_admin en DB).
class AdminRepository {
  AdminRepository();

  SupabaseClient? get _cliente {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<bool> esAdmin() async {
    final c = _cliente;
    if (c == null) return false;
    try {
      final r = await c.rpc('es_admin');
      return r == true;
    } catch (e) {
      debugPrint('AdminRepository.esAdmin: $e');
      return false;
    }
  }

  Future<AdminResumen> resumen() async {
    final c = _cliente;
    if (c == null)
      return const AdminResumen(
        activos: 0,
        enGracia: 0,
        vencidos: 0,
        ingresosMes: 0,
      );
    final r = await c.rpc('admin_resumen');
    final fila = (r is List && r.isNotEmpty)
        ? Map<String, dynamic>.from(r.first as Map)
        : <String, dynamic>{};
    return AdminResumen.fromJson(fila);
  }

  Future<List<LicenciaAdmin>> listar() async {
    final c = _cliente;
    if (c == null) return const [];
    final r = await c.rpc('admin_listar_licencias');
    if (r is! List) return const [];
    return r
        .map((e) => LicenciaAdmin.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<String> crear({
    required String email,
    required String negocio,
    required String plan,
    required int meses,
  }) async {
    final c = _cliente;
    if (c == null) throw StateError('Supabase no configurado');
    return '${await c.rpc('admin_crear_licencia', params: {'p_email': email.trim(), 'p_negocio': negocio.trim(), 'p_plan': plan, 'p_meses': meses})}';
  }

  Future<void> renovar(
    String id,
    int meses, {
    double? monto,
    String? metodo,
  }) async {
    final c = _cliente;
    if (c == null) throw StateError('Supabase no configurado');
    await c.rpc(
      'admin_renovar',
      params: {
        'p_licencia': id,
        'p_meses': meses,
        'p_monto': monto,
        'p_metodo': metodo,
      },
    );
  }

  Future<void> suspender(String id) async {
    final c = _cliente;
    if (c == null) throw StateError('Supabase no configurado');
    await c.rpc('admin_suspender', params: {'p_licencia': id});
  }

  Future<void> cambiarPlan(String id, String plan, int maxDispositivos) async {
    final c = _cliente;
    if (c == null) throw StateError('Supabase no configurado');
    await c.rpc(
      'admin_cambiar_plan',
      params: {
        'p_licencia': id,
        'p_plan': plan,
        'p_max_dispositivos': maxDispositivos,
      },
    );
  }
}
