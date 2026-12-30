/// Excepciones de dominio de la aplicación.
abstract class AppException implements Exception {
  final String message;
  final dynamic source;

  AppException(this.message, [this.source]);

  @override
  String toString() => 'AppException: $message';
}

class DatabaseException extends AppException {
  DatabaseException(super.message, [super.source]);
}

class HardwareException extends AppException {
  HardwareException(super.message, [super.source]);
}

class ValidationException extends AppException {
  ValidationException(super.message, [super.source]);
}

class PaymentException extends AppException {
  PaymentException(super.message, [super.source]);
}

class BackupException extends AppException {
  BackupException(super.message, [super.source]);
}

class AuthException extends AppException {
  AuthException(super.message, [super.source]);
}
