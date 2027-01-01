import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';
import 'package:fluxo_go/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:fluxo_go/features/auth/domain/usecases/enviar_codigo_login.dart';
import 'package:fluxo_go/features/auth/domain/usecases/verificar_codigo_login.dart';

/// Repositorio de autenticación del dueño (email OTP → Supabase).
///
/// Singleton de contenedor: una sola escucha de `onAuthStateChange`.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repo = AuthRepositoryImpl();
  ref.onDispose(repo.dispose);
  return repo;
});

/// Estado de sesión reactivo (modo local / código enviado / autenticado
/// / cargando / error).
final authStateProvider = StateNotifierProvider<AuthNotifier, EstadoSesion>((
  ref,
) {
  return AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(enviarCodigoLoginProvider),
    ref.watch(verificarCodigoLoginProvider),
  );
});

/// Caso de uso: enviar el código OTP al correo.
final enviarCodigoLoginProvider = Provider<EnviarCodigoLogin>((ref) {
  return EnviarCodigoLogin(ref.watch(authRepositoryProvider));
});

/// Caso de uso: verificar el código OTP.
final verificarCodigoLoginProvider = Provider<VerificarCodigoLogin>((ref) {
  return VerificarCodigoLogin(ref.watch(authRepositoryProvider));
});

class AuthNotifier extends StateNotifier<EstadoSesion> {
  AuthNotifier(this._repo, this._enviar, this._verificar)
    : super(_repo.estadoActual) {
    _sub = _repo.cambios.listen((estado) {
      if (_activo) state = estado;
    });
  }

  final AuthRepository _repo;
  final EnviarCodigoLogin _enviar;
  final VerificarCodigoLogin _verificar;
  StreamSubscription<EstadoSesion>? _sub;
  bool _activo = true;

  @override
  void dispose() {
    _activo = false;
    _sub?.cancel();
    super.dispose();
  }

  /// Envía el código de 6 dígitos al correo. El estado (cargando /
  /// codigoEnviado / error) llega por el stream del repositorio.
  Future<bool> enviarCodigo(String email) async {
    try {
      await _enviar(email);
      return true;
    } catch (_) {
      // El repositorio ya emitió el estado con el mensaje amigable.
      return false;
    }
  }

  /// Verifica el código tecleado. `true` solo si la sesión quedó viva
  /// (`autenticado`); si el código falla, el estado queda en
  /// `codigoEnviado` con `error` para reintentar en el acto.
  Future<bool> verificarCodigo(String email, String codigo) async {
    try {
      final estado = await _verificar(email, codigo);
      return estado.autenticado;
    } catch (_) {
      return false;
    }
  }

  /// Vuelve del paso del código al correo (botón "Cambiar correo").
  Future<void> cancelarEnvio() => _repo.cancelarEnvio();

  Future<void> logout() => _repo.cerrarSesion();
}
