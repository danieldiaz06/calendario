import 'package:datos/datos.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior, PointerDeviceKind;
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';
import 'editor_evento.dart';

/// Ancho de la columna de las horas: en el iPhone justo; en pantallas anchas con aire (Notion Calendar).
double _anchoHorasDe(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? 52 : 68;
const int _paso = 15; // minutos al arrastrar

/// Vista de semana (7 días) o de día (1 día) con rejilla horaria.
class VistaRejilla extends ConsumerStatefulWidget {
  const VistaRejilla({super.key, required this.dias, required this.onDia, this.cabecera = true});

  final List<Fecha> dias;
  final ValueChanged<Fecha> onDia;

  /// Fila con el nombre y el número de cada día (en el iPhone el día ya va en la tira de la semana).
  final bool cabecera;

  @override
  ConsumerState<VistaRejilla> createState() => _VistaRejillaState();
}

class _VistaRejillaState extends ConsumerState<VistaRejilla> {
  ScrollController? _scrollCreado;
  ScrollController get _scroll => _scrollCreado!;

  double get _altoHora => MediaQuery.sizeOf(context).width < 600 ? 48 : 64;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scrollCreado != null) return;
    // Arranca desde las 7:00; si se ve hoy y ya es tarde, con la hora actual a la vista.
    final ahora = ref.read(relojProvider).value ?? Tiempo.ahoraUtc();
    final hoy = Fecha.deInstante(ahora);
    final hora = widget.dias.contains(hoy) ? (minutosDelDia(ahora) / 60 - 3).clamp(7.0, 16.0) : 7.0;
    // Un poco por encima de la hora, para que su etiqueta no quede cortada arriba.
    _scrollCreado = ScrollController(initialScrollOffset: hora * _altoHora - Esp.x3);
  }

  @override
  void dispose() {
    _scrollCreado?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final ahora = ref.watch(relojProvider).value ?? Tiempo.ahoraUtc();
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};
    final repoR = ref.watch(recordatoriosRepoProvider);
    final dias = widget.dias;
    final ocs = RepoEventos.expandir(eventos, dias.first, dias.last);
    final hoy = Fecha.deInstante(ahora);
    final estrecha = MediaQuery.sizeOf(context).width < 600;
    final unDia = dias.length == 1;
    final altoHora = _altoHora;
    final anchoHoras = _anchoHorasDe(context);
    final holgado = !estrecha;

    Color colorDe(Reminder r) => r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento);

    final oscuroTema = Theme.of(context).brightness == Brightness.dark;

    // Fila "todo el día": eventos de día completo y recordatorios sin hora.
    final todoElDia = <Fecha, List<Widget>>{};
    for (final d in dias) {
      final l = <Widget>[];
      for (final o in ocs.where((o) => o.evento.allDay && ocupaDia(o, d))) {
        final t = TintaEvento.de(colorEvento(o.evento), p, oscuroTema, pasado: o.ultimoDia < hoy);
        l.add(
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => abrirOcurrencia(context, ref, o),
              child: Container(
                height: holgado ? 24 : 22,
                margin: EdgeInsets.only(bottom: holgado ? 4 : 2, right: holgado ? 6 : 2),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: t.fondo, borderRadius: BorderRadius.circular(holgado ? 6 : 4)),
                child: Row(
                  children: [
                    Container(width: 3, color: t.barra),
                    SizedBox(width: holgado ? 8 : 6),
                    Expanded(
                      child: Text(
                        o.evento.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tipo.secundario.copyWith(color: t.titulo, fontWeight: FontWeight.w500, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      for (final r in recordatoriosDelDia(recs, d).where((r) => r.dueAt == null)) {
        l.add(
          Container(
            height: holgado ? 24 : 22,
            margin: EdgeInsets.only(bottom: holgado ? 4 : 0, right: holgado ? 6 : 0),
            child: ChipRecordatorio(r: r, color: colorDe(r), onCompletar: (v) => repoR.completar(r.id, v)),
          ),
        );
      }
      todoElDia[d] = l;
    }
    final hayTodoElDia = todoElDia.values.any((l) => l.isNotEmpty);

    return Column(
      children: [
        // Cabecera con los días.
        if (widget.cabecera)
          Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.linea)),
            ),
            child: Row(
              children: [
                SizedBox(width: anchoHoras),
                for (final d in dias)
                  Expanded(
                    child: InkWell(
                      onTap: unDia ? null : () => widget.onDia(d),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: holgado ? Esp.x3 : Esp.x2),
                        child: _CabeceraDia(dia: d, esHoy: d == hoy, estrecha: estrecha && !unDia),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (hayTodoElDia)
          Container(
            constraints: BoxConstraints(maxHeight: holgado ? 120 : 96),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.linea)),
            ),
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: anchoHoras,
                    child: Padding(
                      padding: EdgeInsets.only(top: holgado ? Esp.x2 : Esp.x1, right: holgado ? Esp.x3 : Esp.x1),
                      child: Text(
                        'todo el día',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        softWrap: false,
                        style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 11),
                      ),
                    ),
                  ),
                  for (final d in dias)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(holgado ? 4 : 2, holgado ? 6 : 2, holgado ? 0 : 2, holgado ? 2 : 2),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: todoElDia[d]!),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            child: SizedBox(
              height: 24 * altoHora + Esp.x4,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: anchoHoras,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var h = 1; h < 24; h++)
                          // Como en Notion Calendar: la hora que tapa la de ahora no se dibuja.
                          if (!dias.contains(hoy) || (minutosDelDia(ahora) - h * 60).abs() > 14)
                            Positioned(
                              top: h * altoHora - 7,
                              right: holgado ? Esp.x3 : Esp.x2,
                              child: Text(
                                '${dosDigitos(h)}:00',
                                style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 11),
                              ),
                            ),
                        if (dias.contains(hoy))
                          Positioned(
                            top: minutosDelDia(ahora) * altoHora / 60 - 8,
                            right: holgado ? Esp.x3 : Esp.x2,
                            child: Text(
                              horaTexto(ahora),
                              style: Tipo.secundario.copyWith(
                                  color: p.texto, fontSize: 11, fontWeight: FontWeight.w700, height: 1.2),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final anchoDia = c.maxWidth / dias.length;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < dias.length; i++)
                              SizedBox(
                                width: anchoDia,
                                height: 24 * altoHora,
                                child: _ColumnaDia(
                                  dia: dias[i],
                                  indice: i,
                                  totalDias: dias.length,
                                  anchoDia: anchoDia,
                                  altoHora: altoHora,
                                  ocurrencias: [
                                    for (final o in ocs)
                                      if (!o.evento.allDay && ocupaDia(o, dias[i])) o,
                                  ],
                                  recordatorios: recordatoriosDelDia(
                                    recs,
                                    dias[i],
                                  ).where((r) => r.dueAt != null).toList(),
                                  colorDe: colorDe,
                                  ahora: ahora,
                                  esHoy: dias[i] == hoy,
                                  hoyVisible: dias.contains(hoy),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CabeceraDia extends StatelessWidget {
  const _CabeceraDia({required this.dia, required this.esHoy, required this.estrecha});
  final Fecha dia;
  final bool esHoy;
  final bool estrecha;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final numero = Container(
      constraints: const BoxConstraints(minWidth: 24),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: esHoy ? rojo : null, borderRadius: BorderRadius.circular(5)),
      child: Text(
        '${dia.dia}',
        style: Tipo.texto.copyWith(color: esHoy ? Colors.white : p.texto, fontWeight: FontWeight.w600, fontSize: 15),
      ),
    );
    final nombre = Text(
      estrecha ? iniciales[dia.diaSemana - 1] : nombresDia[dia.diaSemana - 1].substring(0, 3),
      style: Tipo.texto.copyWith(color: esHoy ? p.texto : p.secundario, fontWeight: esHoy ? FontWeight.w600 : FontWeight.w400, fontSize: 15),
    );
    if (estrecha) return Column(mainAxisSize: MainAxisSize.min, children: [nombre, numero]);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        nombre,
        const SizedBox(width: Esp.x1),
        numero,
      ],
    );
  }
}

/// Dónde va un evento con hora dentro de su día.
class Colocado {
  Colocado(this.o, this.ini, this.fin, this.columna, this.columnas, this.nivel);

  final Ocurrencia o;

  /// Minutos desde las 00:00.
  final int ini, fin;

  /// Columna dentro de su grupo de eventos que empiezan a la vez, y cuántas hay.
  final int columna, columnas;

  /// 0 = a ras del día; 1, 2… = encima de otro evento que empezó antes, con sangría.
  final int nivel;

  /// Borde izquierdo de su grupo (fracción del ancho del día, ya con la sangría).
  double izquierda = 0;
}

/// Minutos de diferencia por debajo de los cuales dos eventos que se solapan van uno al lado del otro.
const int _juntos = 30;

/// Coloca los eventos que se solapan como Notion Calendar (y Google):
///  - los que empiezan casi a la vez (menos de 30 min) se reparten el ancho en columnas;
///  - el que empieza más tarde encima de otro va por delante, con una sangría a la izquierda,
///    para que se siga leyendo el título del de debajo.
List<Colocado> colocar(List<Ocurrencia> ocs, Fecha d, {double sangria = 0.14, double minimo = 0.5}) {
  final items = [for (final o in ocs) (o, tramoEnDia(o, d))]
    ..sort((a, b) {
      final c = a.$2.$1.compareTo(b.$2.$1);
      return c != 0 ? c : (b.$2.$2 - b.$2.$1).compareTo(a.$2.$2 - a.$2.$1);
    });

  // 1. Grupos de eventos que empiezan juntos y se solapan.
  final grupos = <List<(Ocurrencia, (int, int))>>[];
  for (final it in items) {
    final g = grupos.isEmpty ? null : grupos.last;
    if (g != null && it.$2.$1 - g.first.$2.$1 < _juntos && g.any((x) => x.$2.$2 > it.$2.$1)) {
      g.add(it);
    } else {
      grupos.add([it]);
    }
  }

  // 2. Cada grupo empieza a la derecha de los eventos ya colocados que siguen en curso.
  final res = <Colocado>[];
  for (final g in grupos) {
    final ini = g.first.$2.$1;
    final fin = g.map((x) => x.$2.$2).reduce((a, b) => a > b ? a : b);
    var izquierda = 0.0;
    var nivel = 0;
    for (final c in res) {
      if (c.ini < fin && ini < c.fin) {
        final borde = c.izquierda + (c.columna / c.columnas) * (1 - c.izquierda) + sangria;
        if (borde > izquierda) izquierda = borde;
        if (c.nivel + 1 > nivel) nivel = c.nivel + 1;
      }
    }
    if (izquierda > 1 - minimo) izquierda = 1 - minimo;
    for (var i = 0; i < g.length; i++) {
      res.add(Colocado(g[i].$1, g[i].$2.$1, g[i].$2.$2, i, g.length, nivel)..izquierda = izquierda);
    }
  }
  return res;
}

/// Colores de un evento al estilo de Notion Calendar: fondo pastel del color (vivo, no apagado),
/// barra del color a la izquierda y el texto en el mismo tono, saturado (oscuro en claro, claro en
/// oscuro). Los pasados, desvaídos hacia el fondo.
class TintaEvento {
  const TintaEvento(this.fondo, this.barra, this.titulo, this.detalle);

  final Color fondo, barra, titulo, detalle;

  factory TintaEvento.de(Color color, Paleta p, bool oscuro, {bool pasado = false, bool resaltado = false}) {
    final hsl = HSLColor.fromColor(color);
    final gris = hsl.saturation < 0.2;
    Color tono(double s, double l) =>
        hsl.withSaturation(gris ? hsl.saturation : s.clamp(0.0, 1.0)).withLightness(l).toColor();
    Color fondo, titulo;
    if (oscuro) {
      fondo = Color.alphaBlend(color.withValues(alpha: resaltado ? 0.36 : 0.28), p.fondo);
      titulo = tono(hsl.saturation * 0.95, 0.76);
    } else {
      fondo = tono(hsl.saturation * 0.9, resaltado ? 0.86 : 0.91);
      titulo = tono(hsl.saturation * 0.85, 0.36);
    }
    var barra = color;
    if (pasado) {
      fondo = Color.lerp(fondo, p.fondo, oscuro ? 0.45 : 0.5)!;
      titulo = Color.lerp(titulo, p.fondo, 0.38)!;
      barra = Color.lerp(color, p.fondo, 0.4)!;
    }
    return TintaEvento(fondo, barra, titulo, titulo.withValues(alpha: 0.8));
  }
}

class _ColumnaDia extends ConsumerWidget {
  const _ColumnaDia({
    required this.dia,
    required this.indice,
    required this.totalDias,
    required this.anchoDia,
    required this.altoHora,
    required this.ocurrencias,
    required this.recordatorios,
    required this.colorDe,
    required this.ahora,
    required this.esHoy,
    required this.hoyVisible,
  });

  final Fecha dia;
  final int indice;
  final int totalDias;
  final double anchoDia;
  final double altoHora;
  final List<Ocurrencia> ocurrencias;
  final List<Reminder> recordatorios;
  final Color Function(Reminder) colorDe;
  final DateTime ahora;
  final bool esHoy;

  /// Hoy está en la semana visible: la línea de la hora cruza todos los días (Notion Calendar).
  final bool hoyVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final repoR = ref.watch(recordatoriosRepoProvider);
    final soloLectura = ref.watch(soloLecturaProvider);
    final holgado = MediaQuery.sizeOf(context).width >= 600;
    // Sangría de los eventos que van encima de otro: unos 14 % del día, entre 10 y 40 px.
    final sangria = anchoDia <= 0 ? 0.14 : (anchoDia * 0.14).clamp(10.0, 40.0) / anchoDia;
    final bloques = colocar(ocurrencias, dia, sangria: sangria);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final min = ((d.localPosition.dy / altoHora * 60) ~/ 30) * 30;
        nuevoEvento(context, dia, minutos: min.clamp(0, 23 * 60 + 30));
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Lineas(
                altoHora: altoHora,
                color: p.linea,
                primera: indice == 0,
                // Fin de semana algo más oscuro, como en Notion Calendar.
                fondo: dia.diaSemana >= 6 ? p.texto.withValues(alpha: oscuro ? 0.018 : 0.025) : null,
              ),
            ),
          ),
          for (final c in bloques)
            Builder(builder: (context) {
              final ancho = (1 - c.izquierda) * anchoDia / c.columnas;
              return BloqueEvento(
                key: ValueKey('${c.o.evento.id}-${c.o.dia.iso}'),
                ocurrencia: c.o,
                top: c.ini * altoHora / 60,
                alto: (c.fin - c.ini) * altoHora / 60,
                left: c.izquierda * anchoDia + c.columna * ancho,
                ancho: ancho,
                anchoDia: anchoDia,
                altoHora: altoHora,
                indiceDia: indice,
                totalDias: totalDias,
                esInicio: c.o.dia == dia,
                esFin: c.o.ultimoDia == dia,
                encima: c.nivel > 0,
                soloLectura: soloLectura(c.o.evento),
                pasado: c.o.fin != null && !c.o.fin!.isAfter(ahora),
              );
            }),
          for (final r in recordatorios)
            Positioned(
              top: minutosDelDia(r.dueAt!) * altoHora / 60,
              left: holgado ? 3 : 0,
              right: holgado ? 6 : 2,
              height: holgado ? 24 : 22,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: holgado ? 4 : 0),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(colorDe(r).withValues(alpha: oscuro ? 0.16 : 0.12), p.fondo),
                  borderRadius: BorderRadius.circular(holgado ? 6 : 5),
                  border: Border.all(color: p.fondo, width: 1),
                ),
                child: ChipRecordatorio(
                  r: r,
                  color: colorDe(r),
                  conHora: anchoDia > 90,
                  onCompletar: (v) => repoR.completar(r.id, v),
                ),
              ),
            ),
          if (hoyVisible)
            Positioned(
              top: minutosDelDia(ahora) * altoHora / 60 - (esHoy ? 1 : 0.5),
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: esHoy
                    ? Row(
                        children: [
                          Container(width: 2, height: 10, color: p.texto, margin: const EdgeInsets.only(top: 0)),
                          Expanded(child: Container(height: 2, color: p.texto)),
                        ],
                      )
                    : Container(height: 1, color: p.texto.withValues(alpha: 0.22)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Lineas extends CustomPainter {
  _Lineas({required this.altoHora, required this.color, required this.primera, this.fondo});
  final double altoHora;
  final Color color;
  final bool primera;
  final Color? fondo;

  @override
  void paint(Canvas canvas, Size size) {
    if (fondo != null) canvas.drawRect(Offset.zero & size, Paint()..color = fondo!);
    final pincel = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var h = 1; h < 24; h++) {
      final y = h * altoHora + 0.5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pincel);
    }
    // Separación entre días más suave que las horas.
    canvas.drawLine(
      const Offset(0.5, 0),
      Offset(0.5, size.height),
      Paint()
        ..color = color.withValues(alpha: color.a * 0.55)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Lineas old) => old.altoHora != altoHora || old.color != color || old.fondo != fondo;
}

/// Bloque de un evento: se arrastra para moverlo y se estira por abajo para cambiar la duración
/// (salvo los de calendarios suscritos, que solo se abren).
class BloqueEvento extends ConsumerStatefulWidget {
  const BloqueEvento({
    super.key,
    required this.ocurrencia,
    required this.top,
    required this.alto,
    required this.left,
    required this.ancho,
    required this.anchoDia,
    required this.altoHora,
    required this.indiceDia,
    required this.totalDias,
    required this.esInicio,
    required this.esFin,
    this.encima = false,
    this.soloLectura = false,
    this.pasado = false,
  });

  final Ocurrencia ocurrencia;
  final double top;
  final double alto;
  final double left;
  final double ancho;
  final double anchoDia;
  final double altoHora;
  final int indiceDia;
  final int totalDias;
  final bool esInicio;
  final bool esFin;

  /// Va encima de otro evento que empezó antes: lleva un borde del color del fondo para separarlo.
  final bool encima;
  final bool soloLectura;

  /// Ya ha terminado: se ve apagado.
  final bool pasado;

  @override
  ConsumerState<BloqueEvento> createState() => _BloqueEventoState();
}

class _BloqueEventoState extends ConsumerState<BloqueEvento> {
  double _dx = 0;
  double _dy = 0;
  double _dFin = 0;
  bool _activo = false;
  bool _encima = false; // ratón encima

  double get _pxPaso => widget.altoHora * _paso / 60;

  int get _minutos => (_dy / _pxPaso).round() * _paso;
  int get _minutosFin => (_dFin / _pxPaso).round() * _paso;
  int get _dias {
    final d = (_dx / widget.anchoDia).round();
    return d.clamp(-widget.indiceDia, widget.totalDias - 1 - widget.indiceDia);
  }

  Future<void> _soltarMover() async {
    final dias = _dias, min = _minutos;
    setState(() => _activo = false);
    if (dias != 0 || min != 0) {
      await ref
          .read(eventosRepoProvider)
          .desplazar(
            widget.ocurrencia.evento.id,
            delta: Duration(days: dias, minutes: min),
          );
    }
    if (mounted) setState(() => _dx = _dy = 0);
  }

  Future<void> _soltarEstirar() async {
    final min = _minutosFin;
    setState(() => _activo = false);
    if (min != 0) {
      await ref.read(eventosRepoProvider).desplazar(widget.ocurrencia.evento.id, deltaFin: Duration(minutes: min));
    }
    if (mounted) setState(() => _dFin = 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final o = widget.ocurrencia;
    final e = o.evento;
    final color = colorEvento(e);
    final plataforma = Theme.of(context).platform;
    final tactil = plataforma == TargetPlatform.iOS || plataforma == TargetPlatform.android;
    const dedo = {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus};
    const raton = {PointerDeviceKind.mouse, PointerDeviceKind.trackpad};
    final alto = (widget.alto + (_dFin / _pxPaso).round() * _pxPaso).clamp(_pxPaso, 24 * widget.altoHora);
    final top = widget.top + (_dy / _pxPaso).round() * _pxPaso;
    final dx = _dias * widget.anchoDia;
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final t = TintaEvento.de(color, p, oscuro, pasado: widget.pasado && !_activo, resaltado: _encima || _activo);

    // Una línea («Título 9:30») si es corto; si no, título arriba y la hora debajo (Notion Calendar).
    final corto = alto < 34;
    final instante = o.inicio == o.fin; // entregas: solo una hora
    final hora = instante ? horaTexto(o.inicio!) : rangoHoras(o);
    final holgado = MediaQuery.sizeOf(context).width >= 600;
    final estiloTitulo = Tipo.secundario.copyWith(
        color: t.titulo, fontWeight: FontWeight.w600, fontSize: holgado ? 13 : 12.5, height: 1.25);
    final estiloDetalle = Tipo.secundario.copyWith(color: t.detalle, fontSize: holgado ? 12 : 11.5, height: 1.35);
    final estrecho = widget.ancho < 64;
    final lineasTitulo = ((alto - (holgado ? 14 : 8) - (estrecho ? 0 : 16)) / 16.3).floor().clamp(1, 6);

    final texto = corto
        ? Text.rich(
            TextSpan(children: [
              TextSpan(text: e.title, style: estiloTitulo),
              if (widget.esInicio && !estrecho) TextSpan(text: '  ${horaTexto(o.inicio!)}', style: estiloDetalle),
            ]),
            maxLines: 1,
            softWrap: false,
            overflow: estrecho ? TextOverflow.clip : TextOverflow.ellipsis,
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.title,
                maxLines: lineasTitulo,
                softWrap: !estrecho,
                overflow: estrecho ? TextOverflow.clip : TextOverflow.ellipsis,
                style: estiloTitulo,
              ),
              if (!estrecho) ...[
                Text(hora, maxLines: 1, overflow: TextOverflow.clip, style: estiloDetalle),
                if (e.location.isNotEmpty && alto > 64)
                  Text(e.location, maxLines: 1, overflow: TextOverflow.ellipsis, style: estiloDetalle),
              ],
            ],
          );

    final cuerpo = Container(
      // Con aire entre eventos y entre días, como Notion Calendar.
      margin: holgado
          ? const EdgeInsets.only(left: 3, right: 6, top: 1.5, bottom: 2.5)
          : const EdgeInsets.only(left: 1, right: 3, top: 1, bottom: 1),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.fondo,
        borderRadius: BorderRadius.circular(holgado ? 6 : 4),
        // Encima de otro evento: un filo del color del fondo los separa (como en Notion Calendar).
        border: widget.encima ? Border.all(color: p.fondo, width: 1.5) : null,
        boxShadow: _activo
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 12, offset: const Offset(0, 4))]
            : widget.encima
                ? [BoxShadow(color: Colors.black.withValues(alpha: oscuro ? 0.30 : 0.08), blurRadius: 4, offset: const Offset(0, 1))]
                : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 3, color: t.barra),
          Expanded(
            child: Padding(
              padding: holgado
                  ? EdgeInsets.fromLTRB(8, corto ? 2 : 6, 6, 4)
                  : EdgeInsets.fromLTRB(6, corto ? 1 : 4, 4, 2),
              child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: texto),
            ),
          ),
        ],
      ),
    );

    void abrir() => abrirOcurrencia(context, ref, o);
    final Widget interactivo;
    if (widget.soloLectura) {
      interactivo = GestureDetector(onTap: abrir, child: cuerpo);
    } else {
      // Con el dedo: mantener pulsado y arrastrar (para no robar el desplazamiento).
      // Con el ratón: arrastrar directamente.
      interactivo = GestureDetector(
        supportedDevices: dedo,
        onTap: abrir,
        onLongPressStart: (_) => setState(() => _activo = true),
        onLongPressMoveUpdate: (d) => setState(() {
          _dx = d.offsetFromOrigin.dx;
          _dy = d.offsetFromOrigin.dy;
        }),
        onLongPressEnd: (_) => _soltarMover(),
        child: GestureDetector(
          supportedDevices: raton,
          dragStartBehavior: DragStartBehavior.down,
          onTap: abrir,
          onPanStart: (_) => setState(() => _activo = true),
          onPanUpdate: (d) => setState(() {
            _dx += d.delta.dx;
            _dy += d.delta.dy;
          }),
          onPanEnd: (_) => _soltarMover(),
          child: cuerpo,
        ),
      );
    }
    final mover = MouseRegion(
      cursor: _activo ? SystemMouseCursors.grabbing : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _encima = true),
      onExit: (_) => setState(() => _encima = false),
      child: interactivo,
    );

    return AnimatedPositioned(
      duration: _activo ? Duration.zero : duracion,
      curve: curva,
      top: top,
      left: widget.left,
      width: widget.ancho,
      height: alto,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: mover),
            // Asa para estirar (cambia la hora de fin).
            if (widget.esFin && !widget.soloLectura)
              Positioned(
                left: 0,
                right: 0,
                bottom: -4,
                height: tactil ? 16 : 10,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpDown,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onVerticalDragStart: (_) => setState(() => _activo = true),
                    onVerticalDragUpdate: (d) => setState(() => _dFin += d.delta.dy),
                    onVerticalDragEnd: (_) => _soltarEstirar(),
                    child: Center(
                      child: AnimatedOpacity(
                        duration: duracion,
                        opacity: _activo ? 1 : 0.0,
                        child: Container(
                          width: 24,
                          height: 4,
                          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
