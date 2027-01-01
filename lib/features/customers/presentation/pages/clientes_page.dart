import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/core/theme/app_theme.dart';
import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';
import 'package:fluxo_go/features/customers/presentation/providers/cliente_providers.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';
import 'package:fluxo_go/core/animation/app_background.dart';
import 'package:fluxo_go/core/widgets/nube_pill.dart';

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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
    final credito = creditoTexto.isEmpty ? 0.0 : _parseDouble(creditoTexto);
    if (credito == null) {
      await _mostrarError('Ingresa un crédito disponible válido');
      return;
    }

    setState(() => _procesando = true);
    try {
      final cliente = await ref
          .read(crearClienteProvider)
          .call(
            Cliente(
              nombre: _nombreCtrl.text,
              telefono: _telefonoCtrl.text.trim().isEmpty
                  ? null
                  : _telefonoCtrl.text.trim(),
              direccion: _direccionCtrl.text.trim().isEmpty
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
      final actualizado = await ref
          .read(registrarAbonoProvider)
          .call(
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

  // ===========================================================================
  // Rediseño 2027 §5 — Clientes y fiados (lista primero + FAB)
  // ===========================================================================

  String _filtroClientes = 'todos';

  BoxDecoration _decoTarjeta({double radio = 16, Color? fondo, Color? borde}) =>
      BoxDecoration(
        color: fondo ?? AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(radio),
        border: Border.all(color: borde ?? AppTheme.borderSubtle),
      );

  Widget _headerClientes() {
    return const Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Clientes', style: AppTheme.tituloPantalla),
              SizedBox(height: 3),
              Text('Fiados y abonos', style: AppTheme.subtituloPantalla),
            ],
          ),
        ),
        const NubePill(),
      ],
    );
  }

  /// Hero TOTAL POR COBRAR: suma de saldos de fiados pendientes +
  /// badge «N con deuda».
  Widget _heroTotalPorCobrar(double total, int conDeuda) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _decoTarjeta(radio: 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('TOTAL POR COBRAR', style: AppTheme.labelSeccion),
                const SizedBox(height: 6),
                Text(
                  CurrencyUtils.format(total),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.montoHero.copyWith(
                    color: AppTheme.coral,
                    fontSize: 30,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surfaceInput,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Text(
              '$conDeuda con deuda',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buscadorClientes() {
    return SizedBox(
      height: 50,
      child: TextField(
        controller: _busquedaCtrl,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: AppTheme.surfaceInput,
          hintText: 'Buscar cliente o teléfono',
          hintStyle: const TextStyle(color: AppTheme.textSecondary),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.borderSubtle),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.borderSubtle),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppTheme.mint, width: 1.5),
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppTheme.coral,
            size: 20,
          ),
        ),
        onChanged: (v) => setState(() => _busquedaQuery = v.trim()),
      ),
    );
  }

  Widget _chipsFiltroClientes() {
    Widget chip(String valor, String etiqueta) {
      final sel = _filtroClientes == valor;
      // «Con deuda» se activa en coral (spec §5.4); el resto en menta.
      final activo = valor == 'deuda' ? AppTheme.coral : AppTheme.mint;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(etiqueta),
          selected: sel,
          selectedColor: activo,
          backgroundColor: AppTheme.surfaceInput,
          side: BorderSide(
            color: sel ? Colors.transparent : AppTheme.borderSubtle,
          ),
          labelStyle: TextStyle(
            color: sel ? AppTheme.textOnAccent : AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          onSelected: (_) => setState(() => _filtroClientes = valor),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('deuda', 'Con deuda'),
          chip('todos', 'Todos'),
          chip('dia', 'Al día'),
        ],
      ),
    );
  }

  Widget _listaClientes(AsyncValue<List<Cliente>> clientesAsync) {
    return clientesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      ),
      error: (e, _) => Text(
        'No se pudieron cargar los clientes: $e',
        style: const TextStyle(color: AppTheme.dangerText),
      ),
      data: (todos) {
        final lista = todos.where((c) {
          switch (_filtroClientes) {
            case 'deuda':
              return c.tieneDeuda;
            case 'dia':
              return !c.tieneDeuda;
            default:
              return true;
          }
        }).toList();
        if (lista.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: _decoTarjeta(),
            child: const Text(
              'Sin clientes que coincidan. Crea el primero con «Nuevo cliente».',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          );
        }
        return Column(
          children: [for (final c in lista.take(40)) _tarjetaCliente(c)],
        );
      },
    );
  }

  Widget _tarjetaCliente(Cliente c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _decoTarjeta(),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    c.tieneDeuda
                        ? '${c.telefono ?? 'Sin teléfono'} · '
                              'Crédito ${CurrencyUtils.format(c.creditoDisponible)}'
                        : 'Al día · Sin deuda',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (c.tieneDeuda) ...[
              Text(
                CurrencyUtils.format(c.deudaTotal),
                style: const TextStyle(
                  fontSize: 15,
                  color: AppTheme.coral,
                  fontWeight: FontWeight.w700,
                ).merge(AppTheme.money),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => _sheetAbonar(c),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.mint,
                  foregroundColor: AppTheme.textOnAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Abonar'),
              ),
            ] else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.mintBgSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  CurrencyUtils.format(0),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.mint,
                    fontWeight: FontWeight.w700,
                  ).merge(AppTheme.money),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Abono a un fiado del cliente (mismo caso de uso de siempre):
  /// dropdown con SUS fiados pendientes + monto + método + referencia.
  Future<void> _sheetAbonar(Cliente c) async {
    final fiados = (ref.read(fiadosPendientesProvider).valueOrNull ?? const [])
        .where((f) => f.clienteId == c.id);
    if (fiados.isEmpty) {
      _snack('${c.nombre} no tiene fiados pendientes.');
      return;
    }
    final primera = fiados.first;
    setState(() => _fiadoSeleccionadoId = primera.id);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Abonar a ${c.nombre}',
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: _fiadoSeleccionadoId,
                    decoration: const InputDecoration(
                      labelText: 'Fiado pendiente',
                    ),
                    items: [
                      for (final f in fiados)
                        DropdownMenuItem<int>(
                          value: f.id,
                          child: Text('Saldo ${CurrencyUtils.format(f.saldo)}'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setSheet(() => _fiadoSeleccionadoId = v);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _montoAbonoCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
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
                          initialValue: _metodoAbono,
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
                              setSheet(() => _metodoAbono = v);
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
                      labelText: 'Referencia (Yape/Plin/transf. opc.)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _procesando
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _registrarAbono();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.mint,
                      foregroundColor: AppTheme.textOnAccent,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(
                      _procesando ? 'Registrando…' : 'Registrar abono',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Nuevo cliente en bottom sheet (FAB): mismos campos y caso de uso.
  Future<void> _mostrarSheetNuevoCliente() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Nuevo cliente',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nombreCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre'),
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
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _procesando
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _crearCliente();
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.mint,
                    foregroundColor: AppTheme.textOnAccent,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(_procesando ? 'Guardando…' : 'Guardar cliente'),
                ),
              ],
            ),
          ),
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
    final fiados = fiadosAsync.valueOrNull ?? const [];
    final totalPorCobrar = fiados.fold<double>(0, (acc, f) => acc + f.saldo);
    final clientes = clientesAsync.valueOrNull ?? const <Cliente>[];
    final conDeuda = clientes.where((c) => c.tieneDeuda).length;

    return Scaffold(
      // FAB pill «Nuevo cliente» (spec §5.6).
      floatingActionButton: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _mostrarSheetNuevoCliente,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.mint,
            foregroundColor: AppTheme.textOnAccent,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
            elevation: 3,
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Nuevo cliente'),
        ),
      ),
      body: Stack(
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headerClientes(),
                  const SizedBox(height: 12),
                  _heroTotalPorCobrar(totalPorCobrar, conDeuda),
                  const SizedBox(height: 12),
                  _buscadorClientes(),
                  const SizedBox(height: 12),
                  _chipsFiltroClientes(),
                  const SizedBox(height: 12),
                  _listaClientes(clientesAsync),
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
