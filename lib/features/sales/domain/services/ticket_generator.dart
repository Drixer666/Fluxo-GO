import 'package:fluxo_go/core/utils/currency.dart';

import '../entities/venta.dart';

/// Genera el comprobante/ticket de venta en texto plano monoespaciado.
///
/// Salida de ~38 columnas: legible al compartir por WhatsApp/correo
/// (share_plus) o imprimir en impresoras térmicas básicas. No depende
/// de Flutter ni Drift: entrada [Venta], salida String.
class TicketGenerator {
  TicketGenerator._();

  static const int ancho = 38;

  /// Monto determinista para el ticket: `toStringAsFixed(2)` produce
  /// siempre "21.00". `CurrencyUtils.formatRaw` (intl con locale
  /// 'es_PE') devuelve "21,00" cuando los datos de locale no están
  /// cargados (entorno de test y app sin inicialización intl), y un
  /// comprobante compartido no puede depender del estado del locale.
  static String _monto(double valor) => valor.toStringAsFixed(2);

  /// Construye el ticket de [venta].
  ///
  /// [nombreCliente], [nombreCajero] y [nombreCaja] son opcionales:
  /// las líneas correspondientes se omiten si llegan nulas/vacías.
  ///
  /// [nombreNegocio] / [telefonoNegocio] vienen de la configuración del
  /// negocio (Fase 1): si hay nombre reemplaza al encabezado «FLUXO GO»
  /// y el teléfono se imprime debajo. Sin datos, comportamiento clásico.
  static String generar({
    required Venta venta,
    String? nombreCliente,
    String? nombreCajero,
    String? nombreCaja,
    String? nombreNegocio,
    String? telefonoNegocio,
    Map<String, String>? etiquetasMetodo,
  }) {
    final b = StringBuffer();
    void linea([String txt = '']) => b.writeln(txt);
    void separador() => linea('=' * ancho);
    void fino() => linea('-' * ancho);

    separador();
    linea(_centro(_noVacio(nombreNegocio) ? nombreNegocio! : 'FLUXO GO'));
    if (_noVacio(telefonoNegocio)) {
      linea(_centro('Tel.: ${telefonoNegocio!.trim()}'));
    }
    linea(
      _centro(
        venta.tipo == 'fiado' ? 'Comprobante de fiado' : 'Comprobante de venta',
      ),
    );
    if (venta.estaAnulada) {
      linea(_centro('** VENTA ANULADA **'));
      final motivo = venta.motivoAnulacion;
      if (motivo != null && motivo.trim().isNotEmpty) {
        linea(_centro('Motivo: ${motivo.trim()}'));
      }
    }
    separador();
    linea('Folio  : ${venta.folio}');
    linea('Fecha  : ${_fecha(venta.fecha)}');
    if (_noVacio(nombreCaja)) linea('Caja   : $nombreCaja');
    if (_noVacio(nombreCajero)) linea('Cajero : $nombreCajero');
    if (_noVacio(nombreCliente)) linea('Cliente: $nombreCliente');
    fino();

    for (final item in venta.items) {
      linea(
        _dosColumnas(
          '${CurrencyUtils.cantidad(item.cantidad)} x ${item.nombreSnapshot}',
          _monto(item.subtotal),
        ),
      );
    }

    fino();
    linea(_dosColumnas('Subtotal', _monto(venta.subtotal)));
    if (venta.descuento > 0) {
      linea(_dosColumnas('Descuento', '-${_monto(venta.descuento)}'));
    }
    linea(_dosColumnas('TOTAL', _monto(venta.total)));
    fino();

    linea(
      'Pago: ${etiquetaMetodo(venta.metodoPago, etiquetas: etiquetasMetodo)}',
    );
    if (venta.pagos.length > 1) {
      for (final pago in venta.pagos) {
        linea(
          '  ${etiquetaMetodo(pago.metodoCodigo, etiquetas: etiquetasMetodo)}: '
          '${_monto(pago.monto)}',
        );
      }
    } else if (venta.pagos.length == 1) {
      linea('Monto: ${_monto(venta.pagos.single.monto)}');
    }
    if (venta.vuelto > 0) {
      linea('Vuelto: ${_monto(venta.vuelto)}');
    }
    if (venta.tieneSaldoPendiente) {
      linea(
        'Saldo fiado pendiente: '
        '${_monto(venta.saldoPendiente)}',
      );
    }

    fino();
    linea(_centro('¡Gracias por su compra!'));
    linea(_centro('Comprobante local — Fluxo GO'));
    separador();
    return b.toString();
  }

  static bool _noVacio(String? texto) =>
      texto != null && texto.trim().isNotEmpty;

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

  /// Etiqueta legible de un método de pago (reutilizada por la
  /// pantalla de detalle de venta).
  /// Etiqueta de un método: nombre configurado si viene en
  /// [etiquetas] (medios custom de Fase 2); si no, la clásica por código
  /// (capitalizada para códigos nuevos sin etiqueta).
  static String etiquetaMetodo(
    String codigo, {
    Map<String, String>? etiquetas,
  }) {
    final custom = etiquetas?[codigo]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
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
        if (codigo.isEmpty) return codigo;
        final limpio = codigo.replaceAll('_', ' ');
        return limpio[0].toUpperCase() + limpio.substring(1);
    }
  }
}
