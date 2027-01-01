import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/features/customers/data/datasources/cliente_local_datasource.dart';
import 'package:fluxo_go/features/customers/data/datasources/fiado_local_datasource.dart';
import 'package:fluxo_go/features/customers/data/repositories/cliente_repository_impl.dart';
import 'package:fluxo_go/features/customers/data/repositories/fiado_repository_impl.dart';
import 'package:fluxo_go/features/customers/domain/entities/cliente.dart';
import 'package:fluxo_go/features/customers/domain/entities/fiado_credito.dart';
import 'package:fluxo_go/features/customers/domain/repositories/cliente_repository.dart';
import 'package:fluxo_go/features/customers/domain/repositories/fiado_repository.dart';
import 'package:fluxo_go/features/customers/domain/usecases/actualizar_cliente.dart';
import 'package:fluxo_go/features/customers/domain/usecases/autoguardar_cliente.dart';
import 'package:fluxo_go/features/customers/domain/usecases/buscar_clientes.dart';
import 'package:fluxo_go/features/customers/domain/usecases/crear_cliente.dart';
import 'package:fluxo_go/features/customers/domain/usecases/listar_clientes.dart';
import 'package:fluxo_go/features/customers/domain/usecases/listar_fiados.dart';
import 'package:fluxo_go/features/customers/domain/usecases/obtener_cliente_por_id.dart';
import 'package:fluxo_go/features/customers/domain/usecases/registrar_abono.dart';
import 'package:fluxo_go/features/sales/presentation/providers/venta_providers.dart';

/// Datasource de clientes sobre la única base de datos de la app
/// (`appDatabaseProvider` vive en Ventas para compartir la conexión).
final clienteDatasourceProvider = Provider<ClienteLocalDatasource>((ref) {
  return ClienteLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Datasource de fiados sobre la misma conexión.
final fiadoDatasourceProvider = Provider<FiadoLocalDatasource>((ref) {
  return FiadoLocalDatasource(ref.watch(appDatabaseProvider));
});

/// Repositorio de clientes (implementación data).
final clienteRepositoryProvider = Provider<ClienteRepository>((ref) {
  return ClienteRepositoryImpl(ref.watch(clienteDatasourceProvider));
});

/// Repositorio de fiados (implementación data).
final fiadoRepositoryProvider = Provider<FiadoRepository>((ref) {
  return FiadoRepositoryImpl(ref.watch(fiadoDatasourceProvider));
});

/// Caso de uso: crear cliente.
final crearClienteProvider = Provider<CrearCliente>((ref) {
  return CrearCliente(ref.watch(clienteRepositoryProvider));
});

/// Caso de uso: actualizar cliente.
final actualizarClienteProvider = Provider<ActualizarCliente>((ref) {
  return ActualizarCliente(ref.watch(clienteRepositoryProvider));
});

/// Caso de uso: listar clientes.
/// Caso de uso: obtener cliente por id (detalle de venta).
final obtenerClientePorIdProvider = Provider<ObtenerClientePorId>((ref) {
  return ObtenerClientePorId(ref.watch(clienteRepositoryProvider));
});

final listarClientesProvider = Provider<ListarClientes>((ref) {
  return ListarClientes(ref.watch(clienteRepositoryProvider));
});

/// Caso de uso: buscar clientes por nombre/teléfono.
final buscarClientesProvider = Provider<BuscarClientes>((ref) {
  return BuscarClientes(ref.watch(clienteRepositoryProvider));
});

/// Caso de uso: autoguardar cliente por teléfono.
final autoguardarClienteProvider = Provider<AutoguardarClientePorTelefono>(
  (ref) => AutoguardarClientePorTelefono(ref.watch(clienteRepositoryProvider)),
);

/// Caso de uso: listar fiados.
final listarFiadosProvider = Provider<ListarFiados>((ref) {
  return ListarFiados(ref.watch(fiadoRepositoryProvider));
});

/// Caso de uso: registrar abono a un fiado.
final registrarAbonoProvider = Provider<RegistrarAbono>((ref) {
  return RegistrarAbono(ref.watch(fiadoRepositoryProvider));
});

/// Clientes activos para selector del POS y pantalla de clientes.
final clientesActivosProvider = FutureProvider<List<Cliente>>((ref) {
  return ref.watch(listarClientesProvider).call(soloActivos: true);
});

/// Búsqueda reactiva de clientes por texto.
final busquedaClientesProvider = FutureProvider.family<List<Cliente>, String>((
  ref,
  query,
) {
  return ref.watch(buscarClientesProvider).call(query);
});

/// Fiados pendientes/parciales (por cobrar).
final fiadosPendientesProvider = FutureProvider<List<FiadoCredito>>((ref) {
  return ref.watch(listarFiadosProvider).call(estado: 'pendiente');
});
