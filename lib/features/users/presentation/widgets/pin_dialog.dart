import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart'
    show soundFeedbackProvider;
import '../../domain/entities/usuario.dart';
import '../providers/usuario_providers.dart';

/// Diálogo de autenticación por PIN.
///
/// Lista los usuarios activos (filtro opcional [soloAdmin]), permite
/// elegir uno y verificar su PIN contra el hash almacenado. Si la
/// verificación pasa, deja la sesión iniciada y devuelve el
/// [Usuario]; cancelar devuelve `null`.
Future<Usuario?> mostrarDialogoPin(
  BuildContext context,
  WidgetRef ref, {
  String titulo = 'Identifícate',
  String? motivo,
  bool soloAdmin = false,
}) {
  return showDialog<Usuario>(
    context: context,
    builder: (_) => _PinDialog(
      titulo: titulo,
      motivo: motivo,
      soloAdmin: soloAdmin,
    ),
  );
}

/// Puerta de autorización para acciones sensibles.
///
/// Si ya hay sesión activa (y cumple el rol requerido), autoriza sin
/// fricción. Si no, abre el diálogo PIN. Devuelve `true` si quedó
/// autorizado. Usar siempre con `if (!mounted) return;` después.
Future<bool> requerirAutorizacion(
  BuildContext context,
  WidgetRef ref, {
  required String motivo,
  bool soloAdmin = false,
}) async {
  final sesion = ref.read(usuarioSesionProvider);
  if (sesion != null && (!soloAdmin || sesion.esAdmin)) {
    return true;
  }
  final usuario = await mostrarDialogoPin(
    context,
    ref,
    motivo: motivo,
    soloAdmin: soloAdmin,
  );
  return usuario != null;
}

class _PinDialog extends ConsumerStatefulWidget {
  final String titulo;
  final String? motivo;
  final bool soloAdmin;

  const _PinDialog({
    required this.titulo,
    this.motivo,
    this.soloAdmin = false,
  });

  @override
  ConsumerState<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends ConsumerState<_PinDialog> {
  final _pinCtrl = TextEditingController();
  Usuario? _seleccionado;
  String? _error;
  bool _verificando = false;
  late final Future<List<Usuario>> _futuroUsuarios;

  @override
  void initState() {
    super.initState();
    _futuroUsuarios = ref.read(listarUsuariosProvider).call();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _aceptar() async {
    final usuario = _seleccionado;
    final pin = _pinCtrl.text.trim();
    if (usuario == null) {
      setState(() => _error = 'Elige un usuario');
      return;
    }
    if (pin.isEmpty) {
      setState(() => _error = 'Escribe el PIN');
      return;
    }

    setState(() {
      _verificando = true;
      _error = null;
    });
    try {
      final autenticado =
          await ref.read(autenticarUsuarioProvider).call(usuario.username, pin);
      if (!mounted) return;
      ref.read(usuarioSesionProvider.notifier).iniciarSesion(autenticado);
      await ref.read(soundFeedbackProvider).success();
      if (!mounted) return;
      Navigator.of(context).pop(autenticado);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _verificando = false;
      });
      await ref.read(soundFeedbackProvider).error();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Error autenticando: $e';
        _verificando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: SizedBox(
        width: 340,
        child: FutureBuilder<List<Usuario>>(
          future: _futuroUsuarios,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Text(
                'Error cargando usuarios: ${snapshot.error}',
                style: const TextStyle(color: AppTheme.accentDanger),
              );
            }

            final candidatos = (snapshot.data ?? const <Usuario>[])
                .where((u) => u.activo && (!widget.soloAdmin || u.esAdmin))
                .toList();

            if (candidatos.isEmpty) {
              return Text(
                widget.soloAdmin
                    ? 'No hay administradores activos. Inicia sesión como '
                        'otro usuario o crea el primero desde '
                        'Ajustes → Usuarios y roles.'
                    : 'No hay usuarios activos. Crea el primero desde '
                        'Ajustes → Usuarios y roles.',
                style: const TextStyle(color: Colors.white70),
              );
            }

            // Si hay un solo candidato, preseleccionarlo.
            final seleccionado = _seleccionado ??
                (candidatos.length == 1 ? candidatos.first : null);

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.motivo != null) ...[
                  Text(
                    widget.motivo!,
                    style: const TextStyle(color: AppTheme.accentCyan),
                  ),
                  const SizedBox(height: 12),
                ],
                const Text(
                  'Usuario',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final u in candidatos)
                      ChoiceChip(
                        label: Text(u.username),
                        selected: seleccionado?.id == u.id,
                        selectedColor:
                            AppTheme.accentGreen.withValues(alpha: 0.3),
                        labelStyle: TextStyle(
                          color: seleccionado?.id == u.id
                              ? Colors.white
                              : Colors.white70,
                        ),
                        onSelected: (_) => setState(() {
                          _seleccionado = u;
                          _error = null;
                        }),
                      ),
                    if (seleccionado == null)
                      const Text(
                        '← elige uno',
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 8,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'PIN',
                    counterText: '',
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      color: AppTheme.accentGreen,
                    ),
                  ),
                  onSubmitted: (_) => _verificando ? null : _aceptar(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.accentDanger),
                  ),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _verificando
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _verificando ? null : _aceptar,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.accentGreen),
          child: _verificando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text(
                  'Aceptar',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ],
    );
  }
}
