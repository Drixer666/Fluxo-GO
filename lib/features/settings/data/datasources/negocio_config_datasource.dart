import 'package:drift/drift.dart';

import 'package:fluxo_go/database/app_database.dart' as db;
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';

/// Persistencia de la configuración del negocio sobre la tabla
/// `configuracion` (clave/valor) de Drift.
///
/// La tabla ya entra en la sincronización (es la primera del orden de
/// push): cada `insertOnConflictUpdate` pasa por los triggers de la
/// `sync_queue` y sube a Supabase en el siguiente ciclo — sin tocar el
/// motor de sync.
class NegocioConfigDatasource {
  NegocioConfigDatasource(this._database);

  final db.AppDatabase _database;

  static const String kNombre = 'negocio_nombre';
  static const String kSimbolo = 'negocio_moneda_simbolo';
  static const String kCodigo = 'negocio_moneda_codigo';
  static const String kTelefono = 'negocio_telefono';
  static const String kLogoRuta = 'negocio_logo_ruta';
  static const String kOnboarding = 'onboarding_completado';

  /// Lee la configuración vigente (valores por defecto si nunca se guardó).
  Future<NegocioConfig> leer() async {
    final rows = await _database.select(_database.configuracion).get();
    final mapa = <String, String>{
      for (final r in rows) r.clave: r.valor,
    };
    String? v(String clave) {
      final valor = mapa[clave]?.trim();
      return (valor == null || valor.isEmpty) ? null : valor;
    }

    return NegocioConfig(
      nombre: v(kNombre) ?? '',
      simboloMoneda: v(kSimbolo) ?? 'S/',
      codigoMoneda: v(kCodigo) ?? 'PEN',
      telefono: v(kTelefono) ?? '',
      logoRuta: v(kLogoRuta),
      configurada: mapa[kOnboarding] == '1',
    );
  }

  /// Guarda todos los campos y (por defecto) marca el onboarding como
  /// completado — es lo que apaga la pantalla inicial.
  Future<void> guardar(NegocioConfig config, {bool marcarConfigurada = true}) async {
    await _upsert(kNombre, config.nombre.trim());
    await _upsert(kSimbolo, config.simboloMoneda.trim());
    await _upsert(kCodigo, config.codigoMoneda.trim());
    await _upsert(kTelefono, config.telefono.trim());
    await _upsert(kLogoRuta, config.logoRuta ?? '');
    if (marcarConfigurada) {
      await _upsert(kOnboarding, '1');
    }
  }

  /// Marca el onboarding como visto sin tocar el resto (botón "Omitir":
  /// la configuración queda editable después en Ajustes).
  Future<void> marcarConfigurada() => _upsert(kOnboarding, '1');

  Future<void> _upsert(String clave, String valor) {
    return _database.into(_database.configuracion).insertOnConflictUpdate(
          db.ConfiguracionCompanion(
            clave: Value(clave),
            valor: Value(valor),
          ),
        );
  }
}
