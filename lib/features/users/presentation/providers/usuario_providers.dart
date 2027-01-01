import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart'
    show appDatabaseProvider;

import '../../data/datasources/usuario_local_datasource.dart';
import '../../data/repositories/usuario_repository_impl.dart';
import '../../domain/entities/usuario.dart';
import '../../domain/repositories/usuario_repository.dart';
import '../../domain/usecases/actualizar_usuario.dart';
import '../../domain/usecases/autenticar_usuario.dart';
import '../../domain/usecases/crear_usuario.dart';
import '../../domain/usecases/listar_usuarios.dart';
import '../../domain/usecases/obtener_usuario_por_id.dart';

/// DI del feature usuarios (mismo patrón que el resto del proyecto:
/// `appDatabaseProvider` compartido de la capa sales).

final usuarioDatasourceProvider = Provider<UsuarioLocalDatasource>((ref) {
  return UsuarioLocalDatasource(ref.watch(appDatabaseProvider));
});

final usuarioRepositoryProvider = Provider<UsuarioRepository>((ref) {
  return UsuarioRepositoryImpl(ref.watch(usuarioDatasourceProvider));
});

final listarUsuariosProvider = Provider<ListarUsuarios>((ref) {
  return ListarUsuarios(ref.watch(usuarioRepositoryProvider));
});

final obtenerUsuarioPorIdProvider = Provider<ObtenerUsuarioPorId>((ref) {
  return ObtenerUsuarioPorId(ref.watch(usuarioRepositoryProvider));
});

final crearUsuarioProvider = Provider<CrearUsuario>((ref) {
  return CrearUsuario(ref.watch(usuarioRepositoryProvider));
});

final autenticarUsuarioProvider = Provider<AutenticarUsuario>((ref) {
  return AutenticarUsuario(ref.watch(usuarioRepositoryProvider));
});

final actualizarUsuarioProvider = Provider<ActualizarUsuario>((ref) {
  return ActualizarUsuario(ref.watch(usuarioRepositoryProvider));
});

/// Sesión activa en memoria.
///
/// No persiste entre reinicios de la app: decisión deliberada para un
/// POS de un solo dispositivo (el arranque siempre pide identify al
/// primer gesto sensible). [NO VERIFICADO] con hardware real.
class UsuarioSesion extends Equatable {
  final Usuario usuario;

  const UsuarioSesion(this.usuario);

  bool get esAdmin => usuario.esAdmin;

  @override
  List<Object?> get props => [usuario];
}

/// Notifier de la sesión (mismo estilo Riverpod 2 que `PosCartNotifier`).
class UsuarioSesionNotifier extends Notifier<UsuarioSesion?> {
  @override
  UsuarioSesion? build() => null;

  void iniciarSesion(Usuario usuario) => state = UsuarioSesion(usuario);

  void cerrarSesion() => state = null;
}

final usuarioSesionProvider =
    NotifierProvider<UsuarioSesionNotifier, UsuarioSesion?>(
      UsuarioSesionNotifier.new,
    );
