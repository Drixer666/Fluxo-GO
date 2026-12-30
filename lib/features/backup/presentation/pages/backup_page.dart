import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/database/app_database.dart' show flujoDatabaseFile;
import 'package:fluxo_go/features/backup/domain/entities/backup_info.dart';
import 'package:fluxo_go/features/backup/presentation/providers/backup_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/features/users/presentation/widgets/pin_dialog.dart';

/// Pantalla de backup/restore local (ZIP + SHA-256).
///
/// Exporta la BD a un ZIP compartible; restaura validando el checksum
/// del manifiesto antes de tocar la base actual (con copia
/// `.pre_restore` de seguridad) e invalida la conexión para reabrirla.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  String? _rutaDb;
  int? _tamanoDb;
  List<BackupInfo> _historial = const [];
  bool _procesando = false;

  String _fmtTamano(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _fmtFecha(DateTime fecha) {
    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day}/${fecha.month}/${fecha.year} $hora:$minuto';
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

  Future<void> _cargarInfo() async {
    setState(() => _procesando = true);
    try {
      final archivo = await flujoDatabaseFile();
      final existe = await archivo.exists();
      final tamano = existe ? await archivo.length() : null;
      final historial = await ref.read(backupRepositoryProvider).listar();
      if (!mounted) return;
      setState(() {
        _rutaDb = archivo.path;
        _tamanoDb = tamano;
        _historial = historial;
      });
    } on AppException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      if (mounted) _snack('No se pudo cargar la info de la BD: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _exportar() async {
    setState(() => _procesando = true);
    try {
      final externo = await getExternalStorageDirectory();
      final base = externo?.path ??
          (await flujoDatabaseFile()).parent.path;
      final destino = p.join(base, 'backups');

      final info = await ref.read(exportarBackupProvider).call(
            directorioDestino: destino,
          );
      if (!mounted) return;
      await ref.read(soundFeedbackProvider).success();

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Backup creado'),
          content: Text(
            'Archivo: ${info.nombreArchivo}\n'
            'Ruta: ${info.ruta}\n'
            'Tamaño: ${_fmtTamano(info.tamano)}\n'
            'SHA-256 (BD): ${info.checksum}',
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                try {
                  await Share.shareXFiles(
                    [XFile(info.ruta)],
                    text: 'Backup Fluxo GO (${info.nombreArchivo})',
                  );
                } catch (e) {
                  if (mounted) {
                    _snack('No se pudo compartir el archivo: $e');
                  }
                }
              },
              child: const Text('Compartir'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
      await _cargarInfo();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error exportando backup: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _restaurar() async {
    // Restaurar reemplaza la base completa: acción sensible, solo admin.
    final autorizada = await requerirAutorizacion(
      context,
      ref,
      motivo: 'Restaurar backup — requiere administrador',
      soloAdmin: true,
    );
    if (!autorizada || !mounted) return;

    final pick = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    final rutaZip = pick?.files.single.path;
    if (rutaZip == null || !mounted) return;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restaurar backup'),
        content: const Text(
          'Se reemplazará la base de datos actual por la del ZIP '
          '(se guarda una copia .pre_restore de seguridad). '
          'Esta acción no se puede deshacer desde la app.\n\n'
          '¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;

    setState(() => _procesando = true);
    try {
      final info = await ref.read(restaurarBackupProvider).call(
            rutaZip: rutaZip,
          );
      if (!mounted) return;

      // La conexión anterior quedó cerrada al reemplazar el archivo:
      // invalidar la BD fuerza una instancia nueva contra el archivo
      // restaurado en el próximo uso de cualquier provider.
      ref.invalidate(appDatabaseProvider);

      await ref.read(soundFeedbackProvider).success();
      _snack(
        'Backup restaurado: ${info.nombreArchivo} '
        '(${_fmtFecha(info.fecha)})',
      );
      await _cargarInfo();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error restaurando backup: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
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
          const Positioned(
            top: -90,
            left: -70,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x4D00FF9D), Color(0x0000FF9D)],
                ),
              ),
              child: SizedBox(width: 280, height: 280),
            ),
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
                            Icons.backup_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Backup — Restaurar y exportar',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Fluxo GO · ZIP + SHA-256 local',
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

                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Base de datos local'),
                          Text(
                            _rutaDb ?? 'Pulsa «Actualizar info» para consultar.',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          if (_tamanoDb != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Tamaño: ${_fmtTamano(_tamanoDb!)}',
                              style: const TextStyle(
                                color: AppTheme.accentGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 44,
                            child: GlassButton(
                              onPressed: _procesando ? null : _cargarInfo,
                              color: AppTheme.accentCyan,
                              child: const Text(
                                'Actualizar info e historial',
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
                  ),
                  const SizedBox(height: 16),

                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Exportar backup'),
                          const Text(
                            'Genera un ZIP con la base completa + manifiesto '
                            'con SHA-256, y compártelo donde quieras '
                            '(USB, nube, correo).',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 50,
                            child: GlassButton(
                              onPressed: _procesando ? null : _exportar,
                              child: const Text(
                                'Exportar backup ZIP',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Restaurar backup'),
                          const Text(
                            'Elige un ZIP exportado antes. Se verifica el '
                            'SHA-256 contra el manifiesto antes de tocar la '
                            'base actual, y se guarda una copia '
                            '`.pre_restore`.',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 50,
                            child: GlassButton(
                              onPressed: _procesando ? null : _restaurar,
                              color: AppTheme.accentDanger,
                              child: const Text(
                                'Elegir ZIP y restaurar',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  _titulo('Historial en esta base'),
                  if (_historial.isEmpty)
                    const GlassCard(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Sin backups registrados todavía.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  else
                    ..._historial.map(
                      (b) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassCard(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.archive_rounded,
                                  color: AppTheme.accentGreen,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b.nombreArchivo,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${b.tipo} · ${_fmtTamano(b.tamano)} · '
                                        '${_fmtFecha(b.fecha)}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
