/// Configuración del negocio (Fase 1 — onboarding).
///
/// Se persiste en la tabla `configuracion` (clave/valor, ya sincronizada en
/// la nube desde el esquema v3) con estas claves:
/// `negocio_nombre`, `negocio_moneda_simbolo`, `negocio_moneda_codigo`,
/// `negocio_telefono`, `negocio_logo_ruta`, `onboarding_completado`.
class NegocioConfig {
  const NegocioConfig({
    this.nombre = '',
    this.simboloMoneda = 'S/',
    this.codigoMoneda = 'PEN',
    this.telefono = '',
    this.logoRuta,
    this.nombreUsuario = '',
    this.configurada = false,
  });

  /// Nombre visible del negocio (encabezados de ticket/exportación).
  final String nombre;

  /// Cómo le gusta al dueño que la app lo llame (onboarding inicial).
  final String nombreUsuario;

  /// Símbolo monetario visible (p. ej. `S/`, `$`).
  final String simboloMoneda;

  /// Código de moneda (PEN, USD, MXN, PERSONALIZADA…).
  final String codigoMoneda;

  /// Teléfono de contacto (opcional).
  final String telefono;

  /// Ruta local del logotipo copiado a almacenamiento interno (opcional).
  final String? logoRuta;

  /// true tras guardar u omitir el onboarding al menos una vez. Mientras
  /// sea false, la app muestra el onboarding a pantalla completa al abrir.
  final bool configurada;

  NegocioConfig copyWith({
    String? nombre,
    String? simboloMoneda,
    String? codigoMoneda,
    String? telefono,
    String? logoRuta,
    String? nombreUsuario,
    bool? configurada,
  }) {
    return NegocioConfig(
      nombre: nombre ?? this.nombre,
      simboloMoneda: simboloMoneda ?? this.simboloMoneda,
      codigoMoneda: codigoMoneda ?? this.codigoMoneda,
      telefono: telefono ?? this.telefono,
      logoRuta: logoRuta ?? this.logoRuta,
      nombreUsuario: nombreUsuario ?? this.nombreUsuario,
      configurada: configurada ?? this.configurada,
    );
  }
}
