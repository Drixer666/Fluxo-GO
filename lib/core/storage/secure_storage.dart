import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacenamiento seguro de claves (PIN, tokens, configuración sensible).
class SecureStorage {
  SecureStorage._();

  static final SecureStorage _instance = SecureStorage._internal();
  factory SecureStorage() => _instance;
  SecureStorage._internal();

  final _storage = const FlutterSecureStorage();

  Future<void> write(String key, String value) async {
    await _storage.write(key: key, value: value);
  }

  Future<String?> read(String key) async => _storage.read(key: key);

  Future<void> delete(String key) async => _storage.delete(key: key);

  Future<void> clear() async => _storage.deleteAll();
}
