import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Caso de uso: enviar el código OTP de 6 dígitos al correo del dueño
/// (Supabase `signInWithOtp`). Al éxito el estado pasa a `codigoEnviado`
/// y el SyncService queda listo para disparar la vinculación al
/// verificarse la sesión.
class EnviarCodigoLogin {
  const EnviarCodigoLogin(this._repo);

  final AuthRepository _repo;

  Future<void> call(String email) => _repo.enviarCodigoLogin(email);
}
