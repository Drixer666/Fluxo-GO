import 'dart:async';

import 'package:flutter/foundation.dart';
// hide AuthException: colisiona con el del proyecto (core/errors);
// este archivo lanza SIEMPRE el AuthException local.
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Implementación data del login del dueño: **email OTP de Supabase**
/// (código de 6 dígitos al correo — sin Google Cloud ni OAuth clients).
///
/// Flujo: `signInWithOtp(email)` → el dueño teclea el código →
/// `verifyOTP(email, token, type: OtpType.email)` → sesión viva →
/// `user_id` pasa a gobernar la sincronización (RLS por dueño).
///
/// Sin `SupabaseConfig.isConfigured` la clase no toca la red: emite
/// [EstadoSesionEnum.noConfigurado] y las operaciones son no-op seguros
/// (la app corre 100% local; p. ej. builds de CI sin defines).
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl() {
    _arrancar();
  }

  final StreamController<EstadoSesion> _cambios =
      StreamController<EstadoSesion>.broadcast();

  EstadoSesion _estado = SupabaseConfig.isConfigured
      ? const EstadoSesion(estado: EstadoSesionEnum.cargando)
      : const EstadoSesion(estado: EstadoSesionEnum.noConfigurado);

  StreamSubscription<AuthState>? _subSesion;

  /// Correo con código OTP pendiente de verificación (null si no hay
  /// flujo en curso). Lo usa el listener para no pisar el estado
  /// `codigoEnviado` con eventos `null` de la sesión.
  String? _emailPendiente;

  static final RegExp _reEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _reCodigo = RegExp(r'^\d{6}$');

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
          if (session != null) {
            _emailPendiente = null;
            _emitir(
              EstadoSesion(
                estado: EstadoSesionEnum.autenticado,
                email: session.user.email,
                userId: session.user.id,
              ),
            );
          } else if (_emailPendiente != null) {
            // Flujo OTP en curso: un evento sin sesión NO debe borrar
            // el paso "código enviado".
            _emitir(
              EstadoSesion(
                estado: EstadoSesionEnum.codigoEnviado,
                email: _emailPendiente,
                error: _estado.error,
              ),
            );
          } else {
            _emitir(const EstadoSesion(estado: EstadoSesionEnum.modoLocal));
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
      // Supabase.initialize no ocurrió (defensivo): modo local sin ruido.
      debugPrint('AuthRepository: Supabase no disponible: $e');
      _emitir(
        const EstadoSesion(
          estado: EstadoSesionEnum.modoLocal,
          error: 'Supabase no inicializado',
        ),
      );
    }
  }

  @override
  Future<void> enviarCodigoLogin(String email) async {
    if (!SupabaseConfig.isConfigured) {
      throw AuthException(
        'La sincronización no está configurada en esta build '
        '(faltan --dart-define SUPABASE_URL/SUPABASE_ANON_KEY)',
      );
    }
    final correo = email.trim().toLowerCase();
    if (!_reEmail.hasMatch(correo)) {
      _emitir(
        EstadoSesion(
          estado: EstadoSesionEnum.error,
          email: correo,
          error: 'Escribe un correo válido.',
        ),
      );
      throw AuthException('Escribe un correo válido.');
    }
    _emailPendiente = correo;
    _emitir(EstadoSesion(estado: EstadoSesionEnum.cargando, email: correo));
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: correo,
        shouldCreateUser: true,
      );
      _emitir(
        EstadoSesion(estado: EstadoSesionEnum.codigoEnviado, email: correo),
      );
    } on AuthException {
      rethrow;
    } catch (e) {
      _emailPendiente = null;
      final msg = _mensajeAmigable(e, esEnvio: true);
      _emitir(
        EstadoSesion(estado: EstadoSesionEnum.error, email: correo, error: msg),
      );
      throw AuthException(msg);
    }
  }

  @override
  Future<EstadoSesion> verificarCodigoLogin(String email, String codigo) async {
    if (!SupabaseConfig.isConfigured) {
      throw AuthException(
        'La sincronización no está configurada en esta build '
        '(faltan --dart-define SUPABASE_URL/SUPABASE_ANON_KEY)',
      );
    }
    final correo = email.trim().toLowerCase();
    final token = codigo.trim();
    if (!_reCodigo.hasMatch(token)) {
      _emailPendiente = correo;
      _emitir(
        EstadoSesion(
          estado: EstadoSesionEnum.codigoEnviado,
          email: correo,
          error: 'El código debe tener 6 dígitos.',
        ),
      );
      return _estado;
    }
    _emailPendiente = correo;
    const tipos = <OtpType>[OtpType.email, OtpType.signup, OtpType.magiclink];
    Object? ultimoError;
    for (final tipo in tipos) {
      try {
        final response = await Supabase.instance.client.auth.verifyOTP(
          email: correo,
          token: token,
          type: tipo,
        );
        final user = response.user ?? response.session?.user;
        if (user == null) {
          ultimoError = AuthException(
            'Supabase no devolvio una sesion valida.',
          );
          continue;
        }
        _emailPendiente = null;
        _emitir(
          EstadoSesion(
            estado: EstadoSesionEnum.autenticado,
            email: user.email ?? correo,
            userId: user.id,
          ),
        );
        return _estado;
      } on AuthException catch (e) {
        // El AuthException de GoTrue queda oculto por el import de la app;
        // este on atrapa solo el AuthException propio (sesion nula).
        ultimoError = e;
        final s = e.message.toLowerCase();
        final reintentar =
            s.contains('token') ||
            s.contains('otp') ||
            s.contains('expired') ||
            s.contains('invalid') ||
            s.contains('confirmation') ||
            s.contains('not found');
        if (!reintentar) break;
      } catch (e) {
        ultimoError = e;
        final s = '$e'.toLowerCase();
        final reintentar =
            s.contains('token') ||
            s.contains('otp') ||
            s.contains('expired') ||
            s.contains('invalid') ||
            s.contains('confirmation');
        if (!reintentar) break;
      }
    }
    // Ningun tipo verifico: mensaje claro + detalle crudo breve (diagnostico).
    final crudo = '$ultimoError'.replaceAll('\n', ' ').trim();
    final detalle = crudo.length <= 170 ? crudo : '${crudo.substring(0, 170)}…';
    final msg = '${_mensajeVerificacion(ultimoError)}\n$detalle';
    _emitir(
      EstadoSesion(
        estado: EstadoSesionEnum.codigoEnviado,
        email: correo,
        error: msg,
      ),
    );
    return _estado;
  }

  @override
  Future<void> cancelarEnvio() async {
    _emailPendiente = null;
    _emitir(
      SupabaseConfig.isConfigured
          ? const EstadoSesion(estado: EstadoSesionEnum.modoLocal)
          : const EstadoSesion(estado: EstadoSesionEnum.noConfigurado),
    );
  }

  @override
  Future<void> cerrarSesion() async {
    _emailPendiente = null;
    if (!SupabaseConfig.isConfigured) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('AuthRepository: signOut Supabase omitido: $e');
    }
    // onAuthStateChange emitirá modoLocal; emisión defensiva por si no:
    _emitir(const EstadoSesion(estado: EstadoSesionEnum.modoLocal));
  }

  /// Mensaje corto para errores de verificarCodigo (el correo ya se
  /// valido al enviarlo; aqui un error "email" de GoTrue se muestra con
  /// su detalle, no como el aviso local de correo invalido).
  String _mensajeVerificacion(Object? e) {
    final s = '$e'.toLowerCase();
    if (s.contains('expired') ||
        s.contains('otp_expired') ||
        s.contains('caduc')) {
      return 'El codigo caduco. Solicita uno nuevo.';
    }
    if (s.contains('rate') || s.contains('too many') || s.contains('429')) {
      return 'Demasiados intentos. Espera un minuto y solicita otro codigo.';
    }
    if (s.contains('invalid') ||
        s.contains('token') ||
        s.contains('otp') ||
        s.contains('confirmation')) {
      return 'Codigo incorrecto o ya usado. Revisa los digitos o pide uno nuevo.';
    }
    if (s.contains('network') ||
        s.contains('socket') ||
        s.contains('failed host') ||
        s.contains('connection')) {
      return 'Sin conexion. Revisa tu internet e intenta de nuevo.';
    }
    return 'No se pudo verificar el codigo.';
  }

  String _mensajeAmigable(Object e, {required bool esEnvio}) {
    final s = e.toString().toLowerCase();
    if (s.contains('rate') || s.contains('too many') || s.contains('429')) {
      return esEnvio
          ? 'Demasiados códigos pedidos. Espera un minuto e inténtalo otra vez.'
          : 'Demasiados intentos. Espera un minuto y pide un código nuevo.';
    }
    if (s.contains('expired') || s.contains('otp_expired')) {
      return 'El código expiró. Pide uno nuevo.';
    }
    if (s.contains('invalid') && (s.contains('token') || s.contains('otp'))) {
      return 'Código incorrecto. Revisa tu correo e inténtalo otra vez.';
    }
    if (s.contains('invalid email') || s.contains('email address')) {
      return 'Escribe un correo válido.';
    }
    if (s.contains('network') ||
        s.contains('socket') ||
        s.contains('failed host') ||
        s.contains('connection')) {
      // Detalle técnico breve para diagnosticar al instante (DNS, TLS,
      // timeout…): el dueño puede capturarlo sin exponer credenciales.
      final detalle = e.toString().replaceAll('\n', ' ').trim();
      final corto = detalle.length <= 120
          ? detalle
          : '${detalle.substring(0, 120)}…';
      return 'Sin conexión: no se pudo contactar a Supabase ($corto). '
          'Prueba con datos móviles o revisa el DNS del teléfono.';
    }
    // Detalle técnico también en el fallback (el dueño puede capturar el
    // mensaje exacto del servidor: SMTP, cooldown de 60 s, 500…).
    final detalle = e.toString().replaceAll('\n', ' ').trim();
    final corto = detalle.length <= 140
        ? detalle
        : '${detalle.substring(0, 140)}…';
    if (esEnvio) {
      return 'No se pudo enviar el código ($corto). '
          'Espera 60 s y reintenta.';
    }
    return 'No se pudo verificar el código ($corto).';
  }

  /// Libera la suscripción de sesiones y el controller de estado.
  /// Lo llama el provider (ref.onDispose) al morir el contenedor.
  void dispose() {
    _subSesion?.cancel();
    _cambios.close();
  }
}
