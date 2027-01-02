import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fluxo_go/core/animation/app_background.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/version.dart';
import 'package:fluxo_go/features/settings/domain/entities/negocio_config.dart';
import 'package:fluxo_go/features/settings/presentation/providers/negocio_providers.dart';
import 'package:fluxo_go/features/settings/presentation/widgets/negocio_config_form.dart';

/// Onboarding de primera vez (Fase 1): aparece a pantalla completa
/// mientras `negocioConfig.configurada` sea false (lo monta el gate de
/// `app.dart`). Guardar u omitir marca la bandera y la pantalla
/// desaparece sola al invalidarse el provider.
class OnboardingPage extends ConsumerWidget {
  const OnboardingPage({super.key, required this.initial});

  /// Configuración leída al montar (valores por defecto la primera vez).
  final NegocioConfig initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bienvenido a FluxoGO',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Configura tu negocio en menos de un minuto. '
                    'Podrás cambiar estos datos cuando quieras en Ajustes.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: NegocioConfigForm(
                        initial: initial,
                        guardarLabel: 'Guardar y empezar',
                        onGuardar: (config) async {
                          await ref
                              .read(negocioConfigDatasourceProvider)
                              .guardar(config);
                          ref.invalidate(negocioConfigProvider);
                          // Fase 6.2: subir el logo a Supabase Storage
                          // si hay sesión (nunca bloquea el onboarding).
                          final logo = config.logoRuta;
                          if (logo != null && logo.isNotEmpty) {
                            final remota = await ref
                                .read(logoStorageServiceProvider)
                                .subirLogoLocal(logo);
                            if (remota != null) {
                              await ref
                                  .read(negocioConfigDatasourceProvider)
                                  .guardarRutaLogoStorage(remota);
                            }
                          }
                        },
                        onOmitir: () async {
                          await ref
                              .read(negocioConfigDatasourceProvider)
                              .marcarConfigurada();
                          ref.invalidate(negocioConfigProvider);
                        },
                      ),
                    ),
                  ),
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
}
