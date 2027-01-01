import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart'; // debugPrint (vía re-export de foundation)

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';
import 'package:fluxo_go/features/sync/domain/repositories/sync_repository.dart';

/// Disparadores del sync offline-first (Paso 28):
/// * tras iniciar sesión por email OTP (vinculación o ciclo normal);
/// * al reanudar la app (`AppLifecycleState.resumed`);
/// * al recuperar conexión (`connectivity_plus`);
/// * debounce tras cambios locales: temporizador cada 20 s que revisa
///   la cola (los triggers locales encolan solos — no hay hooks de
///   escritura en los repositorios y así se evita tocarlos);
/// * manual (Ajustes / indicador del shell) vía [sincronizarAhora].
///
/// El mutex real vive en [SyncRepository.sincronizar] (nunca hay dos
/// ciclos paralelos, aunque los disparadores se solapen).
class SyncService with WidgetsBindingObserver {
  SyncService(this._repo, this._auth);

  final SyncRepository _repo;
  final AuthRepository _auth;

  StreamSubscription<EstadoSesion>? _subAuth;
  StreamSubscription<List<ConnectivityResult>>? _subRed;
  Timer? _timer;
  bool _attached = false;

  void attach() {
    if (_attached || !SupabaseConfig.isConfigured) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
    _subAuth = _auth.cambios.listen(_onAuth);
    _subRed = Connectivity().onConnectivityChanged.listen(_onRed);
    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_checkPendientes()),
    );
    // Estado inicial (sesión persistida de una sesión anterior).
    unawaited(_onAuthAsync(_auth.estadoActual));
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    WidgetsBinding.instance.removeObserver(this);
    _subAuth?.cancel();
    _subRed?.cancel();
    _timer?.cancel();
  }

  void _onAuth(EstadoSesion sesion) => unawaited(_onAuthAsync(sesion));

  Future<void> _onAuthAsync(EstadoSesion sesion) async {
    if (!sesion.autenticado) return;
    try {
      final modo = await _repo.modoVinculacion();
      switch (modo) {
        case ModoVinculacion.pullAutomatico:
          // Drift vacío: pull completo automático (la nube manda).
          await _repo.vincular(subirLocales: false);
        case ModoVinculacion.confirmarSubida:
          // Hay datos locales: la UI pregunta (subir / solo bajar / luego).
          await _repo.marcarVinculacionPendiente();
        case ModoVinculacion.noRequerida:
          await _trySync();
      }
    } catch (e) {
      debugPrint('SyncService: al autenticar falló: $e');
    }
  }

  void _onRed(List<ConnectivityResult> resultados) {
    final online = resultados.isNotEmpty &&
        !resultados.contains(ConnectivityResult.none);
    if (online && _auth.userIdActual != null) unawaited(_trySync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _auth.userIdActual != null) {
      unawaited(_trySync());
    }
  }

  /// Debounce de cambios locales: si hay pendientes en cola y hay red,
  /// sincronizar (los trigger locales encolan solos).
  Future<void> _checkPendientes() async {
    if (_auth.userIdActual == null) return;
    try {
      if (await _repo.pendientesCount() > 0) await _trySync();
    } catch (e) {
      debugPrint('SyncService: checkPendientes falló: $e');
    }
  }

  Future<void> _trySync() async {
    if (!SupabaseConfig.isConfigured) return;
    if (_auth.userIdActual == null) return;
    try {
      final con = await Connectivity().checkConnectivity();
      final online =
          con.isNotEmpty && !con.contains(ConnectivityResult.none);
      if (!online) {
        await _repo.marcarSinConexion();
        return;
      }
      await _repo.sincronizar();
    } catch (e) {
      debugPrint('SyncService: _trySync falló: $e');
    }
  }

  /// Disparador manual (Ajustes → "Sincronizar ahora"; indicador del
  /// shell). Respeta el mutex del repositorio.
  Future<void> sincronizarAhora() => _trySync();

  /// Vinculación confirmada por el dueño desde la UI.
  Future<void> vincularManual({required bool subirLocales}) =>
      _repo.vincular(subirLocales: subirLocales);
}
