import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/animation/app_background.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/version.dart';
import 'package:fluxo_go/features/admin/presentation/admin_page.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/domain/usecases/cerrar_sesion.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/sync/domain/entities/estado_sync.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';
import 'package:fluxo_go/licencia/presentacion/tarjeta_plan_licencia.dart';

/// Pantalla dedicada de acceso/vinculación por correo OTP (Fase 6.1).
///
/// Dos pasos limpios: (1) correo → "Enviar código"; (2) código de 6
/// dígitos → "Verificar y vincular", con reenvío, cambio de correo y
/// estado claro (incluido el error del repositorio). Reutiliza los
/// mismos casos de uso (`signInWithOtp` / `verifyOTP` vía
/// [AuthNotifier]) — no cambia la mecánica de autenticación.
///
/// Accesible desde Ajustes ("Correo y vinculación") y desde el badge de
/// Nube del shell cuando no hay sesión iniciada.
class CuentaPage extends ConsumerStatefulWidget {
  const CuentaPage({super.key});

  @override
  ConsumerState<CuentaPage> createState() => _CuentaPageState();
}

class _CuentaPageState extends ConsumerState<CuentaPage> {
  final _emailCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();
  bool _ocupado = false;

  /// Correo con el que se solicitó el código dentro de este State.
  /// Respaldo por si el controller se pierde al recrear el widget.
  String? _emailSesion;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codigoCtrl.dispose();
    super.dispose();
  }

  void _snack(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _enviarCodigo() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _snack('Escribe un correo válido.');
      return;
    }
    _emailSesion = email;
    setState(() => _ocupado = true);
    final ok = await ref.read(authStateProvider.notifier).enviarCodigo(email);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      if (ok) _codigoCtrl.clear();
    });
    // El error (si lo hay) llega por estado.error y se muestra abajo.
  }

  /// Correo con el que se envió el código. El controller puede quedar vacío
  /// si el State se recrea al cambiar la pantalla; el estado de auth (Riverpod)
  /// conserva el correo y es la fuente de verdad del flujo OTP.
  String get _correoEfectivo {
    final enCtrl = _emailCtrl.text.trim();
    if (enCtrl.contains('@')) return enCtrl;
    final enSesion = _emailSesion?.trim() ?? '';
    if (enSesion.contains('@')) return enSesion;
    return ref.read(authStateProvider).email?.trim() ?? '';
  }

  Future<void> _verificarCodigo() async {
    final codigo = _codigoCtrl.text.trim();
    final email = _correoEfectivo;
    if (codigo.length != 6) {
      _snack('El código tiene 6 dígitos.');
      return;
    }
    if (!email.contains('@')) {
      _snack('Reescribe tu correo y solicita un código nuevo.');
      return;
    }
    setState(() => _ocupado = true);
    final ok = await ref
        .read(authStateProvider.notifier)
        .verificarCodigo(email, codigo);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      if (ok) _codigoCtrl.clear();
    });
  }

  Future<void> _cambiarCorreo() async {
    await ref.read(authStateProvider.notifier).cancelarEnvio();
    _codigoCtrl.clear();
  }

  /// Cierre de sesión con el flujo completo portado de Ajustes
  /// (rediseño 2027 §6.2): confirma cambios pendientes y ejecuta el
  /// caso de uso [CerrarSesion] (borra los datos de negocio locales).
  Future<void> _cerrarSesionFlow() async {
    final repo = ref.read(syncRepositoryProvider);
    final pendientes = await repo.pendientesCount();
    if (!mounted) return;
    if (pendientes > 0) {
      final accion = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cambios pendientes'),
          content: Text(
            'Hay $pendientes cambio(s) sin subir a la nube. '
            '¿Sincronizar antes de cerrar sesión?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancelar'),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'salir'),
              child: const Text('Salir igual'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'sincronizar'),
              child: const Text('Sincronizar y salir'),
            ),
          ],
        ),
      );
      if (accion == null || accion == 'cancelar') return;
      if (accion == 'sincronizar') {
        await ref.read(syncServiceProvider).sincronizarAhora();
      }
    }
    if (!mounted) return;
    await CerrarSesion(ref.read(authRepositoryProvider), repo)();
    if (!mounted) return;
    _snack('Sesión cerrada. Datos de negocio locales borrados.');
  }

  /// Vinculación inicial de datos locales (portada de Ajustes):
  /// ¿subir lo local, solo bajar, o después?
  Future<void> _vincularFlow() async {
    final accion = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vincular datos locales'),
        content: const Text(
          'Este dispositivo tiene datos de negocio que la nube aún no '
          'conoce. ¿Subirlos (y luego descargar lo remoto) o solo '
          'descargar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'luego'),
            child: const Text('Ahora no'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'bajar'),
            child: const Text('Solo descargar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'subir'),
            child: const Text('Subir y sincronizar'),
          ),
        ],
      ),
    );
    if (accion == null || accion == 'luego') return;
    await ref
        .read(syncServiceProvider)
        .vincularManual(subirLocales: accion == 'subir');
  }

  Future<void> _sincronizar() async {
    await ref.read(syncServiceProvider).sincronizarAhora();
    _snack('Sincronización iniciada.');
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(authStateProvider);
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _encabezado(),
                  const SizedBox(height: 16),
                  ..._cuerpoPorEstado(sesion),
                  const SizedBox(height: 18),
                  const Center(
                    child: Text(
                      kVersionApp,
                      style: TextStyle(
                        color: Colors.white24,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _encabezado() {
    return const Row(
      children: [
        const Icon(
          Icons.mark_email_read_rounded,
          color: AppTheme.accentCyan,
          size: 30,
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Correo y vinculación',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Acceso a la nube del negocio (solo dueño) por código de '
                '6 dígitos',
                style: TextStyle(
                  color: AppTheme.darkTextSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _cuerpoPorEstado(EstadoSesion sesion) {
    switch (sesion.estado) {
      case EstadoSesionEnum.noConfigurado:
        return [
          _tarjetaInfo(
            Icons.cloud_off_rounded,
            'Esta build no trae Supabase configurado.',
            'La app funciona 100% local; la vinculación por correo no '
                'aplica en esta versión.',
          ),
        ];

      case EstadoSesionEnum.autenticado:
        final estadoSync =
            ref.watch(syncStateProvider).valueOrNull ?? const EstadoSync();
        return [
          const AdminEntry(),
          const TarjetaPlanLicencia(),
          const SizedBox(height: 10),
          _tarjetaInfo(
            Icons.verified_user_rounded,
            'Vinculado como ${sesion.email ?? 'tu correo'}',
            'Tus datos se sincronizan con la nube del negocio. El código '
                'OTP no se pide de nuevo en este dispositivo.',
            color: AppTheme.mint,
          ),
          if (estadoSync.vinculacionPendiente) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: _vincularFlow,
              icon: const Icon(Icons.cloud_upload_rounded, size: 18),
              label: const Text('Vincular datos locales'),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _ocupado ? null : _sincronizar,
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Sincronizar ahora'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _cerrarSesionFlow,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Desvincular sesión'),
          ),
        ];

      case EstadoSesionEnum.codigoEnviado:
        return [
          _tarjetaInfo(
            Icons.mark_email_unread_rounded,
            'Código enviado a ${sesion.email ?? _emailSesion ?? _emailCtrl.text.trim()}',
            'Revisa la bandeja de entrada (y la carpeta de spam). El '
                'código caduca en unos minutos.',
            color: AppTheme.accentCyan,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codigoCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            enabled: !_ocupado,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: 10,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '······',
              hintStyle: const TextStyle(
                color: AppTheme.darkTextSecondary,
                letterSpacing: 10,
              ),
              filled: true,
              fillColor: AppTheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (sesion.error != null) ...[
            const SizedBox(height: 10),
            Text(
              sesion.error!,
              style: const TextStyle(
                color: AppTheme.accentDanger,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _ocupado ? null : _verificarCodigo,
            icon: _ocupado
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_rounded, size: 18),
            label: Text(_ocupado ? 'Verificando…' : 'Verificar y vincular'),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                onPressed: _ocupado ? null : _enviarCodigo,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Reenviar código'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _ocupado ? null : _cambiarCorreo,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Cambiar correo'),
              ),
            ],
          ),
        ];

      case EstadoSesionEnum.cargando:
      case EstadoSesionEnum.modoLocal:
      case EstadoSesionEnum.error:
        return [
          const Text(
            'Paso 1 de 2 — Tu correo',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            enabled: !_ocupado && sesion.estado != EstadoSesionEnum.cargando,
            decoration: const InputDecoration(
              labelText: 'Correo del dueño',
              hintText: 'dueño@negocio.com',
              prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
              filled: true,
              fillColor: AppTheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                borderSide: BorderSide.none,
              ),
            ),
            style: const TextStyle(color: Colors.white),
          ),
          if (sesion.error != null) ...[
            const SizedBox(height: 10),
            Text(
              sesion.error!,
              style: const TextStyle(
                color: AppTheme.accentDanger,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: (_ocupado || sesion.estado == EstadoSesionEnum.cargando)
                ? null
                : _enviarCodigo,
            icon: (_ocupado || sesion.estado == EstadoSesionEnum.cargando)
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(
              sesion.estado == EstadoSesionEnum.cargando
                  ? 'Enviando…'
                  : 'Enviar código',
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Paso 2 de 2 — te llegará un código de 6 dígitos al correo '
            '(plantilla en español de Supabase). Escríbelo aquí para '
            'vincular este dispositivo con la nube del negocio.',
            style: TextStyle(
              color: AppTheme.darkTextSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ];
    }
  }

  Widget _tarjetaInfo(
    IconData icono,
    String titulo,
    String detalle, {
    Color color = AppTheme.accentCyan,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detalle,
                  style: const TextStyle(
                    color: AppTheme.darkTextSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
