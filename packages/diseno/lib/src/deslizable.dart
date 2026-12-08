import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Una acción que aparece al deslizar una fila.
class AccionDeslizar {
  const AccionDeslizar({
    required this.icono,
    required this.etiqueta,
    required this.color,
    required this.alPulsar,
    this.quitaFila = false,
  });

  final IconData icono;
  final String etiqueta;
  final Color color;

  /// Si devuelve `false` (p. ej. se canceló una confirmación), la fila vuelve a su sitio.
  final FutureOr<Object?> Function() alPulsar;

  /// La fila desaparece al ejecutarla (eliminar, archivar): se anima su salida.
  final bool quitaFila;
}

/// Fila que se desliza para mostrar acciones, como en las apps de Apple.
/// Deslizar del todo ejecuta la primera acción de ese lado.
/// La lista debe dar a cada fila una `key` propia (p. ej. `ValueKey(id)`).
class Deslizable extends StatefulWidget {
  const Deslizable({super.key, required this.child, this.inicio = const [], this.fin = const []});

  final Widget child;

  /// Al deslizar hacia la derecha. La primera queda en el borde izquierdo.
  final List<AccionDeslizar> inicio;

  /// Al deslizar hacia la izquierda. La primera queda en el borde derecho.
  final List<AccionDeslizar> fin;

  static const anchoAccion = 74.0;

  @override
  State<Deslizable> createState() => _DeslizableState();
}

class _DeslizableState extends State<Deslizable> with TickerProviderStateMixin {
  /// Solo una fila abierta a la vez.
  static _DeslizableState? _abierta;

  late final _dx = AnimationController.unbounded(vsync: this);
  late final _alto = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 220));
  late final _completa = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
  double _ancho = 0;
  bool _armada = false;
  bool _ocupada = false;

  @override
  void dispose() {
    if (_abierta == this) _abierta = null;
    _dx.dispose();
    _alto.dispose();
    _completa.dispose();
    super.dispose();
  }

  List<AccionDeslizar> _lado(double x) => x > 0 ? widget.inicio : (x < 0 ? widget.fin : const []);
  double _apertura(double x) => _lado(x).length * Deslizable.anchoAccion;
  double get _umbral => (_ancho * 0.55).clamp(_apertura(_dx.value) + 40, double.infinity);

  void _armar(bool v) {
    if (v == _armada) return;
    _armada = v;
    HapticFeedback.mediumImpact();
    v ? _completa.forward() : _completa.reverse();
  }

  void _empezar(DragStartDetails _) {
    if (_ocupada) return;
    if (_abierta != null && _abierta != this) _abierta!._cerrar();
    _dx.stop();
  }

  void _mover(DragUpdateDetails d) {
    if (_ocupada) return;
    var x = _dx.value + (d.primaryDelta ?? 0);
    if (x > 0 && widget.inicio.isEmpty || x < 0 && widget.fin.isEmpty) x = 0;
    _dx.value = x.clamp(-_ancho, _ancho);
    _armar(_lado(x).isNotEmpty && x.abs() > _umbral);
  }

  void _soltar(DragEndDetails d) {
    if (_ocupada) return;
    final x = _dx.value;
    final vel = d.primaryVelocity ?? 0;
    if (_lado(x).isEmpty) return _cerrar();
    if (_armada) {
      _ejecutar(_lado(x).first);
      return;
    }
    final contra = vel.abs() > 500 && vel.sign != x.sign;
    final aFavor = vel.abs() > 500 && vel.sign == x.sign;
    if (!contra && (aFavor || x.abs() > _apertura(x) * 0.5)) {
      _abierta = this;
      _dx.animateTo(x.sign * _apertura(x), duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    } else {
      _cerrar();
    }
  }

  void _cerrar() {
    if (_abierta == this) _abierta = null;
    _armar(false);
    if (mounted) _dx.animateTo(0, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
  }

  Future<void> _ejecutar(AccionDeslizar a) async {
    if (_ocupada) return;
    _ocupada = true;
    final signo = _dx.value > 0 ? 1.0 : -1.0;
    if (_abierta == this) _abierta = null;
    if (a.quitaFila) {
      _armar(true);
      await _dx.animateTo(signo * _ancho, duration: const Duration(milliseconds: 180), curve: Curves.easeIn);
      await _alto.animateTo(0, curve: Curves.easeInOut);
      final r = await a.alPulsar();
      // Si la fila sigue aquí (se canceló), vuelve a su sitio.
      await Future<void>.delayed(Duration(milliseconds: r == false ? 0 : 900));
      if (!mounted) return;
      _alto.value = 1;
      _armar(false);
      await _dx.animateTo(0, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    } else {
      _cerrar();
      await a.alPulsar();
    }
    _ocupada = false;
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final todas = [...widget.inicio, ...widget.fin];
    return Semantics(
      customSemanticsActions: {
        for (final a in todas) CustomSemanticsAction(label: a.etiqueta): () => _ejecutar(a),
      },
      child: SizeTransition(
        sizeFactor: _alto,
        alignment: Alignment.topCenter,
        child: LayoutBuilder(builder: (context, c) {
          _ancho = c.maxWidth;
          return GestureDetector(
            onHorizontalDragStart: _empezar,
            onHorizontalDragUpdate: _mover,
            onHorizontalDragEnd: _soltar,
            child: AnimatedBuilder(
              animation: Listenable.merge([_dx, _completa]),
              builder: (context, hijo) {
                final x = _dx.value;
                return Stack(children: [
                  if (x != 0) Positioned.fill(child: _fondo(x)),
                  Transform.translate(offset: Offset(x, 0), child: hijo),
                  // Con la fila abierta, tocarla la cierra.
                  if (x != 0 && !_ocupada)
                    Positioned(
                      left: x > 0 ? x : 0,
                      right: x < 0 ? -x : 0,
                      top: 0,
                      bottom: 0,
                      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _cerrar),
                    ),
                ]);
              },
              child: Material(color: p.fondo, child: widget.child),
            ),
          );
        }),
      ),
    );
  }

  Widget _fondo(double x) {
    final aLaIzquierda = x > 0;
    final acciones = aLaIzquierda ? widget.inicio : widget.fin.reversed.toList();
    final principal = aLaIzquierda ? acciones.first : acciones.last;
    final w = x.abs();
    final t = Curves.easeOut.transform(_completa.value);
    final base = w / acciones.length;
    return ClipRect(
      child: Align(
        alignment: aLaIzquierda ? Alignment.centerLeft : Alignment.centerRight,
        child: SizedBox(
          width: w,
          child: Row(children: [
            for (final a in acciones)
              SizedBox(
                width: lerpDouble(base, identical(a, principal) ? w : 0, t),
                child: _Boton(accion: a, ancho: w, onTap: () => _ejecutar(a)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Boton extends StatelessWidget {
  const _Boton({required this.accion, required this.ancho, required this.onTap});

  final AccionDeslizar accion;
  final double ancho;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accion.color,
      child: InkWell(
        onTap: onTap,
        child: ClipRect(
          child: OverflowBox(
            minWidth: 0,
            maxWidth: Deslizable.anchoAccion,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(accion.icono, size: 20, color: Colors.white),
              const SizedBox(height: 3),
              Text(
                accion.etiqueta,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: Tipo.secundario.copyWith(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
