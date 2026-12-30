import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluxo_go/app/app.dart';

void main() {
  // Contenedor de Riverpod como único sistema DI / estado de la app.
  runApp(
    const ProviderScope(
      child: FluxoGoApp(),
    ),
  );
}
