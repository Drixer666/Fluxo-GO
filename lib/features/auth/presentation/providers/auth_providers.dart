import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';
import 'package:fluxo_go/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:fluxo_go/features/auth/domain/usecases/iniciar_sesion_google.dart';

/// Repositorio de autenticación del dueño (Google → Supabase).
///
/// Singleton de contenedor: una sola escucha de `onAuthStateChange`.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repo = AuthRepositoryImpl();
  ref.onDispose(repo.disposeParaTest);
  return repo;
});

/// Estado de sesión reactivo (modo local / autenticado / cargando / error).
final authStateProvider = StateNotifierProvider<AuthNotifier, EstadoSesion>((
  ref,
) {
  return AuthNotifier(ref.watch(authRepositoryProvider));
});

/// Caso de uso: iniciar sesión con Google.
final iniciarSesionGoogleProvider = Provider<IniciarSesionGoogle>((ref) {
  return IniciarSesionGoogle(ref.watch(authRepositoryProvider));
});

class AuthNotifier extends StateNotifier<EstadoSesion> {
  AuthNotifier(this._repo) : super(_repo.estadoActual) {
    _sub = _repo.cambios.listen((estado) {
      if (_activo) state = estado;
    });
  }

  final AuthRepository _repo;
  StreamSubscription<EstadoSesion>? _sub;
  bool _activo = true;

  @override
  void dispose() {
    _activo = false;
    _sub?.cancel();
    super.dispose();
  }

  /// Dispara el login interactivo; el estado `autenticado` llega por el
  /// stream del repositorio (no se muta a mano parano desincronizar).
  Future<void> loginGoogle() async {
    state = _repo.estadoActual.copyWith(estado: EstadoSesionEnum.cargando);
    try {
      await _repo.iniciarSesionGoogle();
    } catch (_) {
      // El repositorio ya emitió `error` con el mensaje amigable.
    }
  }

  Future<void> logout() => _repo.cerrarSesion();
}
