import 'package:flutter/foundation.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fluxo_go/core/errors/app_exception.dart';

/// Configuración de la impresora térmica elegida (por dispositivo, en
/// SharedPreferences — no se sincroniza: cada terminal usa la suya).
class ImpresoraConfig {
  const ImpresoraConfig({
    required this.mac,
    required this.nombre,
    this.anchoMm = 80,
    this.autoImprimir = false,
  });

  final String mac;
  final String nombre;

  /// 58 o 80 (mm).
  final int anchoMm;

  /// Fase 6.3 — modo supermercado: al cobrar, el ticket se envía a
  /// imprimir directamente (sin diálogo ni permisos extra). Si la
  /// impresora falla, la venta NO se ve afectada (aviso breve y
  /// reimpresión desde el historial).
  final bool autoImprimir;
}

/// Transporte Bluetooth hacia la impresora térmica (Fase 2.3) sobre
/// `print_bluetooth_thermal`: lista emparejados, conecta por MAC, escribe
/// los bytes ESC/POS generados por `EscPosTicketBuilder` y desconecta.
class ImpresoraTermicaService {
  static const String _kMac = 'impresora_mac';
  static const String _kNombre = 'impresora_nombre';
  static const String _kAncho = 'impresora_ancho_mm';
  static const String _kAutoImprimir = 'impresora_auto_imprimir';

  /// Configuración guardada (null si nunca se eligió impresora).
  Future<ImpresoraConfig?> leerConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final mac = prefs.getString(_kMac);
    if (mac == null || mac.isEmpty) return null;
    return ImpresoraConfig(
      mac: mac,
      nombre: prefs.getString(_kNombre) ?? mac,
      anchoMm: prefs.getInt(_kAncho) ?? 80,
      autoImprimir: prefs.getBool(_kAutoImprimir) ?? false,
    );
  }

  Future<void> guardarConfig(ImpresoraConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kMac, config.mac);
    await prefs.setString(_kNombre, config.nombre);
    await prefs.setInt(_kAncho, config.anchoMm);
    await prefs.setBool(_kAutoImprimir, config.autoImprimir);
  }

  /// Dispositivos Bluetooth emparejados (la impresora debe estar
  /// emparejada desde los ajustes de Android).
  Future<List<BluetoothInfo>> emparejados() async {
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw HardwareException('El Bluetooth está apagado.');
    }
    if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
      throw HardwareException(
        'Falta el permiso de Bluetooth. Ábrelo desde los ajustes de la app.',
      );
    }
    return PrintBluetoothThermal.pairedBluetooths;
  }

  /// Conecta, escribe los bytes y desconecta. Lanza [HardwareException]
  /// con mensaje en español si algo falla.
  Future<void> imprimir(List<int> bytes, ImpresoraConfig config) async {
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw HardwareException('El Bluetooth está apagado.');
    }
    if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
      throw HardwareException(
        'Falta el permiso de Bluetooth. Ábrelo desde los ajustes de la app.',
      );
    }
    bool conectado = false;
    try {
      conectado = await PrintBluetoothThermal.connect(
        macPrinterAddress: config.mac,
      );
      if (!conectado) {
        throw HardwareException(
          'No se pudo conectar con la impresora ${config.nombre}. '
          'Verifica que esté encendida y emparejada.',
        );
      }
      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        throw HardwareException('La impresora no aceptó el ticket.');
      }
    } catch (e) {
      if (e is HardwareException) rethrow;
      debugPrint('ImpresoraTermicaService.imprimir falló: $e');
      throw HardwareException(
        'Error al imprimir: no se pudo contactar la impresora.',
      );
    } finally {
      if (conectado) {
        try {
          await PrintBluetoothThermal.disconnect;
        } catch (_) {
          // Desconectar es best-effort.
        }
      }
    }
  }
}
