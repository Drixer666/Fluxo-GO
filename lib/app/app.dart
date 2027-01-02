import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/routes/app_routes.dart';
import 'package:fluxo_go/core/config/supabase_config.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/core/version.dart';
import 'package:fluxo_go/features/auth/domain/entities/estado_sesion.dart';
import 'package:fluxo_go/features/auth/presentation/pages/cuenta_page.dart';
import 'package:fluxo_go/features/auth/presentation/providers/auth_providers.dart';
import 'package:fluxo_go/features/settings/presentation/pages/onboarding_page.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/sync/data/sync_service.dart';
import 'package:fluxo_go/features/sync/presentation/providers/sync_providers.dart';
import 'package:fluxo_go/licencia/presentacion/banner_licencia.dart';
import 'package:fluxo_go/licencia/presentacion/barrera_sin_internet.dart';
import 'package:fluxo_go/licencia/presentacion/conectividad_provider.dart';
import 'package:fluxo_go/licencia/presentacion/licencia_providers.dart';

/// Raíz de la aplicación Fluxo GO.
///
/// Orden de gates en el arranque (decisión del dueño, 2027-01):
/// 1. Onboarding del negocio (nombre + cómo llamar al dueño) — solo la
///    primera vez, persistido en Drift.
/// 2. Login OTP OBLIGATORIO (correo + código de 6 dígitos) mientras no
///    haya sesión de Supabase. Al autenticarse se crea la prueba gratuita
///    única de 3 días (plan Pro real) vía RPC.
/// 3. App completa (POS…). El plan Básico exige internet (barrera global);
///    Pro/Negocio operan offline.
///
/// En builds sin Supabase configurado (tests/CI sin defines) los gates de
/// login/licencia/internet se desactivan: la app corre 100% local.
class FluxoGoApp extends ConsumerStatefulWidget {
  const FluxoGoApp({super.key});

  @override
  ConsumerState<FluxoGoApp> createState() => _FluxoGoAppState();
}

class _FluxoGoAppState extends ConsumerState<FluxoGoApp> {
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    // Se resuelve tarde (post-frame) para no construir el grafo de
    // providers durante el primer frame; el servicio es no-op sin
    // Supabase configurado (builds de CI).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncService = ref.read(syncServiceProvider);
      _syncService!.attach();
      // Sesión ya persistida (arranque en frío con login previo): el
      // listener de auth solo reacciona a CAMBIOS, así que disparamos
      // aquí el alta/consulta de licencia.
      _dispararLicenciaSiAutenticado();
    });
  }

  void _dispararLicenciaSiAutenticado() {
    if (!SupabaseConfig.isConfigured) return;
    final sesion = ref.read(authStateProvider);
    if (!sesion.autenticado) return;
    final cfg = ref.read(negocioConfigProvider).valueOrNull;
    ref
        .read(licenciaProvider.notifier)
        .alAutenticarse(
          negocio: (cfg?.nombre.isNotEmpty ?? false)
              ? cfg!.nombre
              : 'Mi negocio',
          telefono: cfg?.telefono,
        );
  }

  @override
  void dispose() {
    _syncService?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Monta los efectos post-pull (invalidación de providers).
    ref.watch(syncEfectosProvider);

    // Configuración del negocio (Fase 1): aplica el símbolo de moneda.
    ref.listen(negocioConfigProvider, (_, next) {
      final cfg = next.valueOrNull;
      if (cfg != null) CurrencyUtils.setSimbolo(cfg.simboloMoneda);
    });

    // Login OTP exitoso (o restaurado por stream): crear prueba gratuita
    // y cargar la licencia. El Notifier interno evita ejecuciones dobles.
    ref.listen(authStateProvider, (anterior, siguiente) {
      final antesAutenticado = anterior?.autenticado ?? false;
      if (siguiente.autenticado && !antesAutenticado) {
        final cfg = ref.read(negocioConfigProvider).valueOrNull;
        ref
            .read(licenciaProvider.notifier)
            .alAutenticarse(
              negocio: (cfg?.nombre.isNotEmpty ?? false)
                  ? cfg!.nombre
                  : 'Mi negocio',
              telefono: cfg?.telefono,
            );
      }
    });

    final negocio = ref.watch(negocioConfigProvider).valueOrNull;
    final sesion = ref.watch(authStateProvider);

    // Gate 2: login obligatorio solo cuando el onboarding ya se completó
    // y el estado de auth ya salió de "cargando" (evita un flash del
    // formulario mientras se restaura la sesión persistida).
    final loginPendiente =
        SupabaseConfig.isConfigured &&
        negocio != null &&
        negocio.configurada &&
        (sesion.estado == EstadoSesionEnum.modoLocal ||
            sesion.estado == EstadoSesionEnum.codigoEnviado ||
            sesion.estado == EstadoSesionEnum.error);

    final cargandoSesion =
        SupabaseConfig.isConfigured &&
        negocio != null &&
        negocio.configurada &&
        sesion.estado == EstadoSesionEnum.cargando;

    // Gate de internet para el plan Básico.
    final hayRed = ref.watch(conectividadProvider).valueOrNull ?? true;
    final esBasico = ref.watch(licenciaProvider).licencia?.esBasico ?? false;
    final bloquearInternet = SupabaseConfig.isConfigured && esBasico && !hayRed;

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: FluxoThemeMode.notifier,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Fluxo GO',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        routerConfig: appRouter,
        builder: (context, child) {
          // PANTALLAS DE ACCESO COMO CONTENIDO ÚNICO: mientras está el
          // onboarding o el login, el Navigator/POS NO se monta. Antes
          // iban como capas Positioned.fill ENCIMA del POS, que seguía
          // vivo con su árbol de foco y su manejador global de teclado
          // físico; esa coexistencia de dos subárboles con campos de
          // texto dejaba la conexión de entrada en un estado donde el
          // borrado no se confirmaba y el texto borrado reaparecía al
          // teclear. Los campos de rutas normales (POS, productos,
          // chatbot) siempre funcionaron: viven dentro del Navigator.
          if (negocio != null && !negocio.configurada) {
            return GateHost(child: OnboardingPage(initial: negocio));
          }
          if (cargandoSesion) {
            return const _PantallaCargaInicial();
          }
          if (loginPendiente) {
            return const GateHost(child: CuentaPage());
          }
          return Column(
            children: [
              // Banner fijo de vencimiento/gracia/solo lectura (cero alto
              // cuando la licencia está sana).
              const BannerLicencia(),
              Expanded(
                child: Stack(
                  children: [
                    if (child != null) child,
                    // El plan Básico solo funciona con internet.
                    if (bloquearInternet)
                      const Positioned.fill(child: BarreraSinInternet()),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PantallaCargaInicial extends StatelessWidget {
  const _PantallaCargaInicial();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: cs.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'FluxoGO',
              style: TextStyle(
                color: cs.primary,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: cs.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Host de las pantallas de acceso (bienvenida/login).
///
/// Les da un [Navigator] propio —con su [Overlay], [FocusScope] y
/// contexto de rutas— idéntico al que tienen las pantallas normales
/// dentro del `GoRouter`. Sin esto, los campos de texto se construían
/// directamente como contenido del `builder` de `MaterialApp.router`,
/// FUERA del Navigator, y en el Moto G53/Gboard el retroceso no
/// confirmaba el borrado y el texto reaparecía al teclear.
///
/// Muestra además una etiqueta de versión FIJA arriba a la derecha
/// (visible aunque el formulario haga scroll) para verificar en el
/// dispositivo qué build está corriendo.
class GateHost extends StatelessWidget {
  const GateHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Navigator(
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => child,
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 6,
          right: 10,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  kVersionApp,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
