import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:fluxo_go/core/utils/currency.dart';
import 'package:fluxo_go/features/cash_drawer/domain/entities/corte_caja.dart';
import 'package:fluxo_go/features/sales/domain/entities/venta.dart';
import 'package:fluxo_go/features/sales/domain/services/ticket_generator.dart';

/// Generador de bytes ESC/POS para impresoras térmicas de 58/80 mm
/// (Fase 2.3). Puro Dart (sin Flutter): entrada entidades, salida bytes
/// listos para `PrintBluetoothThermal.writeBytes`.
///
/// El logo se renderiza monocromo (tramado Bayer 4×4) con `GS v 0`. Si
/// la ruta del logo no existe en este dispositivo (p. ej. la config
/// sincronizó desde otro teléfono), se **omite en silencio** — el ticket
/// nunca falla por la imagen.
class EscPosTicketBuilder {
  EscPosTicketBuilder({this.anchoMm = 80});

  /// Ancho del papel: 58 mm (32 columnas) u 80 mm (48 columnas).
  final int anchoMm;

  int get columnas => anchoMm <= 58 ? 32 : 48;

  static const List<int> _init = [0x1B, 0x40]; // ESC @
  static const List<int> _centro = [0x1B, 0x61, 0x01]; // ESC a 1
  static const List<int> _izquierda = [0x1B, 0x61, 0x00]; // ESC a 0
  static const List<int> _negritaOn = [0x1B, 0x45, 0x01];
  static const List<int> _negritaOff = [0x1B, 0x45, 0x00];
  static const List<int> _corte = [0x1D, 0x56, 66, 0x00]; // GS V 66

  /// Ticket de venta completo (con logo si existe la ruta local).
  Future<List<int>> buildVenta({
    required Venta venta,
    String? nombreNegocio,
    String? telefonoNegocio,
    String? logoRuta,
    Map<String, String>? etiquetasMetodo,
  }) async {
    final out = <int>[..._init];
    out.addAll(await _logo(logoRuta));
    out.addAll(_centro);
    out.addAll(_negritaOn);
    out.addAll(
      _texto(
        _centrar(
          (nombreNegocio?.trim().isNotEmpty ?? false)
              ? nombreNegocio!.trim()
              : 'FLUXO GO',
        ),
      ),
    );
    out.addAll(_negritaOff);
    if (telefonoNegocio != null && telefonoNegocio.trim().isNotEmpty) {
      out.addAll(_texto(_centrar('Tel.: ${telefonoNegocio.trim()}')));
    }
    out.addAll(
      _texto(
        _centrar(
          venta.tipo == 'fiado'
              ? 'Comprobante de fiado'
              : 'Comprobante de venta',
        ),
      ),
    );
    if (venta.estaAnulada) {
      out.addAll(_texto(_centrar('** VENTA ANULADA **')));
    }
    out.addAll(_izquierda);
    out.addAll(_texto('${'=' * columnas}\n'));
    out.addAll(_texto('Folio: ${venta.folio}\n'));
    out.addAll(_texto('Fecha: ${_fecha(venta.fecha)}\n'));
    out.addAll(_texto('${'-' * columnas}\n'));
    for (final item in venta.items) {
      final cant = item.cantidad == item.cantidad.roundToDouble()
          ? '${item.cantidad.toInt()}'
          : item.cantidad.toString();
      out.addAll(
        _texto(
          _dosColumnas('$cant x ${item.nombreSnapshot}', _monto(item.subtotal)),
        ),
      );
    }
    out.addAll(_texto('${'-' * columnas}\n'));
    out.addAll(_texto(_dosColumnas('Subtotal', _monto(venta.subtotal))));
    if (venta.descuento > 0) {
      out.addAll(
        _texto(_dosColumnas('Descuento', '-${_monto(venta.descuento)}')),
      );
    }
    out.addAll(_negritaOn);
    out.addAll(_texto(_dosColumnas('TOTAL', _monto(venta.total))));
    out.addAll(_negritaOff);
    out.addAll(_texto('${'-' * columnas}\n'));
    out.addAll(
      _texto(
        'Pago: ${TicketGenerator.etiquetaMetodo(venta.metodoPago, etiquetas: etiquetasMetodo)}\n',
      ),
    );
    for (final pago in venta.pagos) {
      out.addAll(
        _texto(
          _dosColumnas(
            '  ${TicketGenerator.etiquetaMetodo(pago.metodoCodigo, etiquetas: etiquetasMetodo)}',
            _monto(pago.monto),
          ),
        ),
      );
    }
    if (venta.vuelto > 0) {
      out.addAll(_texto(_dosColumnas('Vuelto', _monto(venta.vuelto))));
    }
    if (venta.tieneSaldoPendiente) {
      out.addAll(
        _texto(_dosColumnas('Saldo fiado', _monto(venta.saldoPendiente))),
      );
    }
    out.addAll(_cierre());
    return out;
  }

  /// Ticket de corte de caja (arqueo).
  Future<List<int>> buildCorte({
    required CorteCaja corte,
    required String cajaNombre,
    String? nombreNegocio,
    String? logoRuta,
  }) async {
    final out = <int>[..._init];
    out.addAll(await _logo(logoRuta));
    out.addAll(_centro);
    out.addAll(_negritaOn);
    out.addAll(
      _texto(
        _centrar(
          (nombreNegocio?.trim().isNotEmpty ?? false)
              ? nombreNegocio!.trim()
              : 'FLUXO GO',
        ),
      ),
    );
    out.addAll(_negritaOff);
    out.addAll(_texto(_centrar('Corte de caja')));
    out.addAll(_izquierda);
    out.addAll(_texto('${'=' * columnas}\n'));
    out.addAll(_texto('Caja: $cajaNombre\n'));
    out.addAll(_texto('Fecha: ${_fecha(corte.fecha)}\n'));
    out.addAll(_texto('${'-' * columnas}\n'));
    out.addAll(_texto(_dosColumnas('Efectivo', _monto(corte.totalEfectivo))));
    out.addAll(_texto(_dosColumnas('Yape', _monto(corte.totalYape))));
    out.addAll(_texto(_dosColumnas('Plin', _monto(corte.totalPlin))));
    out.addAll(_texto(_dosColumnas('Tarjeta', _monto(corte.totalTarjeta))));
    out.addAll(
      _texto(_dosColumnas('Transferencia', _monto(corte.totalTransferencia))),
    );
    out.addAll(_texto(_dosColumnas('Fiado', _monto(corte.totalFiado))));
    if (corte.totalEgresosEfectivo > 0) {
      out.addAll(
        _texto(
          _dosColumnas(
            'Egresos efectivo',
            '-${_monto(corte.totalEgresosEfectivo)}',
          ),
        ),
      );
    }
    out.addAll(_texto('${'-' * columnas}\n'));
    out.addAll(_negritaOn);
    out.addAll(_texto(_dosColumnas('Esperado', _monto(corte.saldoEsperado))));
    out.addAll(_texto(_dosColumnas('Real', _monto(corte.saldoReal))));
    out.addAll(_texto(_dosColumnas('Diferencia', _monto(corte.diferencia))));
    out.addAll(_negritaOff);
    out.addAll(_centro);
    out.addAll(_texto(_centrar('Estado: ${corte.estado}')));
    out.addAll(_cierre());
    return out;
  }

  /// Ticket de prueba (botón en Ajustes).
  Future<List<int>> buildPrueba({
    String? nombreNegocio,
    String? logoRuta,
  }) async {
    final out = <int>[..._init];
    out.addAll(await _logo(logoRuta));
    out.addAll(_centro);
    out.addAll(_negritaOn);
    out.addAll(
      _texto(
        _centrar(
          (nombreNegocio?.trim().isNotEmpty ?? false)
              ? nombreNegocio!.trim()
              : 'FLUXO GO',
        ),
      ),
    );
    out.addAll(_negritaOff);
    out.addAll(_texto(_centrar('Impresora térmica OK')));
    out.addAll(_izquierda);
    out.addAll(_texto('${'=' * columnas}\n'));
    out.addAll(_texto(_dosColumnas('Ancho de papel', '$anchoMm mm')));
    out.addAll(_texto(_dosColumnas('Fecha', _fecha(DateTime.now()))));
    out.addAll(_texto('Si lees esto, la impresora funciona.\n'));
    out.addAll(_cierre());
    return out;
  }

  List<int> _cierre() => [...List.filled(3, 0x0A), ..._corte];

  String _centrar(String texto) {
    final limpio = texto.length > columnas
        ? texto.substring(0, columnas)
        : texto;
    final total = columnas - limpio.length;
    final izq = total ~/ 2;
    return '${' ' * izq}$limpio${' ' * (total - izq)}\n';
  }

  String _dosColumnas(String izquierda, String derecha) {
    final espacio = columnas - derecha.length - 1;
    final izq = izquierda.length > espacio
        ? izquierda.substring(0, espacio)
        : izquierda.padRight(espacio);
    return '$izq $derecha\n';
  }

  String _monto(double v) =>
      '${CurrencyUtils.simbolo} ${CurrencyUtils.round2(v).toStringAsFixed(2)}';

  String _fecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}/${f.year} ${dos(f.hour)}:${dos(f.minute)}';
  }

  /// Codifica texto a CP850 (impresoras térmicas): ASCII directo y mapa
  /// para el español usual; lo demás se reemplaza por '?'.
  List<int> _texto(String texto) {
    const mapa = <String, int>{
      'á': 0xA0,
      'é': 0x82,
      'í': 0xA1,
      'ó': 0xA2,
      'ú': 0xA3,
      'ñ': 0xA4,
      'ü': 0x81,
      '¡': 0xAD,
      '¿': 0xA8,
      'Á': 0xB5,
      'É': 0x90,
      'Í': 0xD6,
      'Ó': 0xE0,
      'Ú': 0xE9,
      'Ñ': 0xA5,
      'Ü': 0x9A,
    };
    final out = <int>[];
    for (final ch in texto.split('')) {
      final code = ch.codeUnitAt(0);
      if (code == 0x0A) {
        out.add(0x0A);
      } else if (code < 128) {
        out.add(code);
      } else {
        out.add(mapa[ch] ?? 0x3F);
      }
    }
    return out;
  }

  /// Logo monocromo `GS v 0`. Ante CUALQUIER problema (ruta inexistente
  /// en este dispositivo, imagen corrupta, etc.) devuelve vacío: el
  /// ticket se imprime sin logo, nunca falla.
  Future<List<int>> _logo(String? ruta) async {
    if (ruta == null || ruta.trim().isEmpty) return const [];
    try {
      final archivo = File(ruta);
      if (!archivo.existsSync()) return const [];
      final bytes = await archivo.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return const [];
      final destinoW = anchoMm <= 58 ? 320 : 480;
      final redimensionada = img.copyResize(decoded, width: destinoW);
      final gris = img.grayscale(redimensionada);
      final anchoBytes = (gris.width + 7) ~/ 8;
      final datos = Uint8List(anchoBytes * gris.height);
      const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
      for (var y = 0; y < gris.height; y++) {
        for (var x = 0; x < gris.width; x++) {
          final luminancia = gris.getPixel(x, y).r.toInt();
          final umbral = (bayer[(y % 4) * 4 + (x % 4)] + 0.5) / 16 * 255;
          if (luminancia < umbral) {
            datos[y * anchoBytes + (x ~/ 8)] |= 0x80 >> (x % 8);
          }
        }
      }
      return [
        0x1D,
        0x76,
        0x30,
        0x00,
        anchoBytes & 0xFF,
        (anchoBytes >> 8) & 0xFF,
        gris.height & 0xFF,
        (gris.height >> 8) & 0xFF,
        ...datos,
        0x0A,
      ];
    } catch (_) {
      return const [];
    }
  }
}
