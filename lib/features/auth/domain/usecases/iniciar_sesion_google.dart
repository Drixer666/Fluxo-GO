import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/repositories/auth_repository.dart';

/// Caso de uso: iniciar sesión con Google (dueño).
///
/// Obtiene el idToken con `google_sign_in` y lo intercambia por una
/// sesión Supabase (`signInWithIdToken`). Al terminar, el
/// [AuthRepository] emite `autenticado` y el SyncService dispara la
/// vinculación/sincronización inicial.
class IniciarSesionGoogle {
  const IniciarSesionGoogle(this._repo);

  final AuthRepository _repo;

  Future<EstadoSesion> call() => _repo.iniciarSesionGoogle();
}
