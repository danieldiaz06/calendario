import 'package:datos/datos.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior, PointerDeviceKind;
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';
import 'editor_evento.dart';

const double _anchoHoras = 52;
const int _paso = 15; // minutos al arrastrar

/// Vista de semana (7 días) o de día (1 día) con rejilla horaria.
class VistaRejilla extends ConsumerStatefulWidget {
  const VistaRejilla({super.key, required this.dias, required this.onDia});

  final List<Fecha> dias;
  final ValueChanged<Fecha> onDia;

  @override
  ConsumerState<VistaRejilla> createState() => _VistaRejillaState();
}

class _VistaRejillaState extends ConsumerState<VistaRejilla> {
  late final ScrollController _scroll;

  double get _altoHora => MediaQuery.sizeOf(context).width < 600 ? 48 : 52;

  @override
  void initState() {
    super.initState();
    // Arranca mostrando desde las 7:00.
    _scroll = ScrollController(initialScrollOffset: 7 * 52);
  }

  @override
  void dispose() {
    _scroll.dispose();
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

    Color colorDe(Reminder r) => r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento);

    // Fila "todo el día": eventos de día completo y recordatorios sin hora.
    final todoElDia = <Fecha, List<Widget>>{};
    for (final d in dias) {
      final l = <Widget>[];
      for (final o in ocs.where((o) => o.evento.allDay && ocupaDia(o, d))) {
        final color = colorEvento(o.evento);
        l.add(GestureDetector(
          onTap: () => abrirEvento(context, ref, o.evento.id),
          child: Container(
            height: 20,
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: Esp.x1),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(4)),
            child: Text(o.evento.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.texto)),
          ),
        ));
      }
      for (final r in recordatoriosDelDia(recs, d).where((r) => r.dueAt == null)) {
        l.add(SizedBox(
          height: 22,
          child: ChipRecordatorio(r: r, color: colorDe(r), onCompletar: (v) => repoR.completar(r.id, v)),
        ));
      }
      todoElDia[d] = l;
    }
    final hayTodoElDia = todoElDia.values.any((l) => l.isNotEmpty);

    return Column(children: [
      // Cabecera con los días.
      Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
        child: Row(children: [
          const SizedBox(width: _anchoHoras),
          for (final d in dias)
            Expanded(
              child: InkWell(
                onTap: unDia ? null : () => widget.onDia(d),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Esp.x2),
                  child: _CabeceraDia(dia: d, esHoy: d == hoy, estrecha: estrecha && !unDia),
                ),
              ),
            ),
        ]),
      ),
      if (hayTodoElDia)
        Container(
          constraints: const BoxConstraints(maxHeight: 96),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
          child: SingleChildScrollView(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: _anchoHoras,
                child: Padding(
                  padding: const EdgeInsets.only(top: Esp.x1, right: Esp.x1),
                  child: Text('todo el día',
                      textAlign: TextAlign.right, style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 11)),
                ),
              ),
              for (final d in dias)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: todoElDia[d]!),
                  ),
                ),
            ]),
          ),
        ),
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          child: SizedBox(
            height: 24 * altoHora + Esp.x4,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: _anchoHoras,
                child: Stack(children: [
                  for (var h = 1; h < 24; h++)
                    Positioned(
                      top: h * altoHora - 8,
                      right: Esp.x2,
                      child: Text('${dosDigitos(h)}:00', style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 11)),
                    ),
                ]),
              ),
              Expanded(
                child: LayoutBuilder(builder: (context, c) {
                  final anchoDia = c.maxWidth / dias.length;
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                          ocurrencias: [for (final o in ocs) if (!o.evento.allDay && ocupaDia(o, dias[i])) o],
                          recordatorios: recordatoriosDelDia(recs, dias[i]).where((r) => r.dueAt != null).toList(),
                          colorDe: colorDe,
                          ahora: dias[i] == hoy ? ahora : null,
                        ),
                      ),
                  ]);
                }),
              ),
            ]),
          ),
        ),
      ),
    ]);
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
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: esHoy ? p.acento : null, shape: BoxShape.circle),
      child: Text('${dia.dia}',
          style: Tipo.texto.copyWith(color: esHoy ? Colors.white : p.texto, fontWeight: FontWeight.w600)),
    );
    final nombre = Text(
      estrecha ? iniciales[dia.diaSemana - 1] : nombresDia[dia.diaSemana - 1].substring(0, 3),
      style: Tipo.secundario.copyWith(color: esHoy ? p.acento : p.secundario),
    );
    if (estrecha) return Column(mainAxisSize: MainAxisSize.min, children: [nombre, numero]);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [nombre, const SizedBox(width: Esp.x1), numero]);
  }
}

/// Reparte en columnas los eventos que se solapan.
List<(Ocurrencia, int, int, int, int)> repartir(List<Ocurrencia> ocs, Fecha d) {
  final items = [for (final o in ocs) (o, tramoEnDia(o, d))]..sort((a, b) => a.$2.$1.compareTo(b.$2.$1));
  final res = <(Ocurrencia, int, int, int, int)>[];
  var grupo = <(Ocurrencia, int, int, int)>[];
  var finGrupo = -1;
  var finesColumna = <int>[];

  void cerrar() {
    final n = finesColumna.length;
    for (final g in grupo) {
      res.add((g.$1, g.$2, g.$3, g.$4, n));
    }
    grupo = [];
    finesColumna = [];
  }

  for (final (o, (ini, fin)) in items) {
    if (grupo.isNotEmpty && ini >= finGrupo) {
      cerrar();
      finGrupo = -1;
    }
    var col = finesColumna.indexWhere((f) => f <= ini);
    if (col == -1) {
      col = finesColumna.length;
      finesColumna.add(fin);
    } else {
      finesColumna[col] = fin;
    }
    grupo.add((o, ini, fin, col));
    if (fin > finGrupo) finGrupo = fin;
  }
  if (grupo.isNotEmpty) cerrar();
  return res;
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
  });

  final Fecha dia;
  final int indice;
  final int totalDias;
  final double anchoDia;
  final double altoHora;
  final List<Ocurrencia> ocurrencias;
  final List<Reminder> recordatorios;
  final Color Function(Reminder) colorDe;
  final DateTime? ahora;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final repoR = ref.watch(recordatoriosRepoProvider);
    final bloques = repartir(ocurrencias, dia);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final min = ((d.localPosition.dy / altoHora * 60) ~/ 30) * 30;
        nuevoEvento(context, dia, minutos: min.clamp(0, 23 * 60 + 30));
      },
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: CustomPaint(painter: _Lineas(altoHora: altoHora, color: p.linea, primera: indice == 0)),
        ),
        for (final (o, ini, fin, col, cols) in bloques)
          BloqueEvento(
            key: ValueKey('${o.evento.id}-${o.dia.iso}'),
            ocurrencia: o,
            top: ini * altoHora / 60,
            alto: (fin - ini) * altoHora / 60,
            left: col * anchoDia / cols,
            ancho: anchoDia / cols,
            anchoDia: anchoDia,
            altoHora: altoHora,
            indiceDia: indice,
            totalDias: totalDias,
            esInicio: o.dia == dia,
            esFin: o.ultimoDia == dia,
          ),
        for (final r in recordatorios)
          Positioned(
            top: minutosDelDia(r.dueAt!) * altoHora / 60,
            left: 0,
            right: 2,
            height: 22,
            child: Container(
              decoration: BoxDecoration(
                color: p.fondo.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: colorDe(r).withValues(alpha: 0.5)),
              ),
              child: ChipRecordatorio(
                r: r,
                color: colorDe(r),
                conHora: anchoDia > 90,
                onCompletar: (v) => repoR.completar(r.id, v),
              ),
            ),
          ),
        if (ahora != null)
          Positioned(
            top: minutosDelDia(ahora!) * altoHora / 60 - 1,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Row(children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: rojo, shape: BoxShape.circle)),
                Expanded(child: Container(height: 2, color: rojo)),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Lineas extends CustomPainter {
  _Lineas({required this.altoHora, required this.color, required this.primera});
  final double altoHora;
  final Color color;
  final bool primera;

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var h = 1; h < 24; h++) {
      final y = h * altoHora + 0.5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pincel);
    }
    canvas.drawLine(const Offset(0.5, 0), Offset(0.5, size.height), pincel);
  }

  @override
  bool shouldRepaint(_Lineas old) => old.altoHora != altoHora || old.color != color;
}

/// Bloque de un evento: se arrastra para moverlo y se estira por abajo para cambiar la duración.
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

  @override
  ConsumerState<BloqueEvento> createState() => _BloqueEventoState();
}

class _BloqueEventoState extends ConsumerState<BloqueEvento> {
  double _dx = 0;
  double _dy = 0;
  double _dFin = 0;
  bool _activo = false;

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
      await ref.read(eventosRepoProvider).desplazar(widget.ocurrencia.evento.id, delta: Duration(days: dias, minutes: min));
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
    final corto = alto < 36;

    final cuerpo = Container(
      margin: const EdgeInsets.only(right: 2, bottom: 1),
      padding: const EdgeInsets.symmetric(horizontal: Esp.x1, vertical: 2),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: _activo ? 0.32 : 0.2), p.fondo),
        borderRadius: BorderRadius.circular(4),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            corto && widget.esInicio ? '${horaTexto(o.inicio!)} ${e.title}' : e.title,
            maxLines: corto ? 1 : 3,
            softWrap: widget.ancho > 64,
            overflow: widget.ancho > 64 ? TextOverflow.ellipsis : TextOverflow.clip,
            style: Tipo.secundario.copyWith(color: p.texto, fontWeight: FontWeight.w600),
          ),
          if (!corto && widget.ancho > 60) ...[
            Text(rangoHoras(o), maxLines: 1, overflow: TextOverflow.clip, style: Tipo.secundario.copyWith(color: p.secundario)),
            if (e.location.isNotEmpty)
              Text(e.location, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.secundario)),
          ],
        ]),
      ),
    );

    // Con el dedo: mantener pulsado y arrastrar (para no robar el desplazamiento).
    // Con el ratón: arrastrar directamente.
    final mover = GestureDetector(
      supportedDevices: dedo,
      onTap: () => abrirEvento(context, ref, e.id),
      onLongPressStart: (_) => setState(() => _activo = true),
      onLongPressMoveUpdate: (d) => setState(() {
        _dx = d.offsetFromOrigin.dx;
        _dy = d.offsetFromOrigin.dy;
      }),
      onLongPressEnd: (_) => _soltarMover(),
      child: MouseRegion(
        cursor: _activo ? SystemMouseCursors.grabbing : SystemMouseCursors.click,
        child: GestureDetector(
          supportedDevices: raton,
          dragStartBehavior: DragStartBehavior.down,
          onTap: () => abrirEvento(context, ref, e.id),
          onPanStart: (_) => setState(() => _activo = true),
          onPanUpdate: (d) => setState(() {
            _dx += d.delta.dx;
            _dy += d.delta.dy;
          }),
          onPanEnd: (_) => _soltarMover(),
          child: cuerpo,
        ),
      ),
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
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: mover),
          // Asa para estirar (cambia la hora de fin).
          if (widget.esFin)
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
                          width: 24, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
