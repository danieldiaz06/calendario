import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'tema.dart';

enum Disposicion { compacta, media, amplia }

/// < 600 compacta (una columna) · 600-899 media (lateral plegable) · >= 900 amplia.
Disposicion disposicionDe(double ancho) {
  if (ancho >= 900) return Disposicion.amplia;
  if (ancho >= 600) return Disposicion.media;
  return Disposicion.compacta;
}

const double anchoLateral = 280;

class EstadoMarco extends InheritedWidget {
  const EstadoMarco({
    super.key,
    required this.disposicion,
    required this.lateralVisible,
    required this.alternarLateral,
    required this.volver,
    required super.child,
  });

  final Disposicion disposicion;
  final bool lateralVisible;
  final VoidCallback alternarLateral;
  final VoidCallback? volver;

  static EstadoMarco? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EstadoMarco>();

  @override
  bool updateShouldNotify(EstadoMarco old) =>
      disposicion != old.disposicion || lateralVisible != old.lateralVisible || volver != old.volver;
}

/// Barra lateral + contenido, adaptada al ancho.
class MarcoAdaptable extends StatefulWidget {
  const MarcoAdaptable({
    super.key,
    required this.lateral,
    required this.contenido,
    this.contenidoActivo = false,
    this.onVolver,
  });

  final Widget lateral;
  final Widget contenido;

  /// En disposición compacta: true muestra el contenido, false la lista lateral.
  final bool contenidoActivo;
  final VoidCallback? onVolver;

  @override
  State<MarcoAdaptable> createState() => _MarcoAdaptableState();
}

class _MarcoAdaptableState extends State<MarcoAdaptable> {
  bool _lateralMedia = false;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return LayoutBuilder(builder: (context, c) {
      final d = disposicionDe(c.maxWidth);
      void alternar() => setState(() => _lateralMedia = !_lateralMedia);
      final lateral = ColoredBox(
        color: p.lateral,
        child: SafeArea(right: false, child: widget.lateral),
      );
      Widget cuerpo;
      switch (d) {
        case Disposicion.amplia:
          cuerpo = Row(children: [
            SizedBox(width: anchoLateral, child: lateral),
            VerticalDivider(width: 1, color: p.linea),
            Expanded(child: widget.contenido),
          ]);
        case Disposicion.media:
          cuerpo = Row(children: [
            AnimatedContainer(
              duration: duracion,
              curve: curva,
              width: _lateralMedia ? anchoLateral : 0,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: anchoLateral,
                  maxWidth: anchoLateral,
                  child: lateral,
                ),
              ),
            ),
            if (_lateralMedia) VerticalDivider(width: 1, color: p.linea),
            Expanded(child: widget.contenido),
          ]);
        case Disposicion.compacta:
          cuerpo = AnimatedSwitcher(
            duration: duracion,
            switchInCurve: curva,
            switchOutCurve: curva,
            child: widget.contenidoActivo
                ? KeyedSubtree(key: const ValueKey('contenido'), child: widget.contenido)
                : KeyedSubtree(key: const ValueKey('lateral'), child: lateral),
          );
      }
      return EstadoMarco(
        disposicion: d,
        lateralVisible: d == Disposicion.amplia || (d == Disposicion.media && _lateralMedia),
        alternarLateral: alternar,
        volver: d == Disposicion.compacta ? widget.onVolver : null,
        child: PopScope(
          canPop: !(d == Disposicion.compacta && widget.contenidoActivo),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) widget.onVolver?.call();
          },
          // Scaffold: permite avisos (SnackBar) y encoge el contenido cuando sale el teclado.
          child: Scaffold(backgroundColor: p.fondo, body: cuerpo),
        ),
      );
    });
  }
}

/// Barra superior del contenido: botón de lateral/volver, título y acciones.
class BarraContenido extends StatelessWidget {
  const BarraContenido({super.key, this.titulo, this.acciones = const [], this.centro});

  final String? titulo;
  final List<Widget> acciones;
  final Widget? centro;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final m = EstadoMarco.of(context);
    Widget? inicio;
    if (m != null && m.disposicion == Disposicion.compacta && m.volver != null) {
      inicio = BotonIcono(icono: LucideIcons.chevronLeft, ayuda: 'Volver', onPressed: m.volver);
    } else if (m != null && m.disposicion == Disposicion.media) {
      inicio = BotonIcono(
        icono: m.lateralVisible ? LucideIcons.panelLeftClose : LucideIcons.panelLeftOpen,
        ayuda: m.lateralVisible ? 'Ocultar barra lateral' : 'Mostrar barra lateral',
        onPressed: m.alternarLateral,
      );
    }
    return SafeArea(
      bottom: false,
      left: m?.disposicion == Disposicion.compacta,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: Esp.x2),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
        child: Row(children: [
          ?inicio,
          if (inicio == null) const SizedBox(width: Esp.x2),
          Expanded(
            child: centro ??
                Text(titulo ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tipo.texto.copyWith(fontWeight: FontWeight.w600, color: p.texto)),
          ),
          ...acciones,
        ]),
      ),
    );
  }
}

class BotonIcono extends StatelessWidget {
  const BotonIcono({super.key, required this.icono, required this.ayuda, this.onPressed, this.color});

  final IconData icono;
  final String ayuda;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icono, size: 20),
        tooltip: ayuda,
        color: color ?? Paleta.de(context).acento,
        onPressed: onPressed,
      );
}

/// Cabecera de la barra lateral con el nombre de la app.
class CabeceraLateral extends StatelessWidget {
  const CabeceraLateral({super.key, required this.titulo, this.acciones = const []});

  final String titulo;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Esp.x4, Esp.x3, Esp.x2, Esp.x2),
      child: Row(children: [
        Expanded(
            child: Text(titulo,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.titulo.copyWith(color: p.texto))),
        ...acciones,
      ]),
    );
  }
}

/// Fila de la barra lateral o de una lista.
class FilaLateral extends StatelessWidget {
  const FilaLateral({
    super.key,
    required this.titulo,
    this.icono,
    this.colorIcono,
    this.contador,
    this.seleccionada = false,
    this.onTap,
    this.onSecondaryTap,
    this.final_,
  });

  final String titulo;
  final IconData? icono;
  final Color? colorIcono;
  final int? contador;
  final bool seleccionada;
  final VoidCallback? onTap;
  final void Function(Offset posicion)? onSecondaryTap;
  final Widget? final_;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: 1),
      child: Material(
        color: seleccionada ? p.seleccion : Colors.transparent,
        borderRadius: BorderRadius.circular(radio),
        child: InkWell(
          borderRadius: BorderRadius.circular(radio),
          onTap: onTap,
          onLongPress: onSecondaryTap == null
              ? null
              : () {
                  final box = context.findRenderObject() as RenderBox?;
                  onSecondaryTap!(box == null ? Offset.zero : box.localToGlobal(box.size.centerRight(Offset.zero)));
                },
          onSecondaryTapUp: onSecondaryTap == null ? null : (d) => onSecondaryTap!(d.globalPosition),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: tactil),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
              child: Row(children: [
                if (icono != null) ...[
                  Icon(icono, size: 20, color: colorIcono ?? (seleccionada ? p.acento : p.secundario)),
                  const SizedBox(width: Esp.x3),
                ],
                Expanded(
                  child: Text(titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tipo.texto.copyWith(
                          color: p.texto, fontWeight: seleccionada ? FontWeight.w600 : FontWeight.w400)),
                ),
                if (contador != null)
                  Text('$contador', style: Tipo.secundario.copyWith(color: p.secundario)),
                ?final_,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class TituloSeccion extends StatelessWidget {
  const TituloSeccion(this.texto, {super.key, this.accion});
  final String texto;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Esp.x5, Esp.x4, Esp.x2, Esp.x1),
      child: Row(children: [
        Expanded(
            child: Text(texto, style: Tipo.secundario.copyWith(color: p.secundario, fontWeight: FontWeight.w600))),
        ?accion,
      ]),
    );
  }
}

/// Campo de búsqueda con icono.
class CampoBusqueda extends StatelessWidget {
  const CampoBusqueda({super.key, required this.controller, this.focusNode, this.onChanged, this.hint = 'Buscar'});

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x1),
      child: SizedBox(
        height: 36,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          style: Tipo.texto.copyWith(color: p.texto),
          textAlignVertical: TextAlignVertical.center,
          decoration: InputDecoration(
            hintText: hint,
            fillColor: p.fondo.withValues(alpha: Theme.of(context).brightness == Brightness.light ? 1 : 0.5),
            contentPadding: const EdgeInsets.symmetric(horizontal: Esp.x2),
            prefixIcon: Icon(LucideIcons.search, size: 16, color: p.secundario),
            prefixIconConstraints: const BoxConstraints(minWidth: 32),
            suffixIcon: ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, v, _) => v.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      icon: Icon(LucideIcons.x, size: 14, color: p.secundario),
                      tooltip: 'Borrar búsqueda',
                      onPressed: () {
                        controller.clear();
                        onChanged?.call('');
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mensaje centrado para estados vacíos.
class Vacio extends StatelessWidget {
  const Vacio({super.key, required this.icono, required this.texto, this.detalle});
  final IconData icono;
  final String texto;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Esp.x8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 40, color: p.linea),
          const SizedBox(height: Esp.x3),
          Text(texto, textAlign: TextAlign.center, style: Tipo.texto.copyWith(color: p.secundario)),
          if (detalle != null) ...[
            const SizedBox(height: Esp.x1),
            Text(detalle!, textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
          ],
        ]),
      ),
    );
  }
}

/// Atajos de Windows: Ctrl+N crear, Ctrl+F buscar, Esc cerrar.
class Atajos extends StatelessWidget {
  const Atajos({super.key, this.onCrear, this.onBuscar, this.onCerrar, required this.child});

  final VoidCallback? onCrear;
  final VoidCallback? onBuscar;
  final VoidCallback? onCerrar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Dentro de una app con varias secciones, los atajos los gestiona el armazón.
    final registro = RegistroAtajos.of(context);
    if (registro != null) {
      registro.guardar(onCrear, onBuscar, onCerrar);
      return child;
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): ?onCrear,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): ?onBuscar,
        const SingleActivator(LogicalKeyboardKey.escape): ?onCerrar,
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}

/// Recoge los atajos de una sección para que el armazón los aplique a la sección visible.
class RegistroAtajos extends InheritedWidget {
  const RegistroAtajos({super.key, required this.guardar, required super.child});

  final void Function(VoidCallback? crear, VoidCallback? buscar, VoidCallback? cerrar) guardar;

  static RegistroAtajos? of(BuildContext context) => context.getInheritedWidgetOfExactType<RegistroAtajos>();

  @override
  bool updateShouldNotify(RegistroAtajos oldWidget) => false;
}

/// Muestra un menú contextual en una posición.
Future<T?> menuEn<T>(BuildContext context, Offset posicion, List<PopupMenuEntry<T>> items) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromRect(posicion & const Size(1, 1), Offset.zero & overlay.size),
    items: items,
  );
}

PopupMenuItem<T> opcionMenu<T>(T valor, IconData icono, String texto, {bool peligro = false}) {
  return PopupMenuItem<T>(
    value: valor,
    height: tactil,
    child: Builder(builder: (context) {
      final p = Paleta.de(context);
      final color = peligro ? rojo : p.texto;
      return Row(children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: Esp.x3),
        Flexible(
          child: Text(texto,
              maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: Tipo.texto.copyWith(color: color)),
        ),
      ]);
    }),
  );
}
