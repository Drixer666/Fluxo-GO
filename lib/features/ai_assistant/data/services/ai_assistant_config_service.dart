import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:fluxo_go/core/storage/secure_storage.dart';
import 'package:fluxo_go/features/ai_assistant/data/datasources/nim_client.dart';
import 'package:fluxo_go/features/ai_assistant/domain/entities/nim_modelo.dart';

/// Configuración del Asistente IA (Fase 5): clave de API, modelo
/// seleccionado, caché del catálogo y memoria de soporte de tools.
///
/// Persistencia:
/// - CLAVE → [SecureStorage] (flutter_secure_storage, cifrado del
///   sistema). La clave de compilación `--dart-define=NVIDIA_NIM_API_KEY`
///   es el respaldo; la guardada en el dispositivo tiene prioridad para
///   poder cambiarla o borrarla sin recompilar. NUNCA hardcodeada.
/// - MODELO / CATÁLOGO / MAPA DE TOOLS → shared_preferences (datos no
///   sensibles).
class AiAssistantConfigService {
  const AiAssistantConfigService();

  static const String kClaveSegura = 'nim_api_key';
  static const String kPrefModelo = 'nim_modelo_id';
  static const String kPrefCatalogo = 'nim_catalogo_json';
  static const String kPrefCatalogoFecha = 'nim_catalogo_fecha_ms';
  static const String kPrefToolsMap = 'nim_tools_map';

  /// Clave empaquetada en build (vacía si no se pasó el dart-define).
  static const String claveBuild = String.fromEnvironment('NVIDIA_NIM_API_KEY');

  bool get hayClaveBuild => claveBuild.isNotEmpty;

  // --- Clave API (secure storage) ---------------------------------------

  Future<String?> claveGuardada() => SecureStorage().read(kClaveSegura);

  Future<void> guardarClave(String clave) =>
      SecureStorage().write(kClaveSegura, clave.trim());

  Future<void> borrarClave() => SecureStorage().delete(kClaveSegura);

  /// Clave efectiva: la guardada en el dispositivo si existe; si no, la
  /// de compilación; `null` si no hay ninguna (asistente desactivado).
  Future<String?> claveEfectiva() async {
    final guardada = await claveGuardada();
    if (guardada != null && guardada.trim().isNotEmpty) {
      return guardada.trim();
    }
    return claveBuild.isEmpty ? null : claveBuild;
  }

  Future<bool> hayClave() async => (await claveEfectiva()) != null;

  /// Cliente listo para usarse, o `null` si no hay clave configurada.
  Future<NimClient?> crearCliente() async {
    final clave = await claveEfectiva();
    if (clave == null) return null;
    return NimClient(apiKey: clave);
  }

  // --- Modelo seleccionado ----------------------------------------------

  Future<String?> modeloSeleccionado() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(kPrefModelo)?.trim();
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> guardarModelo(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kPrefModelo, id.trim());
  }

  // --- Catálogo (caché local) --------------------------------------------

  Future<List<NimModelo>> catalogoCache() async {
    final prefs = await SharedPreferences.getInstance();
    final crudo = prefs.getString(kPrefCatalogo);
    if (crudo == null || crudo.isEmpty) return const [];
    try {
      final decod = jsonDecode(crudo);
      if (decod is! List) return const [];
      return decod
          .whereType<Map<String, dynamic>>()
          .map(NimModelo.fromJson)
          .where((m) => m.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> guardarCatalogo(List<NimModelo> modelos) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kPrefCatalogo,
      jsonEncode(modelos.map((m) => {'id': m.id}).toList()),
    );
    await prefs.setInt(
      kPrefCatalogoFecha,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<DateTime?> fechaActualizacionCatalogo() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(kPrefCatalogoFecha);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  // --- Memoria de soporte de tools (por modelo) ---------------------------

  /// `true`/`false` si ya se sabe si el modelo soporta tool calling;
  /// `null` si todavía no se probó (se intenta y se decide en vivo).
  Future<bool?> toolsSoportadas(String modelo) async {
    final prefs = await SharedPreferences.getInstance();
    final crudo = prefs.getString(kPrefToolsMap);
    if (crudo == null || crudo.isEmpty) return null;
    try {
      final decod = jsonDecode(crudo);
      if (decod is! Map<String, dynamic>) return null;
      final valor = decod[modelo];
      return valor is bool ? valor : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> marcarTools(String modelo, {required bool soporta}) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> mapa = <String, dynamic>{};
    final crudo = prefs.getString(kPrefToolsMap);
    if (crudo != null && crudo.isNotEmpty) {
      try {
        final decod = jsonDecode(crudo);
        if (decod is Map<String, dynamic>) mapa = decod;
      } catch (_) {
        mapa = <String, dynamic>{};
      }
    }
    mapa[modelo] = soporta;
    await prefs.setString(kPrefToolsMap, jsonEncode(mapa));
  }
}
