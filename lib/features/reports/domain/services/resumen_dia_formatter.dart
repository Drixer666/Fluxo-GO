import 'package:fluxo_go/core/utils/currency.dart';

import '../../../sales/domain/services/ticket_generator.dart';
import '../entities/resumen_caja_dia.dart';
import '../entities/resumen_dia.dart';

/// Formatea un [ResumenDia] como texto plano monoespaciado (~40
/// columnas) para exportar/compartir (share_plus) o imprimir.
///
/// Misma filosofía que [TicketGenerator]: sin dependencias de Flutter
/// ni Drift. Los montos usan `toStringAsFixed(2)` (determinista);
/// NO se usa intl/`CurrencyUtils.formatRaw`, que según el estado del
/// locale puede devolver coma decimal (lección del Paso 10).
class ResumenDiaFormatter {
  ResumenDiaFormatter._();

  static const int ancho = 40;

  static String formatear(ResumenDia r) {
    final b = StringBuffer();
    void linea([String txt = '']) => b.writeln(txt);
    void separador() => linea('=' * ancho);
    void fino() => linea('-' * ancho);

    separador();
    linea(_centro('FLUXO GO'));
    linea(_centro('Resumen del día ${_fecha(r.fecha)}'));
    separador();
    linea('Ventas vigentes : ${r.numVentas}');
    linea(_dosColumnas('Total ventas', _monto(r.totalVentas)));
    linea(
      _dosColumnas('Anuladas', '${r.numAnuladas} (${_monto(r.totalAnulado)})'),
    );
    fino();

    linea('TOTALES POR MÉTODO DE PAGO');
    for (final m in r.totalesPorMetodo) {
      linea(
        _dosColumnas(TicketGenerator.etiquetaMetodo(m.codigo), _monto(m.monto)),
      );
    }
    linea(_dosColumnas('Mixto (informativo)', _monto(r.totalMixtoInformativo)));
    fino();

    linea('RENTABILIDAD');
    linea(_dosColumnas('Ventas brutas', _monto(r.totalVentas)));
    linea(
      _dosColumnas('Costo de mercadería (COGS)', _monto(r.costoMercaderia)),
    );
    linea(_dosColumnas('Utilidad bruta', _monto(r.utilidadBruta)));
    linea(_dosColumnas('Gastos / egresos', _monto(r.totalGastos)));
    linea(_dosColumnas('Ganancia neta', _monto(r.gananciaNeta)));
    fino();

    linea('CAJAS DEL DÍA');
    if (r.cajas.isEmpty) {
      linea('  (sin turnos de caja este día)');
    } else {
      for (final c in r.cajas) {
        linea(_lineaCaja(c));
      }
    }
    fino();

    linea('PRODUCTOS MÁS VENDIDOS');
    if (r.topProductos.isEmpty) {
      linea('  (sin ventas vigentes)');
    } else {
      var i = 1;
      for (final p in r.topProductos) {
        final izq =
            '${i.toString().padLeft(2)}. '
            '${_truncar(p.nombre, 18)} x${CurrencyUtils.cantidad(p.cantidad)}';
        linea(_dosColumnas(izq, _monto(p.total)));
        linea(_dosColumnas('   margen', _monto(p.margen)));
        i++;
      }
    }
    fino();

    linea('FIADOS DEL DÍA');
    linea(_dosColumnas('Créditos', '${r.numFiados}'));
    linea(_dosColumnas('Financiado', _monto(r.totalFiado)));
    linea(_dosColumnas('Saldo pendiente', _monto(r.saldoPendienteFiados)));
    fino();

    linea('STOCK NEGATIVO (informativo, no bloquea)');
    if (r.avisosStockNegativo == 0) {
      linea('  Sin avisos.');
    } else {
      linea('  ${r.avisosStockNegativo} aviso(s):');
      for (final nombre in r.productosStockNegativo) {
        linea('   - $nombre');
      }
    }

    fino();
    linea(_centro('Resumen local — Fluxo GO'));
    separador();
    return b.toString();
  }

  static String _lineaCaja(ResumenCajaDia c) {
    final etiqueta = c.tieneCorte
        ? 'cerrada${c.corteEstado != null ? ' · ${c.corteEstado}' : ''}'
        : 'abierta';
    final sb = StringBuffer();
    sb.writeln('  ${c.nombre} [$etiqueta]');
    sb.writeln(_dosColumnas('    Apertura', _monto(c.saldoInicial)));
    sb.writeln(_dosColumnas('    Efectivo ventas', _monto(c.ventasEfectivo)));
    sb.writeln(_dosColumnas('    Esperado', _monto(c.saldoEsperado)));
    sb.writeln(
      _dosColumnas(
        '    Real',
        c.saldoReal != null ? _monto(c.saldoReal!) : '— (turno abierto)',
      ),
    );
    sb.writeln(
      _dosColumnas(
        '    Diferencia',
        c.diferencia != null ? _monto(c.diferencia!) : '—',
      ),
    );
    // writeln anterior ya agregó el salto; eliminamos el doble al final.
    final texto = sb.toString();
    return texto.endsWith('\n') ? texto.substring(0, texto.length - 1) : texto;
  }

  static String _monto(double valor) => valor.toStringAsFixed(2);

  static String _centro(String txt) {
    if (txt.length >= ancho) return txt;
    final izq = ((ancho - txt.length) / 2).floor();
    return ' ' * izq + txt;
  }

  static String _dosColumnas(String izq, String der) {
    final espacio = ancho - izq.length - der.length;
    if (espacio >= 1) return izq + ' ' * espacio + der;
    final maxIzq = ancho - der.length - 1;
    final cortado = izq.length > maxIzq ? izq.substring(0, maxIzq) : izq;
    return '$cortado $der';
  }

  static String _truncar(String txt, int max) =>
      txt.length > max ? '${txt.substring(0, max - 1)}…' : txt;

  static String _fecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}/${dos(f.month)}/${f.year}';
  }
}
