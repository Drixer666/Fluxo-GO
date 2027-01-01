import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/features/settings/data/datasources/negocio_config_datasource.dart';

/// Logo del negocio en Supabase Storage (Fase 6.2).
///
/// Bucket privado `logos` con políticas por `auth.uid()` (migración
/// 005): cada dueño sube/baja SOLO bajo su carpeta `{uid}/`. Flujo:
/// 1. Al guardar el logo en Datos del negocio → [subirLogoLocal] sube
///    la copia y guarda la referencia remota
///    (`negocio_logo_storage_path`, clave sincronizada).
/// 2. En OTRO dispositivo, tras cada ciclo de sync →
///    [refrescarDesdeNube] baja el archivo a almacenamiento local (ruta
///    determinista por dispositivo) y lo anota en SharedPreferences.
///
/// Todo es tolerante a fallos: sin sesión, sin red o bucket ilegible →
/// `null` y la app sigue funcionando con el logo local (el ticket omite
/// el logo con seguridad si la ruta no existe). Nunca lanza.
class LogoStorageService {
  LogoStorageService(this._datasource);

  final NegocioConfigDatasource _datasource;

  /// Bucket privado (políticas por uid en la migración 005).
  static const String bucket = 'logos';

  SupabaseClient? get _client {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null; // Supabase aún no inicializado en esta build.
    }
  }

  /// Sube el logo local a `{uid}/logo{ext}` (upsert) y devuelve la ruta
  /// remota; `null` si no hay sesión/Supabase, el archivo no existe, el
  /// tipo no es imagen permitida o la subida falla (nunca lanza).
  Future<String?> subirLogoLocal(String? rutaLocal) async {
    try {
      if (rutaLocal == null || rutaLocal.isEmpty) return null;
      final client = _client;
      final uid = client?.auth.currentUser?.id;
      if (client == null || uid == null) return null;
      final archivo = File(rutaLocal);
      if (!await archivo.exists()) return null;
      final ext = p.extension(rutaLocal).toLowerCase();
      final mime = switch (ext) {
        '.png' => 'image/png',
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.webp' => 'image/webp',
        _ => null,
      };
      if (mime == null) return null; // el bucket solo acepta imágenes
      final bytes = await archivo.readAsBytes();
      await client.storage
          .from(bucket)
          .uploadBinary(
            '$uid/logo$ext',
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      return '$uid/logo$ext';
    } catch (e) {
      debugPrint('LogoStorageService.subirLogoLocal falló: $e');
      return null;
    }
  }

  /// Baja el logo remoto a `logo_nube{ext}` (almacenamiento local, ruta
  /// determinista) cuando la referencia sincronizada cambió respecto a
  /// la última bajada de este dispositivo. Devuelve la ruta local o
  /// `null` (nunca lanza). No toca `negocio_logo_ruta` (clave
  /// sincronizada): la resolución por dispositivo vive en
  /// [NegocioConfigDatasource.leer].
  Future<String?> refrescarDesdeNube() async {
    try {
      final client = _client;
      final uid = client?.auth.currentUser?.id;
      if (client == null || uid == null) return null;
      final rutaRemota = await _datasource.leerRutaLogoStorage();
      if (rutaRemota == null || rutaRemota.isEmpty) return null;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(NegocioConfigDatasource.kPrefsLogoNubeStorage) ==
          rutaRemota) {
        return null; // ya bajado en este dispositivo.
      }
      final bytes = await client.storage.from(bucket).download(rutaRemota);
      final dir = await getApplicationDocumentsDirectory();
      final ext = p.extension(rutaRemota);
      final destino = File(
        p.join(dir.path, 'logo_nube${ext.isEmpty ? '.png' : ext}'),
      );
      await destino.writeAsBytes(bytes, flush: true);
      await prefs.setString(
        NegocioConfigDatasource.kPrefsLogoNubeRuta,
        destino.path,
      );
      await prefs.setString(
        NegocioConfigDatasource.kPrefsLogoNubeStorage,
        rutaRemota,
      );
      return destino.path;
    } catch (e) {
      debugPrint('LogoStorageService.refrescarDesdeNube falló: $e');
      return null;
    }
  }
}
