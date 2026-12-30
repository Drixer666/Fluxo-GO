import 'package:flutter/widgets.dart';

/// Scope que expone el índice de la rama (tab) activa del
/// [StatefulNavigationShell] a toda la subárbol de las branches.
class BranchTickerScope extends InheritedWidget {
  final int currentIndex;

  const BranchTickerScope({
    super.key,
    required this.currentIndex,
    required super.child,
  });

  /// Índice activo; 0 si no hay scope arriba (defensivo: rutas fuera
  /// del shell nunca usan [BranchTickerHost]).
  static int of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<BranchTickerScope>();
    return scope?.currentIndex ?? 0;
  }

  @override
  bool updateShouldNotify(BranchTickerScope oldWidget) =>
      oldWidget.currentIndex != currentIndex;
}

/// Silencia los Tickers de la rama oculta: cuando un tab no es visible,
/// sus animaciones (p. ej. [AppBackground]) dejan de consumir frames.
///
/// Mechanismo estándar de Flutter ([TickerMode]): IndexedStack conserva
/// todas las branches vivas en el árbol, por lo que sin esto los
/// fondos animados de las pestañas ocultas seguirían tickeando.
/// Envuelve cada página de una rama de `StatefulShellRoute` con el
/// índice estático de su rama.
class BranchTickerHost extends StatelessWidget {
  final int index;
  final Widget child;

  const BranchTickerHost({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return TickerMode(
      enabled: BranchTickerScope.of(context) == index,
      child: child,
    );
  }
}
