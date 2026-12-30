import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart'
    show soundFeedbackProvider;
import '../../domain/entities/usuario.dart';
import '../providers/usuario_providers.dart';
import '../widgets/pin_dialog.dart';

/// Gestión de usuarios y roles (ruta full-screen `/usuarios`).
///
/// Reglas:
/// - Bootstrap: si no hay ningún usuario, el primero se crea sin
///   login y queda como `admin` (evita el huevo-gallina en instalación
///   nueva).
/// - En adelante, la página exige sesión `admin`; las acciones
///   (crear, activar/desactivar, cambiar rol) usan
///   [ActualizarUsuario], que protege al último admin.
class UsuariosPage extends ConsumerStatefulWidget {
  const UsuariosPage({super.key});

  @override
  ConsumerState<UsuariosPage> createState() => _UsuariosPageState();
}

class _UsuariosPageState extends ConsumerState<UsuariosPage> {
  List<Usuario> _usuarios = const [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final lista = await ref.read(listarUsuariosProvider).call();
      if (!mounted) return;
      setState(() {
        _usuarios = lista;
        _cargando = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _snack(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _snack('Error cargando usuarios: $e');
    }
  }

  Future<void> _abrirFormulario({required bool bootstrap}) async {
    final datos = await showDialog<_DatosUsuario>(
      context: context,
      builder: (_) => _UsuarioFormDialog(bootstrap: bootstrap),
    );
    if (datos == null || !mounted) return;

    try {
      final creado = await ref.read(crearUsuarioProvider).call(
            username: datos.username,
            rol: datos.rol,
            pin: datos.pin,
          );
      if (!mounted) return;
      if (bootstrap) {
        // El primer usuario queda logueado como admin.
        ref.read(usuarioSesionProvider.notifier).iniciarSesion(creado);
      }
      await ref.read(soundFeedbackProvider).success();
      _snack('Usuario creado: ${creado.username} (${creado.rol})');
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error creando el usuario: $e');
    }
  }

  Future<void> _alternarActivo(Usuario u) async {
    try {
      await ref.read(actualizarUsuarioProvider).call(
            u.copyWith(activo: !u.activo),
          );
      await ref.read(soundFeedbackProvider).success();
      _snack(u.activo ? 'Usuario desactivado' : 'Usuario reactivado');
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error actualizando: $e');
    }
  }

  Future<void> _cambiarRol(Usuario u) async {
    final nuevoRol = u.esAdmin ? 'cajero' : 'admin';
    try {
      await ref.read(actualizarUsuarioProvider).call(
            u.copyWith(rol: nuevoRol),
          );
      await ref.read(soundFeedbackProvider).success();
      _snack('${u.username} ahora es $nuevoRol');
      await _cargar();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error actualizando el rol: $e');
    }
  }

  Future<void> _iniciarSesionAdmin() async {
    final usuario = await mostrarDialogoPin(
      context,
      ref,
      titulo: 'Acceso de administrador',
      motivo: 'Gestionar usuarios requiere una sesión admin',
      soloAdmin: true,
    );
    if (usuario == null || !mounted) return;
    _snack('Sesión iniciada: ${usuario.username}');
    await _cargar();
  }

  Widget _titulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppTheme.accentCyan,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(usuarioSesionProvider);
    final haySesionAdmin = sesion != null && sesion.esAdmin;

    return Scaffold(
      body: Stack(
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF06110C),
                  Color(0xFF0A0A0C),
                  Color(0xFF06161A),
                ],
              ),
            ),
            child: SizedBox.expand(),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GlassCard(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.admin_panel_settings_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Usuarios y roles',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Fluxo GO · admin y cajero con PIN',
                                  style: TextStyle(
                                    color: AppTheme.accentCyan,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_cargando)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_usuarios.isEmpty)
                    _cardBootstrap()
                  else if (sesion == null || !sesion.esAdmin)
                    _cardGate()
                  else ...[
                    // sesion es no-null gracias al check directo del else-if.
                    _cardSesion(sesion),
                    const SizedBox(height: 16),
                    _titulo('Usuarios (${_usuarios.length})'),
                    ..._usuarios.map(_tileUsuario),
                    const SizedBox(height: 8),
                    const Text(
                      'El PIN se verifica con SHA-256 ligado al usuario. '
                      'Desactivar a alguien no borra su historial de '
                      'ventas.',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          // FAB solo en la vista admin (bootstrap y gate usan sus
          // propios botones dentro de las tarjetas).
          if (!_cargando && haySesionAdmin && _usuarios.isNotEmpty)
            Positioned(
              right: 20,
              bottom: 24,
              child: FloatingActionButton.extended(
                onPressed: () => _abrirFormulario(bootstrap: false),
                backgroundColor: AppTheme.accentGreen,
                foregroundColor: Colors.black,
                icon: const Icon(Icons.person_add_alt),
                label: const Text(
                  'Nuevo',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cardBootstrap() {
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.rocket_launch_rounded,
              color: AppTheme.accentGreen,
              size: 32,
            ),
            const SizedBox(height: 10),
            const Text(
              'Todavía no hay usuarios. Crea el primero: se guardará '
              'como administrador y quedará con la sesión iniciada.',
              style: TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: GlassButton(
                onPressed: () => _abrirFormulario(bootstrap: true),
                child: const Text(
                  'Crear primer usuario (admin)',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardGate() {
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.lock_rounded, color: AppTheme.accentDanger),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Se requiere una sesión de administrador',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Identifícate con tu PIN de admin para gestionar usuarios.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: GlassButton(
                onPressed: _iniciarSesionAdmin,
                color: AppTheme.accentCyan,
                child: const Text(
                  'Iniciar sesión como administrador',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardSesion(UsuarioSesion sesion) {
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(
              Icons.verified_user_rounded,
              color: AppTheme.accentGreen,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Sesión: ${sesion.usuario.username} (${sesion.usuario.rol})',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                ref.read(usuarioSesionProvider.notifier).cerrarSesion();
                _snack('Sesión cerrada');
              },
              child: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tileUsuario(Usuario u) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        color: u.activo ? null : const Color(0x1AFFFFFF),
        child: ListTile(
          leading: Icon(
            u.esAdmin
                ? Icons.admin_panel_settings_rounded
                : Icons.person_rounded,
            color: !u.activo
                ? Colors.white38
                : (u.esAdmin ? AppTheme.accentGreen : AppTheme.accentCyan),
          ),
          title: Text(
            u.username,
            style: TextStyle(
              color: u.activo ? Colors.white : Colors.white38,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '${u.rol} · ${u.activo ? 'Activo' : 'Inactivo'}',
            style: TextStyle(
              color: u.activo ? Colors.white70 : Colors.white38,
              fontSize: 12,
            ),
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppTheme.accentCyan),
            onSelected: (opcion) {
              if (opcion == 'activo') {
                _alternarActivo(u);
              } else if (opcion == 'rol') {
                _cambiarRol(u);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'rol',
                child: Text(u.esAdmin ? 'Pasar a cajero' : 'Hacer admin'),
              ),
              PopupMenuItem(
                value: 'activo',
                child: Text(u.activo ? 'Desactivar' : 'Reactivar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Datos crudos del formulario (el use case valida y hashea).
class _DatosUsuario {
  final String username;
  final String rol;
  final String pin;

  const _DatosUsuario({
    required this.username,
    required this.rol,
    required this.pin,
  });
}

class _UsuarioFormDialog extends StatefulWidget {
  final bool bootstrap;

  const _UsuarioFormDialog({required this.bootstrap});

  @override
  State<_UsuarioFormDialog> createState() => _UsuarioFormDialogState();
}

class _UsuarioFormDialogState extends State<_UsuarioFormDialog> {
  final _usernameCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _confirmarCtrl = TextEditingController();
  String _rol = 'cajero';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.bootstrap) _rol = 'admin';
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _pinCtrl.dispose();
    _confirmarCtrl.dispose();
    super.dispose();
  }

  void _guardar() {
    final username = _usernameCtrl.text.trim();
    final pin = _pinCtrl.text.trim();
    final confirmar = _confirmarCtrl.text.trim();

    if (username.isEmpty) {
      setState(() => _error = 'El usuario es obligatorio');
      return;
    }
    if (pin != confirmar) {
      setState(() => _error = 'Los PIN no coinciden');
      return;
    }

    Navigator.of(context).pop(
      _DatosUsuario(username: username, rol: _rol, pin: pin),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.bootstrap ? 'Primer usuario (admin)' : 'Nuevo usuario'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _usernameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre de usuario',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _rol,
                decoration: const InputDecoration(labelText: 'Rol'),
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'cajero', child: Text('Cajero')),
                ],
                onChanged: widget.bootstrap
                    ? null
                    : (v) {
                        if (v != null) setState(() => _rol = v);
                      },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: 'PIN (4-8 dígitos)',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirmarCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: 'Confirmar PIN',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.accentDanger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: _guardar,
          child: const Text('Crear'),
        ),
      ],
    );
  }
}
