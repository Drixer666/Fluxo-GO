import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
// hide AuthException: colisiona con el del proyecto (core/errors);
// este archivo lanza SIEMPRE el AuthException local.
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Implementación data del login del dueño: Google Sign-In →
/// `supabase.auth.signInWithIdToken(provider: google, idToken: ...)`.
///
/// Sin `SupabaseConfig.isConfigured` la clase no toca ninguna plataforma:
/// emite [EstadoSesionEnum.noConfigurado] y las operaciones son no-op
/// seguros (la app corre 100% local; el build de CI no lleva defines).
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl() {
    _arrancar();
  }

  final StreamController<EstadoSesion> _cambios =
      StreamController<EstadoSesion>.broadcast();

  EstadoSesion _estado = SupabaseConfig.isConfigured
      ? const EstadoSesion(estado: EstadoSesionEnum.cargando)
      : const EstadoSesion(estado: EstadoSesionEnum.noConfigurado);

  bool _googleInicializado = false;
  StreamSubscription<AuthState>? _subSesion;

  @override
  EstadoSesion get estadoActual => _estado;

  @override
  Stream<EstadoSesion> get cambios => _cambios.stream;

  @override
  String? get userIdActual => _estado.userId;

  void _emitir(EstadoSesion estado) {
    _estado = estado;
    if (!_cambios.isClosed) _cambios.add(estado);
  }

  void _arrancar() {
    if (!SupabaseConfig.isConfigured) return;
    try {
      final client = Supabase.instance.client;
      _subSesion = client.auth.onAuthStateChange.listen(
        (event) {
          final session = event.session;
          if (session == null) {
            _emitir(const EstadoSesion(estado: EstadoSesionEnum.modoLocal));
          } else {
            _emitir(
              EstadoSesion(
                estado: EstadoSesionEnum.autenticado,
                email: session.user.email,
                userId: session.user.id,
              ),
            );
          }
        },
        onError: (Object e) {
          debugPrint('AuthRepository: error en onAuthStateChange: $e');
        },
      );
      // Estado inicial inmediato (sesión persistida o ninguna).
      final session = client.auth.currentSession;
      if (session != null) {
        _emitir(
          EstadoSesion(
            estado: EstadoSesionEnum.autenticado,
            email: session.user.email,
            userId: session.user.id,
          ),
        );
      } else {
        _emitir(const EstadoSesion(estado: EstadoSesionEnum.modoLocal));
      }
    } catch (e) {
      // Supabase.initialize no ocurrió (no debería con isConfigured,
      // pero-defensivo): modo local sin ruido.
      debugPrint('AuthRepository: Supabase no disponible: $e');
      _emitir(
        const EstadoSesion(
          estado: EstadoSesionEnum.modoLocal,
          error: 'Supabase no inicializado',
        ),
      );
    }
  }

  /// `GoogleSignIn.instance.initialize` exactamente una vez por proceso
  /// (requisito del plugin 7.x) antes de cualquier otro método.
  Future<void> _asegurarGoogle() async {
    if (_googleInicializado) return;
    _googleInicializado = true;
    await GoogleSignIn.instance.initialize(
      serverClientId: SupabaseConfig.hasGoogleClientId
          ? SupabaseConfig.googleWebClientId
          : null,
    );
  }

  @override
  Future<EstadoSesion> iniciarSesionGoogle() async {
    if (!SupabaseConfig.isConfigured) {
      throw AuthException(
        'La sincronización no está configurada en esta build '
        '(faltan --dart-define SUPABASE_URL/SUPABASE_ANON_KEY)',
      );
    }
    await _asegurarGoogle();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw AuthException(
          'Google no devolvió idToken (revisa el OAuth client web '
          'y el SHA-1 del keystore en Google Cloud)',
        );
      }
      await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      return _estado;
    } on AuthException {
      rethrow;
    } catch (e) {
      final msg = _mensajeAmigable(e);
      _emitir(
        _estado.copyWith(
          estado: EstadoSesionEnum.error,
          error: msg,
        ),
      );
      throw AuthException(msg);
    }
  }

  @override
  Future<void> cerrarSesion() async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      // signOut exige haber inicializado; si nunca hubo login, no-op.
      if (_googleInicializado) await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('AuthRepository: signOut Google omitido: $e');
    }
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('AuthRepository: signOut Supabase omitido: $e');
    }
    // onAuthStateChange emitirá modoLocal; no-op defensivo por si no:
    _emitir(const EstadoSesion(estado: EstadoSesionEnum.modoLocal));
  }

  String _mensajeAmigable(Object e) {
    final s = e.toString();
    if (s.contains('canceled') || s.contains('cancelled')) {
      return 'Inicio de sesión cancelado';
    }
    if (s.contains('network') || s.contains('SocketException')) {
      return 'Sin conexión: no se pudo contactar a Google/Supabase';
    }
    if (s.length > 160) return 'Error de autenticación (ver logs)';
    return 'Error de autenticación: $s';
  }

  /// Libera la suscripción de sesiones y el controller de estado.
  /// Lo llama el provider (ref.onDispose) al morir el contenedor.
  void dispose() {
    _subSesion?.cancel();
    _cambios.close();
  }
}
