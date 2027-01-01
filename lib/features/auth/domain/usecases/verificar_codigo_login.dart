import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Caso de uso: verificar el código OTP recibido en [email]
/// (Supabase `verifyOTP`, `OtpType.email`). Al éxito emite
/// `autenticado` (y el SyncService vincula/sincroniza). Código
/// incorrecto/expirado: devuelve el estado `codigoEnviado` con `error`
/// para reintentar sin volver a pedir el código.
class VerificarCodigoLogin {
  const VerificarCodigoLogin(this._repo);

  final AuthRepository _repo;

  Future<EstadoSesion> call(String email, String codigo) =>
      _repo.verificarCodigoLogin(email, codigo);
}
