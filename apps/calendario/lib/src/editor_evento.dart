import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';

/// Abre el panel para crear un evento en [dia] a la hora [minutos] (o de todo el día si es null).
Future<void> nuevoEvento(BuildContext context, Fecha dia, {int? minutos}) =>
    mostrarPanel<void>(context, builder: (_) => EditorEvento(dia: dia, minutos: minutos));

Future<void> abrirEvento(BuildContext context, WidgetRef ref, String id) async {
  final e = await ref.read(eventosRepoProvider).obtener(id);
  if (e == null || !context.mounted) return;
  await mostrarPanel<void>(context, builder: (_) => EditorEvento(evento: e));
}

class EditorEvento extends ConsumerStatefulWidget {
  const EditorEvento({super.key, this.evento, this.dia, this.minutos});

  final Event? evento;
  final Fecha? dia;
  final int? minutos;

  @override
  ConsumerState<EditorEvento> createState() => _EditorEventoState();
}

class _EditorEventoState extends ConsumerState<EditorEvento> {
  late final RepoEventos _repo;
  late final TextEditingController _titulo;
  late final TextEditingController _lugar;
  late final TextEditingController _notas;
  late bool _todoElDia;
  late Fecha _fIni;
  late Fecha _fFin;
  late int _mIni; // minutos desde 00:00
  late int _mFin;
  late Repeticion _rep;
  late int? _aviso;
  bool _alarma = false;
  late int _color;
  bool _borrado = false;
  bool _guardado = false;

  Event? get e => widget.evento;
  bool get _nuevo => e == null;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(eventosRepoProvider);
    final ev = e;
    _titulo = TextEditingController(text: ev?.title ?? '');
    _lugar = TextEditingController(text: ev?.location ?? '');
    _notas = TextEditingController(text: ev?.notes ?? '');
    if (ev == null) {
      _todoElDia = widget.minutos == null;
      _fIni = _fFin = widget.dia ?? Tiempo.hoy();
      _mIni = widget.minutos ?? 9 * 60;
      _mFin = (_mIni + 60).clamp(0, 24 * 60 - 1);
      _rep = Repeticion.ninguna;
      _aviso = _todoElDia ? null : 10;
      _color = 1;
    } else {
      _todoElDia = ev.allDay;
      if (ev.allDay) {
        _fIni = Fecha.parse(ev.startDate)!;
        _fFin = Fecha.parse(ev.endDate)!;
        _mIni = 9 * 60;
        _mFin = 10 * 60;
      } else {
        _fIni = Fecha.deInstante(ev.startAt!);
        _fFin = Fecha.deInstante(ev.endAt!);
        _mIni = minutosDelDia(ev.startAt!);
        _mFin = minutosDelDia(ev.endAt!);
      }
      _rep = Repeticion.de(ev.repeat);
      _aviso = ev.alertMinutes;
      _alarma = ev.alarm;
      _color = ev.color;
    }
  }

  DateTime get _inicio => _fIni.aLas(_mIni ~/ 60, _mIni % 60);
  DateTime get _fin => _fFin.aLas(_mFin ~/ 60, _mFin % 60);

  bool get _cambiado {
    final ev = e;
    if (ev == null) return true;
    return _titulo.text.trim() != ev.title ||
        _lugar.text != ev.location ||
        _notas.text != ev.notes ||
        _todoElDia != ev.allDay ||
        (_todoElDia
            ? (_fIni.iso != ev.startDate || _fFin.iso != ev.endDate)
            : (_inicio != ev.startAt || _fin != ev.endAt)) ||
        _rep.codigo != ev.repeat ||
        _aviso != ev.alertMinutes ||
        (_aviso != null && _alarma) != ev.alarm ||
        _color != ev.color;
  }

  Future<void> _guardar() async {
    if (_guardado || _borrado) return;
    _guardado = true;
    final t = _titulo.text.trim();
    if (_nuevo) {
      if (t.isEmpty) return;
      await _repo.crear(
        titulo: t,
        todoElDia: _todoElDia,
        inicio: _inicio,
        fin: _fin,
        fechaInicio: _fIni,
        fechaFin: _fFin,
        lugar: _lugar.text.trim(),
        notas: _notas.text,
        color: _color,
        repeticion: _rep,
        avisoMinutos: _aviso,
        alarma: _aviso != null && _alarma,
      );
    } else if (_cambiado) {
      await _repo.editar(
        e!.id,
        titulo: t.isEmpty ? e!.title : t,
        todoElDia: _todoElDia,
        inicio: _inicio,
        fin: _fin,
        fechaInicio: _fIni,
        fechaFin: _fFin,
        lugar: _lugar.text.trim(),
        notas: _notas.text,
        color: _color,
        repeticion: _rep,
        avisoMinutos: _aviso,
        alarma: _aviso != null && _alarma,
      );
    }
  }

  /// Los eventos existentes se guardan al cerrar el panel de cualquier forma.
  @override
  void dispose() {
    if (!_nuevo) _guardar();
    _titulo.dispose();
    _lugar.dispose();
    _notas.dispose();
    super.dispose();
  }

  Future<Fecha?> _pedirFecha(Fecha f) async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(f.anio, f.mes, f.dia),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    return d == null ? null : Fecha(d.year, d.month, d.day);
  }

  Future<int?> _pedirHora(int minutos) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutos ~/ 60, minute: minutos % 60),
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  /// Al cambiar el inicio se conserva la duración.
  void _nuevoInicio(Fecha f, int m) {
    if (_todoElDia) {
      final dias = _fIni.diasHasta(_fFin);
      setState(() {
        _fIni = f;
        _fFin = f.sumarDias(dias);
      });
      return;
    }
    final dur = _fin.difference(_inicio);
    final ini = f.aLas(m ~/ 60, m % 60);
    final fin = ini.add(dur);
    setState(() {
      _fIni = f;
      _mIni = m;
      _fFin = Fecha.deInstante(fin);
      _mFin = minutosDelDia(fin);
    });
  }

  void _nuevoFin(Fecha f, int m) {
    if (_todoElDia) {
      setState(() => _fFin = f < _fIni ? _fIni : f);
      return;
    }
    final fin = f.aLas(m ~/ 60, m % 60);
    setState(() {
      if (fin.isAfter(_inicio)) {
        _fFin = f;
        _mFin = m;
      } else {
        final ajustado = _inicio.add(const Duration(minutes: 15));
        _fFin = Fecha.deInstante(ajustado);
        _mFin = minutosDelDia(ajustado);
      }
    });
  }

  String _hora(int m) => '${dosDigitos(m ~/ 60)}:${dosDigitos(m % 60)}';

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);

    Widget fila(IconData icono, String texto, Widget control) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: tactil),
          child: Row(children: [
            Icon(icono, size: 20, color: p.secundario),
            const SizedBox(width: Esp.x3),
            Text(texto, style: Tipo.texto.copyWith(color: p.texto)),
            const SizedBox(width: Esp.x2),
            Expanded(child: Align(alignment: Alignment.centerRight, child: control)),
          ]),
        );

    Widget momento(Fecha f, int m, void Function(Fecha, int) cambiar) => Wrap(
          alignment: WrapAlignment.end,
          children: [
            TextButton(
              onPressed: () async {
                final n = await _pedirFecha(f);
                if (n != null) cambiar(n, m);
              },
              child: Text(fechaCorta(f)),
            ),
            if (!_todoElDia)
              TextButton(
                onPressed: () async {
                  final n = await _pedirHora(m);
                  if (n != null) cambiar(f, n);
                },
                child: Text(_hora(m)),
              ),
          ],
        );

    final campoSinBorde = InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      hintStyle: Tipo.texto.copyWith(color: p.secundario),
    );

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Esp.x5, Esp.x4, Esp.x5, Esp.x2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: colorElegible(_color), shape: BoxShape.circle),
              ),
              const SizedBox(width: Esp.x3),
              Expanded(
                child: TextField(
                  controller: _titulo,
                  autofocus: _nuevo,
                  style: Tipo.seccion.copyWith(color: p.texto),
                  decoration: campoSinBorde.copyWith(
                      hintText: 'Nuevo evento', hintStyle: Tipo.seccion.copyWith(color: p.secundario)),
                ),
              ),
            ]),
            const SizedBox(height: Esp.x2),
            Row(children: [
              Icon(LucideIcons.mapPin, size: 20, color: p.secundario),
              const SizedBox(width: Esp.x3),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: tactil),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: _lugar,
                      style: Tipo.texto.copyWith(color: p.texto),
                      decoration: campoSinBorde.copyWith(hintText: 'Lugar'),
                    ),
                  ),
                ),
              ),
            ]),
            Divider(color: p.linea),
            fila(
              LucideIcons.sun,
              'Todo el día',
              Switch(value: _todoElDia, onChanged: (v) => setState(() => _todoElDia = v)),
            ),
            fila(LucideIcons.clock, 'Empieza', momento(_fIni, _mIni, _nuevoInicio)),
            fila(LucideIcons.clockArrowDown, 'Termina', momento(_fFin, _mFin, _nuevoFin)),
            Divider(color: p.linea),
            fila(
              LucideIcons.repeat,
              'Repetir',
              desplegable<Repeticion>(
                valor: _rep,
                opciones: Repeticion.values,
                texto: (x) => x.texto,
                onChanged: (v) => setState(() => _rep = v ?? Repeticion.ninguna),
              ),
            ),
            fila(
              LucideIcons.bell,
              'Aviso',
              desplegable<int?>(
                valor: _aviso,
                opciones: opcionesAviso,
                texto: textoAviso,
                onChanged: (v) => setState(() => _aviso = v),
              ),
            ),
            fila(
              LucideIcons.alarmClock,
              'Sonar como alarma',
              Switch(
                value: _aviso != null && _alarma,
                onChanged: (v) => setState(() {
                  _alarma = v;
                  if (v && _aviso == null) _aviso = 0;
                }),
              ),
            ),
            if (_aviso != null && _alarma)
              Padding(
                padding: const EdgeInsets.only(left: 32, bottom: Esp.x1),
                child: Text('El aviso sonará como una alarma del reloj, aunque el iPhone esté en silencio.',
                    style: Tipo.secundario.copyWith(color: p.secundario)),
              ),
            if (_todoElDia && _aviso != null)
              Padding(
                padding: const EdgeInsets.only(left: 32, bottom: Esp.x1),
                child: Text('En los eventos de todo el día se avisa respecto a las 9:00.',
                    style: Tipo.secundario.copyWith(color: p.secundario)),
              ),
            Divider(color: p.linea),
            fila(LucideIcons.palette, 'Color', const SizedBox.shrink()),
            SelectorColor(seleccionado: _color, onChanged: (i) => setState(() => _color = i)),
            const SizedBox(height: Esp.x3),
            TextField(
              controller: _notas,
              minLines: 2,
              maxLines: 6,
              style: Tipo.texto.copyWith(color: p.texto),
              decoration: const InputDecoration(hintText: 'Notas'),
            ),
            if (!_nuevo && _rep != Repeticion.ninguna)
              Padding(
                padding: const EdgeInsets.only(top: Esp.x2),
                child: Text('Los cambios se aplican a todas las repeticiones.',
                    style: Tipo.secundario.copyWith(color: p.secundario)),
              ),
          ]),
        ),
      ),
      Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.linea))),
        padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2),
        child: SafeArea(
          top: false,
          child: Row(children: [
            if (_nuevo)
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar'))
            else
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: rojo),
                icon: const Icon(LucideIcons.trash2, size: 18),
                label: const Text('Eliminar'),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  _borrado = true;
                  await _repo.borrar(e!.id);
                  nav.pop();
                },
              ),
            const Spacer(),
            ValueListenableBuilder(
              valueListenable: _titulo,
              builder: (context, v, _) => FilledButton(
                onPressed: _nuevo && v.text.trim().isEmpty
                    ? null
                    : () async {
                        final nav = Navigator.of(context);
                        await _guardar();
                        nav.pop();
                      },
                child: Text(_nuevo ? 'Añadir' : 'Hecho'),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Desplegable alineado a la derecha que recorta el texto si no cabe.
Widget desplegable<T>({
  required T valor,
  required List<T> opciones,
  required String Function(T) texto,
  required ValueChanged<T?> onChanged,
}) =>
    DropdownButton<T>(
      value: valor,
      isExpanded: true,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(radio),
      selectedItemBuilder: (context) => [
        for (final x in opciones)
          Align(
            alignment: Alignment.centerRight,
            child: Text(texto(x), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      items: [for (final x in opciones) DropdownMenuItem(value: x, child: Text(texto(x)))],
      onChanged: onChanged,
    );
