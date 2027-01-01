import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxo_go/core/errors/app_exception.dart';
import 'package:fluxo_go/database/app_database.dart' as app_db;
import 'package:fluxo_go/features/users/data/datasources/usuario_local_datasource.dart';
import 'package:fluxo_go/features/users/data/repositories/usuario_repository_impl.dart';
import 'package:fluxo_go/features/users/domain/repositories/usuario_repository.dart';
import 'package:fluxo_go/features/users/domain/usecases/actualizar_usuario.dart';
import 'package:fluxo_go/features/users/domain/usecases/autenticar_usuario.dart';
import 'package:fluxo_go/features/users/domain/usecases/crear_usuario.dart';
import 'package:fluxo_go/features/users/domain/usecases/listar_usuarios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late UsuarioRepository repo;
  late CrearUsuario crear;
  late AutenticarUsuario autenticar;
  late ActualizarUsuario actualizar;
  late ListarUsuarios listar;

  setUp(() {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    repo = UsuarioRepositoryImpl(UsuarioLocalDatasource(db));
    crear = CrearUsuario(repo);
    autenticar = AutenticarUsuario(repo);
    actualizar = ActualizarUsuario(repo);
    listar = ListarUsuarios(repo);
  });

  tearDown(() async {
    await db.close();
  });

  test('hashPin es determinista, ligado al username y de 64 chars', () {
    expect(hashPin('Admin', '1234'), hashPin('admin', '1234'));
    expect(hashPin('admin', '1234'), isNot(hashPin('cajero', '1234')));
    expect(hashPin('admin', '1234'), hasLength(64));
  });

  test('crear usuario cajero y autenticar con PIN correcto', () async {
    final u = await crear.call(
      username: 'Cajero Uno',
      rol: 'cajero',
      pin: '1234',
    );

    expect(u.id, isNotNull);
    expect(u.username, 'cajero uno'); // normalizado a lowercase
    expect(u.rol, 'cajero');
    expect(u.activo, isTrue);

    final sesion = await autenticar.call('Cajero Uno', '1234');
    expect(sesion.id, u.id);
    expect(sesion.rol, 'cajero');
  });

  test('autenticar con PIN incorrecto lanza AuthException', () async {
    await crear.call(username: 'pedro', rol: 'cajero', pin: '4321');

    expect(
      () => autenticar.call('pedro', '9999'),
      throwsA(isA<AuthException>()),
    );
  });

  test('autenticar usuario inactivo lanza AuthException', () async {
    final u = await crear.call(username: 'lucia', rol: 'cajero', pin: '1111');
    await actualizar.call(u.copyWith(activo: false));

    expect(
      () => autenticar.call('lucia', '1111'),
      throwsA(isA<AuthException>()),
    );
  });

  test(
    'username duplicado (case-insensitive) lanza ValidationException',
    () async {
      await crear.call(username: 'ana', rol: 'cajero', pin: '1234');

      expect(
        () => crear.call(username: 'ANA', rol: 'cajero', pin: '5678'),
        throwsA(isA<ValidationException>()),
      );
    },
  );

  test('PIN inválido, rol inválido y username corto se rechazan', () async {
    expect(
      () => crear.call(username: 'carlos', rol: 'cajero', pin: '12'),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => crear.call(username: 'carlos', rol: 'super', pin: '1234'),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => crear.call(username: 'ab', rol: 'cajero', pin: '1234'),
      throwsA(isA<ValidationException>()),
    );
  });

  test('no se puede desactivar ni degradar al último admin activo', () async {
    final admin = await crear.call(username: 'root', rol: 'admin', pin: '9999');

    expect(
      () => actualizar.call(admin.copyWith(activo: false)),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => actualizar.call(admin.copyWith(rol: 'cajero')),
      throwsA(isA<ValidationException>()),
    );

    // Con un segundo admin activo, sí se puede desactivar al primero.
    await crear.call(username: 'segundo', rol: 'admin', pin: '8888');
    await actualizar.call(admin.copyWith(activo: false));

    final lista = await listar.call();
    final root = lista.firstWhere((u) => u.id == admin.id);
    expect(root.activo, isFalse);
  });
}
