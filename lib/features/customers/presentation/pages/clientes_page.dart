import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Pantalla de clientes y fiados: alta, búsqueda, deuda y abonos.
///
/// Conectada a los casos de uso de clientes/fiados y a invalidación
/// de providers tras cada escritura.
class ClientesPage extends ConsumerStatefulWidget {
  const ClientesPage({super.key});

  @override
  ConsumerState<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends ConsumerState<ClientesPage> {
  final _nombreCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _direccionCtrl = TextEditingController();
  final _creditoCtrl = TextEditingController(text: '0');
  final _busquedaCtrl = TextEditingController();
  final _montoAbonoCtrl = TextEditingController();
  final _referenciaAbonoCtrl = TextEditingController();

  String _busquedaQuery = '';
  int? _fiadoSeleccionadoId;
  String _metodoAbono = 'efectivo';
  bool _procesando = false;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _telefonoCtrl.dispose();
    _direccionCtrl.dispose();
    _creditoCtrl.dispose();
    _busquedaCtrl.dispose();
    _montoAbonoCtrl.dispose();
    _referenciaAbonoCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _mostrarError(String message) async {
    _snack(message);
    await ref.read(soundFeedbackProvider).error();
  }

  void _invalidarListas() {
    ref.invalidate(clientesActivosProvider);
    ref.invalidate(busquedaClientesProvider);
    ref.invalidate(fiadosPendientesProvider);
  }

  Future<void> _crearCliente() async {
    final creditoTexto = _creditoCtrl.text.trim();
    final credito =
        creditoTexto.isEmpty ? 0.0 : _parseDouble(creditoTexto);
    if (credito == null) {
      await _mostrarError('Ingresa un crédito disponible válido');
      return;
    }

    setState(() => _procesando = true);
    try {
      final cliente = await ref.read(crearClienteProvider).call(
            Cliente(
              nombre: _nombreCtrl.text,
              telefono:
                  _telefonoCtrl.text.trim().isEmpty
                      ? null
                      : _telefonoCtrl.text.trim(),
              direccion:
                  _direccionCtrl.text.trim().isEmpty
                      ? null
                      : _direccionCtrl.text.trim(),
              creditoDisponible: credito,
            ),
          );
      if (!mounted) return;
      await ref.read(soundFeedbackProvider).success();
      _snack('Cliente creado: ${cliente.nombre} (id ${cliente.id})');
      _nombreCtrl.clear();
      _telefonoCtrl.clear();
      _direccionCtrl.clear();
      _creditoCtrl.text = '0';
      _invalidarListas();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error creando cliente: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _registrarAbono() async {
    final fiadoId = _fiadoSeleccionadoId;
    if (fiadoId == null) {
      await _mostrarError('Selecciona un fiado pendiente');
      return;
    }
    final monto = _parseDouble(_montoAbonoCtrl.text);
    if (monto == null || monto <= 0) {
      await _mostrarError('Ingresa un monto de abono mayor a 0');
      return;
    }

    setState(() => _procesando = true);
    try {
      final actualizado = await ref.read(registrarAbonoProvider).call(
            fiadoId: fiadoId,
            monto: monto,
            metodoCodigo: _metodoAbono,
            referencia: _referenciaAbonoCtrl.text,
          );
      if (!mounted) return;
      await ref.read(soundFeedbackProvider).success();
      _snack(
        actualizado.estaPagado
            ? 'Fiado pagado por completo 🎉'
            : 'Abono registrado. Saldo restante: '
              '${CurrencyUtils.format(actualizado.saldo)}',
      );
      _montoAbonoCtrl.clear();
      _referenciaAbonoCtrl.clear();
      setState(() => _fiadoSeleccionadoId = null);
      _invalidarListas();
    } on AppException catch (e) {
      if (mounted) await _mostrarError(e.message);
    } catch (e) {
      if (mounted) await _mostrarError('Error registrando el abono: $e');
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
    final clientesAsync = _busquedaQuery.isEmpty
        ? ref.watch(clientesActivosProvider)
        : ref.watch(busquedaClientesProvider(_busquedaQuery));
    final fiadosAsync = ref.watch(fiadosPendientesProvider);
    final clientesParaMapa = clientesAsync.maybeWhen(
      data: (lista) => lista,
      orElse: () => const <Cliente>[],
    );
    final nombrePorClienteId = {
      for (final c in clientesParaMapa) c.id: c.nombre,
    };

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
            bottom: -100,
            right: -80,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x3300F2FF), Color(0x0000F2FF)],
                ),
              ),
              child: SizedBox(width: 300, height: 300),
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
                            Icons.people_rounded,
                            color: AppTheme.accentGreen,
                            size: 36,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Clientes — Fiados y créditos',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Fluxo GO · Deuda y abonos',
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

                  // --- Nuevo cliente ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Nuevo cliente'),
                          TextField(
                            controller: _nombreCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _telefonoCtrl,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                    labelText: 'Teléfono (opc.)',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _direccionCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Dirección (opc.)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _creditoCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Crédito disponible S/',
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 48,
                            child: GlassButton(
                              onPressed: _procesando ? null : _crearCliente,
                              child: const Text(
                                'Guardar cliente',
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

                  // --- Lista de clientes ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Clientes'),
                          TextField(
                            controller: _busquedaCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Buscar por nombre o teléfono',
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: AppTheme.accentCyan,
                              ),
                            ),
                            onChanged: (v) =>
                                setState(() => _busquedaQuery = v.trim()),
                          ),
                          const SizedBox(height: 10),
                          clientesAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                            error: (e, _) => Text(
                              'No se pudieron cargar los clientes: $e',
                              style: const TextStyle(
                                color: AppTheme.accentDanger,
                              ),
                            ),
                            data: (clientes) {
                              if (clientes.isEmpty) {
                                return const Text(
                                  'Sin clientes. Crea el primero arriba.',
                                  style: TextStyle(color: Colors.white70),
                                );
                              }
                              return Column(
                                children: clientes.take(30).map((c) {
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.person_outline,
                                      color: c.tieneDeuda
                                          ? AppTheme.accentDanger
                                          : AppTheme.accentCyan,
                                    ),
                                    title: Text(
                                      c.nombre,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${c.telefono ?? 'Sin teléfono'} · '
                                      'Crédito ${CurrencyUtils.format(c.creditoDisponible)}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                    trailing: Text(
                                      CurrencyUtils.format(c.deudaTotal),
                                      style: TextStyle(
                                        color: c.tieneDeuda
                                            ? AppTheme.accentDanger
                                            : AppTheme.accentGreen,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // --- Abonos ---
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _titulo('Abonar a un fiado'),
                          fiadosAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                            error: (e, _) => Text(
                              'No se pudieron cargar los fiados: $e',
                              style: const TextStyle(
                                color: AppTheme.accentDanger,
                              ),
                            ),
                            data: (fiados) {
                              if (fiados.isEmpty) {
                                return const Text(
                                  'Sin fiados pendientes. Todo cobrado 🎉',
                                  style: TextStyle(color: Colors.white70),
                                );
                              }
                              return Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  DropdownButtonFormField<int>(
                                    value: _fiadoSeleccionadoId,
                                    decoration: const InputDecoration(
                                      labelText: 'Fiado pendiente',
                                    ),
                                    items: fiados.map((f) {
                                      final nombre =
                                          nombrePorClienteId[f.clienteId] ??
                                              'Cliente ${f.clienteId}';
                                      return DropdownMenuItem<int>(
                                        value: f.id,
                                        child: Text(
                                          '$nombre · Saldo '
                                          '${CurrencyUtils.format(f.saldo)}',
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (v) => setState(
                                      () => _fiadoSeleccionadoId = v,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _montoAbonoCtrl,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: 'Monto S/',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: DropdownButtonFormField<String>(
                                          value: _metodoAbono,
                                          decoration: const InputDecoration(
                                            labelText: 'Método',
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: 'efectivo',
                                              child: Text('Efectivo'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'yape',
                                              child: Text('Yape'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'plin',
                                              child: Text('Plin'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'tarjeta',
                                              child: Text('Tarjeta'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'transferencia',
                                              child: Text('Transferencia'),
                                            ),
                                          ],
                                          onChanged: (v) {
                                            if (v != null) {
                                              setState(
                                                () => _metodoAbono = v,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _referenciaAbonoCtrl,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Referencia (Yape/Plin/transf. opc.)',
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    height: 48,
                                    child: GlassButton(
                                      onPressed: _procesando
                                          ? null
                                          : _registrarAbono,
                                      color: AppTheme.accentCyan,
                                      child: const Text(
                                        'Registrar abono',
                                        style: TextStyle(
                                          color: Colors.black,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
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
