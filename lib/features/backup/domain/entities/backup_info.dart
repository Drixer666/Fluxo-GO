import 'package:equatable/equatable.dart';

/// Entidad de dominio: información de un backup (tabla `backups`).
///
/// `checksum` es el SHA-256 del archivo de base de datos contenido en
/// el ZIP (verificable contra `manifest.json` al restaurar).
class BackupInfo extends Equatable {
  final int? id;
  final String nombreArchivo;
  final String ruta;
  final String tipo; // 'exportar' | 'restaurar'
  final int tamano;
  final String checksum;
  final DateTime fecha;

  const BackupInfo({
    this.id,
    required this.nombreArchivo,
    required this.ruta,
    required this.tipo,
    required this.tamano,
    required this.checksum,
    required this.fecha,
  });

  @override
  List<Object?> get props => [
        id,
        nombreArchivo,
        ruta,
        tipo,
        tamano,
        checksum,
        fecha,
      ];
}
