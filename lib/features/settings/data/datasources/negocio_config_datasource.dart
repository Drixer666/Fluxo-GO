import 'dart:io';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const String kNombreUsuario = 'negocio_nombre_usuario';
  static const String kSimbolo = 'negocio_moneda_simbolo';
  static const String kCodigo = 'negocio_moneda_codigo';
  static const String kTelefono = 'negocio_telefono';
  static const String kLogoRuta = 'negocio_logo_ruta';
  static const String kOnboarding = 'onboarding_completado';

  /// Fase 6.2 — referencia REMOTA del logo en Supabase Storage (bucket
  /// privado `logos`, ruta `{uid}/logo{ext}`). Clave sincronizada de
  /// `configuracion`: cualquier dispositivo del dueño la lee y baja su
  /// propia copia local.
  static const String kLogoStoragePath = 'negocio_logo_storage_path';

  /// Claves LOCALES por dispositivo (SharedPreferences — no se
  /// sincronizan, mismo patrón que la config de la impresora): ruta del
  /// logo bajado de la nube y marca de qué ruta remota ya se bajó aquí.
  static const String kPrefsLogoNubeRuta = 'logo_nube_ruta';
  static const String kPrefsLogoNubeStorage = 'logo_nube_storage_path';

  /// Lee la configuración vigente (valores por defecto si nunca se guardó).
  Future<NegocioConfig> leer() async {
    final rows = await _database.select(_database.configuracion).get();
    final mapa = <String, String>{for (final r in rows) r.clave: r.valor};
    String? v(String clave) {
      final valor = mapa[clave]?.trim();
      return (valor == null || valor.isEmpty) ? null : valor;
    }

    // Logo vigente en ESTE equipo (Fase 6.2): la ruta registrada viaja
    // sincronizada y puede ser de otro dispositivo; si no existe aquí,
    // se usa el logo bajado de Supabase Storage (ruta local por
    // dispositivo, en SharedPreferences — mismo patrón que la config de
    // la impresora). Si ninguno existe, se devuelve la registrada
    // (posiblemente inválida: el ticket la omite con seguridad).
    final logoRuta = await _logoRutaVigente(v(kLogoRuta));

    return NegocioConfig(
      nombre: v(kNombre) ?? '',
      nombreUsuario: v(kNombreUsuario) ?? '',
      simboloMoneda: v(kSimbolo) ?? 'S/',
      codigoMoneda: v(kCodigo) ?? 'PEN',
      telefono: v(kTelefono) ?? '',
      logoRuta: logoRuta,
      configurada: mapa[kOnboarding] == '1',
    );
  }

  /// Resuelve la ruta del logo válida en este equipo: registrada (si el
  /// archivo existe) o la bajada de la nube; si no hay ninguna, la
  /// registrada tal cual (los consumidores toleran rutas inexistentes).
  static Future<String?> _logoRutaVigente(String? registrada) async {
    if (registrada != null &&
        registrada.isNotEmpty &&
        await File(registrada).exists()) {
      return registrada;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final nube = prefs.getString(kPrefsLogoNubeRuta);
      if (nube != null && nube.isNotEmpty && await File(nube).exists()) {
        return nube;
      }
    } catch (_) {
      // Preferences ilegibles: se degrada a la registrada.
    }
    return registrada;
  }

  /// Ruta REMOTA (Supabase Storage) del logo del negocio: clave
  /// sincronizada `negocio_logo_storage_path` (Fase 6.2). Independiente
  /// del dispositivo: es la referencia que cada equipo usa para bajar su
  /// copia local.
  Future<String?> leerRutaLogoStorage() async {
    final row = await (_database.select(
      _database.configuracion,
    )..where((t) => t.clave.equals(kLogoStoragePath))).getSingleOrNull();
    final valor = row?.valor.trim();
    return (valor == null || valor.isEmpty) ? null : valor;
  }

  Future<void> guardarRutaLogoStorage(String? ruta) =>
      _upsert(kLogoStoragePath, ruta ?? '');

  /// Guarda todos los campos y (por defecto) marca el onboarding como
  /// completado — es lo que apaga la pantalla inicial.
  Future<void> guardar(
    NegocioConfig config, {
    bool marcarConfigurada = true,
  }) async {
    await _upsert(kNombre, config.nombre.trim());
    await _upsert(kNombreUsuario, config.nombreUsuario.trim());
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
    return _database
        .into(_database.configuracion)
        .insertOnConflictUpdate(
          db.ConfiguracionCompanion(clave: Value(clave), valor: Value(valor)),
        );
  }
}
