import '../../../../core/utils/currency.dart';
import '../entities/venta.dart';

/// Genera el comprobante/ticket de venta en texto plano monoespaciado.
///
/// Salida de ~38 columnas: legible al compartir por WhatsApp/correo
/// (share_plus) o imprimir en impresoras térmicas básicas. No depende
/// de Flutter ni Drift: entrada [Venta], salida String.
class TicketGenerator {
  TicketGenerator._();

  static const int ancho = 38;

  /// Construye el ticket de [venta].
  ///
  /// [nombreCliente], [nombreCajero] y [nombreCaja] son opcionales:
  /// las líneas correspondientes se omiten si llegan nulas/vacías.
  static String generar({
    required Venta venta,
    String? nombreCliente,
    String? nombreCajero,
    String? nombreCaja,
  }) {
    final b = StringBuffer();
    void linea([String txt = '']) => b.writeln(txt);
    void separador() => linea('=' * ancho);
    void fino() => linea('-' * ancho);

    separador();
    linea(_centro('FLUXO GO'));
    linea(_centro(venta.tipo == 'fiado' ? 'Comprobante de fiado' : 'Comprobante de venta'));
    separador();
    linea('Folio  : ${venta.folio}');
    linea('Fecha  : ${_fecha(venta.fecha)}');
    if (_noVacio(nombreCaja)) linea('Caja   : $nombreCaja');
    if (_noVacio(nombreCajero)) linea('Cajero : $nombreCajero');
    if (_noVacio(nombreCliente)) linea('Cliente: $nombreCliente');
    fino();

    for (final item in venta.items) {
      linea(_dosColumnas('${item.cantidad} x ${item.nombreSnapshot}',
          CurrencyUtils.formatRaw(item.subtotal)));
    }

    fino();
    linea(_dosColumnas('Subtotal', CurrencyUtils.formatRaw(venta.subtotal)));
    if (venta.descuento > 0) {
      linea(_dosColumnas('Descuento', '-${CurrencyUtils.formatRaw(venta.descuento)}'));
    }
    if (venta.impuesto > 0) {
      linea(_dosColumnas('Impuesto', CurrencyUtils.formatRaw(venta.impuesto)));
    }
    linea(_dosColumnas('TOTAL', CurrencyUtils.formatRaw(venta.total)));
    fino();

    linea('Pago: ${_etiquetaMetodo(venta.metodoPago)}');
    if (venta.pagos.length > 1) {
      for (final pago in venta.pagos) {
        linea('  ${_etiquetaMetodo(pago.metodoCodigo)}: '
            '${CurrencyUtils.formatRaw(pago.monto)}');
      }
    } else if (venta.pagos.length == 1) {
      linea('Monto: ${CurrencyUtils.formatRaw(venta.pagos.single.monto)}');
    }
    if (venta.vuelto > 0) {
      linea('Vuelto: ${CurrencyUtils.formatRaw(venta.vuelto)}');
    }
    if (venta.tieneSaldoPendiente) {
      linea('Saldo fiado pendiente: '
          '${CurrencyUtils.formatRaw(venta.saldoPendiente)}');
    }

    fino();
    linea(_centro('¡Gracias por su compra!'));
    linea(_centro('Comprobante local — Fluxo GO'));
    separador();
    return b.toString();
  }

  static bool _noVacio(String? texto) => texto != null && texto.trim().isNotEmpty;

  static String _centro(String txt) {
    if (txt.length >= ancho) return txt;
    final izq = ((ancho - txt.length) / 2).floor();
    return ' ' * izq + txt;
  }

  /// Alinea izquierda/derecha en [ancho] columnas; si no cabe, trunca
  /// la izquierda dejando al menos un espacio antes del monto.
  static String _dosColumnas(String izq, String der) {
    final espacio = ancho - izq.length - der.length;
    if (espacio >= 1) return izq + ' ' * espacio + der;
    final maxIzq = ancho - der.length - 1;
    final cortado = izq.length > maxIzq ? izq.substring(0, maxIzq) : izq;
    return '$cortado $der';
  }

  static String _fecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}/${f.year} '
        '${dos(f.hour)}:${dos(f.minute)}';
  }

  static String _etiquetaMetodo(String codigo) {
    switch (codigo) {
      case 'efectivo':
        return 'Efectivo';
      case 'yape':
        return 'Yape';
      case 'plin':
        return 'Plin';
      case 'tarjeta':
        return 'Tarjeta';
      case 'transferencia':
        return 'Transferencia';
      case 'fiado':
        return 'Fiado (crédito)';
      case 'mixto':
        return 'Pago mixto';
      default:
        return codigo;
    }
  }
}
