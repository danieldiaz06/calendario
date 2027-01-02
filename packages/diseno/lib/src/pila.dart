import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Pantallas apiladas como en iOS: la de arriba entra desde la derecha y se puede
/// cerrar deslizando desde el borde izquierdo (el dedo arrastra la pantalla).
///
/// [niveles] va del fondo a la cima. Al añadir uno entra con animación; al quitarlo
/// (o al deslizar) sale hacia la derecha. Los niveles conservan su estado.
class PilaDeslizable extends StatefulWidget {
  const PilaDeslizable({super.key, required this.niveles, required this.onVolver});

  final List<Widget> niveles;

  /// Se llama cuando el usuario cierra la pantalla de arriba deslizando.
  /// Debe quitar el último nivel.
  final VoidCallback onVolver;

  @override
  State<PilaDeslizable> createState() => _PilaDeslizableState();
}

/// Ancho de la franja del borde izquierdo que acepta el gesto.
const double _franja = 28;

class _PilaDeslizableState extends State<PilaDeslizable> with SingleTickerProviderStateMixin {
  // 1 = la pantalla de arriba está entera a la vista; 0 = fuera, a la derecha.
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);

  /// Pantalla que está saliendo (ya no está en [widget.niveles]).
  Widget? _saliente;
  bool _cerrandoPorGesto = false;

  /// Pilas de dentro que tienen algo que cerrar: tienen prioridad en el gesto.
  final _hijas = <_PilaDeslizableState>{};
  _PilaDeslizableState? _madre;

  bool get _puedeVolver => widget.niveles.length > 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final madre = context.findAncestorStateOfType<_PilaDeslizableState>();
    if (madre != _madre) {
      _madre?._hijas.remove(this);
      _madre = madre;
    }
    _avisarMadre();
  }

  void _avisarMadre() {
    final m = _madre;
    if (m == null) return;
    final antes = m._hijas.contains(this);
    if (_puedeVolver) {
      m._hijas.add(this);
    } else {
      m._hijas.remove(this);
    }
    if (antes != _puedeVolver && m.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (m.mounted) m.setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(PilaDeslizable old) {
    super.didUpdateWidget(old);
    final antes = old.niveles.length, ahora = widget.niveles.length;
    if (ahora > antes) {
      _saliente = null;
      _c.value = 0;
      _c.animateTo(1, curve: Curves.easeOutCubic);
    } else if (ahora < antes) {
      if (_cerrandoPorGesto) {
        _cerrandoPorGesto = false;
        _saliente = null;
        _c.value = 1;
      } else {
        _saliente = old.niveles.last;
        _c.value = 1;
        _c.animateTo(0, curve: Curves.easeOutCubic).whenComplete(() {
          if (!mounted) return;
          setState(() => _saliente = null);
          _c.value = 1;
        });
      }
    }
    _avisarMadre();
  }

  @override
  void dispose() {
    _madre?._hijas.remove(this);
    _c.dispose();
    super.dispose();
  }

  double get _ancho => context.size?.width ?? MediaQuery.sizeOf(context).width;

  void _alArrastrar(DragUpdateDetails d) {
    _c.value = (_c.value - d.primaryDelta! / _ancho).clamp(0.0, 1.0);
  }

  void _alSoltar(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final cerrar = v > 400 || (v > -400 && _c.value < 0.6);
    if (cerrar) {
      _c.animateTo(0, curve: Curves.easeOutCubic, duration: const Duration(milliseconds: 220)).whenComplete(() {
        if (!mounted || _c.value > 0.01) return;
        _cerrandoPorGesto = true;
        widget.onVolver();
        // Si quien manda no quitó el nivel, la pantalla vuelve a su sitio.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _cerrandoPorGesto) {
            _cerrandoPorGesto = false;
            _c.animateTo(1, curve: Curves.easeOutCubic);
          }
        });
      });
    } else {
      _c.animateTo(1, curve: Curves.easeOutCubic, duration: const Duration(milliseconds: 220));
    }
  }

  @override
  Widget build(BuildContext context) {
    final niveles = widget.niveles;
    final total = niveles.length + (_saliente != null ? 1 : 0);
    final indiceCima = total - 1;
    final hayCima = total > 1;
    final fondo = Paleta.de(context).fondo;

    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth;
      // Todos los niveles con la misma estructura de widgets para que no pierdan su estado
      // al pasar de arriba a debajo.
      final hijos = <Widget>[
        for (var i = 0; i < total; i++)
          AnimatedBuilder(
            key: ValueKey('nivel-$i'),
            animation: _c,
            builder: (context, hijo) {
              final v = _c.value;
              final esCima = i == indiceCima;
              final esDebajo = hayCima && i == indiceCima - 1;
              final visible = esCima || (esDebajo && v < 1);
              final dx = !hayCima
                  ? 0.0
                  : esCima
                      ? (1 - v) * ancho
                      : esDebajo
                          ? -0.3 * ancho * v
                          : 0.0;
              final sombra = hayCima && esCima && v < 1;
              final velo = esDebajo ? 0.12 * v : 0.0;
              return Offstage(
                offstage: !visible,
                child: TickerMode(
                  enabled: visible,
                  child: IgnorePointer(
                    ignoring: !esCima || (hayCima && v < 1),
                    child: Transform.translate(
                      offset: Offset(dx, 0),
                      child: DecoratedBox(
                        // Opaca: si no, durante el paso se ve la pantalla de debajo a través de la de arriba.
                        decoration: BoxDecoration(color: fondo, boxShadow: [
                          if (sombra) BoxShadow(color: Colors.black.withValues(alpha: 0.2 * v), blurRadius: 16),
                        ]),
                        position: DecorationPosition.background,
                        child: Stack(fit: StackFit.expand, children: [
                          hijo!,
                          if (velo > 0) IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: velo))),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: i < niveles.length ? niveles[i] : _saliente!,
          ),
      ];
      final gesto = _puedeVolver && _saliente == null && _hijas.isEmpty;
      return ClipRect(
        child: Stack(fit: StackFit.expand, children: [
          ...hijos,
          if (gesto)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _franja + MediaQuery.paddingOf(context).left,
              child: GestureDetector(
                key: const ValueKey('borde-volver'),
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: _alArrastrar,
                onHorizontalDragEnd: _alSoltar,
                onHorizontalDragCancel: () => _c.animateTo(1, curve: Curves.easeOutCubic),
              ),
            ),
        ]),
      );
    });
  }
}
