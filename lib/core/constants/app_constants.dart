/// Constantes globales de la aplicación Fluxo GO.
class AppConstants {
  AppConstants._();

  static const String packageName = 'com.fluxogo.app';
  static const String appName = 'Fluxo GO';
  static const String version = '1.0.0';

  // Moneda por defecto (Perú)
  static const String currencyCode = 'PEN';
  static const String currencySymbol = 'S/';

  // Los precios incluyen impuestos; no se agrega cargo adicional.
  static const double defaultTaxRate = 0.0;

  // Identificadores de métodos de pago (códigos de base de datos)
  static const String pagoEfectivo = 'efectivo';
  static const String pagoYape = 'yape';
  static const String pagoPlin = 'plin';
  static const String pagoTarjeta = 'tarjeta';
  static const String pagoTransferencia = 'transferencia';
  static const String pagoFiado = 'fiado';
  static const String pagoMixto = 'mixto';

  // Estados de caja
  static const String cajaAbierta = 'abierta';
  static const String cajaCerrada = 'cerrada';

  // Estados de verificación de pagos digitales
  static const String estadoPendiente = 'pendiente';
  static const String estadoVerificado = 'verificado';
  static const String estadoRechazado = 'rechazado';

  // Estados de fiado
  static const String fiadoPendiente = 'pendiente';
  static const String fiadoParcial = 'parcial';
  static const String fiadoPagado = 'pagado';
  static const String fiadoAnulado = 'anulado';
}
