import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../repeticion_ui.dart';
import 'calendarios.dart' show crearCalendario;
import 'comun.dart';

/// Abre el panel para crear un evento en [dia] a la hora [minutos] (o de todo el día si es null).
Future<void> nuevoEvento(BuildContext context, Fecha dia, {int? minutos}) =>
    mostrarPanel<void>(context, builder: (_) => EditorEvento(dia: dia, minutos: minutos));

Future<void> abrirEvento(BuildContext context, WidgetRef ref, String id, {Fecha? dia}) async {
  final e = await ref.read(eventosRepoProvider).obtener(id);
  if (e == null || !context.mounted) return;
  if (ref.read(soloLecturaProvider)(e)) return verEventoSuscrito(context, ref, e, dia: dia);
  final serie = Repeticion.de(e.repeat) != Repeticion.ninguna;
  await mostrarPanel<void>(context, builder: (_) => EditorEvento(evento: e, ocurrencia: serie ? dia : null));
}

/// Abre la repetición concreta que se ha tocado (o la ficha de un festivo).
Future<void> abrirOcurrencia(BuildContext context, WidgetRef ref, Ocurrencia o) {
  if (esDiaEspecial(o.evento)) return verDiaEspecial(context, o.evento);
  if (ref.read(soloLecturaProvider)(o.evento)) {
    return verEventoSuscrito(context, ref, o.evento, dia: o.dia, inicio: o.inicio, fin: o.fin);
  }
  return abrirEvento(context, ref, o.evento.id, dia: o.dia);
}

/// Ficha de un evento de un calendario suscrito (.ics): se lee, pero se cambia en su origen.
Future<void> verEventoSuscrito(BuildContext context, WidgetRef ref, Event e,
    {Fecha? dia, DateTime? inicio, DateTime? fin}) {
  final cal = (ref.read(calendariosProvider).value ?? const <Calendar>[]).where((c) => c.id == e.calendarId).firstOrNull;
  final color = colorEvento(e);
  String cuando;
  if (e.allDay) {
    final a = Fecha.parse(e.startDate)!, b = Fecha.parse(e.endDate)!;
    final d = dia ?? a;
    final dur = a.diasHasta(b);
    cuando = dur == 0 ? fechaLarga(d) : '${fechaLarga(d)} – ${fechaLarga(d.sumarDias(dur))}';
  } else {
    final i = inicio ?? e.startAt!, f = fin ?? e.endAt!;
    final d = Fecha.deInstante(i);
    cuando = i == f ? '${fechaLarga(d)} · ${horaTexto(i)}' : '${fechaLarga(d)} · ${horaTexto(i)} – ${horaTexto(f)}';
  }
  return showDialog<void>(
    context: context,
    builder: (context) {
      final p = Paleta.de(context);
      Widget linea(IconData icono, Widget texto) => Padding(
            padding: const EdgeInsets.only(top: Esp.x3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icono, size: 18, color: p.secundario)),
              const SizedBox(width: Esp.x3),
              Expanded(child: texto),
            ]),
          );
      return AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(Esp.x6, Esp.x6, Esp.x6, 0),
        title: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 4,
            height: 24,
            margin: const EdgeInsets.only(right: Esp.x3, top: 2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
          Expanded(child: SelectableText(e.title)),
        ]),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              linea(LucideIcons.clock, Text(cuando, style: Tipo.texto.copyWith(color: p.texto))),
              if (e.location.isNotEmpty)
                linea(LucideIcons.mapPin, SelectableText(e.location, style: Tipo.texto.copyWith(color: p.texto))),
              if (cal != null)
                linea(
                    LucideIcons.calendarDays,
                    Text('${cal.name} · suscrito', style: Tipo.texto.copyWith(color: p.texto))),
              if (e.notes.isNotEmpty)
                linea(LucideIcons.textAlignStart,
                    SelectableText(e.notes, style: Tipo.secundario.copyWith(color: p.texto, fontSize: 14, height: 1.45))),
              const SizedBox(height: Esp.x4),
              Text('Viene de un calendario suscrito: se actualiza solo desde su enlace y aquí no se edita.',
                  style: Tipo.secundario.copyWith(color: p.secundario)),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
      );
    },
  );
}

/// Ficha de un festivo o día importante (vienen con la app y no se editan).
Future<void> verDiaEspecial(BuildContext context, Event e) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(e.title),
        content: Text(
          '${fechaLarga(Fecha.parse(e.startDate)!)}\n\n'
          '${e.calendarId == idFestivos ? 'Festivo (España, Comunidad de Madrid o Madrid capital).' : 'Día importante.'} '
          'Puedes ocultarlos en Calendarios.',
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
      ),
    );

class EditorEvento extends ConsumerStatefulWidget {
  const EditorEvento({super.key, this.evento, this.dia, this.minutos, this.ocurrencia});

  final Event? evento;
  final Fecha? dia;
  final int? minutos;

  /// Repetición concreta que se abrió (solo en eventos repetidos): se muestra con sus fechas
  /// y al guardar o eliminar se pregunta si es solo esta, desde esta o toda la serie.
  final Fecha? ocurrencia;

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
  Fecha? _hasta;
  late int? _aviso;
  bool _alarma = false;
  late int _color;
  String? _cal;
  bool _borrado = false;
  bool _guardado = false;

  Event? get e => widget.evento;
  bool get _nuevo => e == null;

  /// Días entre el inicio de la serie y la repetición abierta (0 si no es una serie).
  int _desfase = 0;
  String _firmaInicial = '';

  /// Se abrió una repetición concreta de una serie.
  bool get _serie => !_nuevo && widget.ocurrencia != null && Repeticion.de(e!.repeat) != Repeticion.ninguna;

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
      final porDefecto = ref.read(prefsCalendariosProvider).porDefecto;
      // En un calendario suscrito no se pueden crear eventos (los pondría el enlace).
      _cal = ref.read(suscripcionesProvider).containsKey(porDefecto) ? null : porDefecto;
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
      _hasta = Fecha.parse(ev.repeatUntil);
      _aviso = ev.alertMinutes;
      _alarma = ev.alarm;
      _color = ev.color;
      _cal = ev.calendarId;
      final oc = widget.ocurrencia;
      if (_serie && oc != null) {
        _desfase = RepoEventos.anclaDe(ev).diasHasta(oc);
        _fIni = _fIni.sumarDias(_desfase);
        _fFin = _fFin.sumarDias(_desfase);
      }
    }
    _firmaInicial = _firma;
  }

  /// Todo lo editable, para saber si algo ha cambiado.
  String get _firma => [
        _titulo.text.trim(), _lugar.text, _notas.text, _todoElDia, _fIni.iso, _fFin.iso,
        if (!_todoElDia) ...[_mIni, _mFin], _rep.codigo, _hasta?.iso, _aviso, _aviso != null && _alarma, _color, _cal,
      ].join('\u0001');

  DateTime get _inicio => _fIni.aLas(_mIni ~/ 60, _mIni % 60);
  DateTime get _fin => _fFin.aLas(_mFin ~/ 60, _mFin % 60);

  bool get _cambiado => _nuevo || _firma != _firmaInicial;

  /// Crea un evento con lo que hay en el panel (en las fechas que se ven).
  Future<String> _crearConLoVisible(String t, {required Repeticion repeticion, Fecha? hasta}) => _repo.crear(
        titulo: t,
        todoElDia: _todoElDia,
        inicio: _inicio,
        fin: _fin,
        fechaInicio: _fIni,
        fechaFin: _fFin,
        lugar: _lugar.text.trim(),
        notas: _notas.text,
        color: _color,
        repeticion: repeticion,
        repetirHasta: hasta,
        avisoMinutos: _aviso,
        alarma: _aviso != null && _alarma,
        calendario: _cal,
      );

  Future<void> _guardar({Alcance alcance = Alcance.todos}) async {
    if (_guardado || _borrado) return;
    _guardado = true;
    final t = _titulo.text.trim();
    if (!_nuevo && _cambiado && _serie && alcance != Alcance.todos) {
      final dia = widget.ocurrencia!;
      final titulo = t.isEmpty ? e!.title : t;
      if (alcance == Alcance.soloEste) {
        await _repo.quitarOcurrencia(e!.id, dia);
        await _crearConLoVisible(titulo, repeticion: Repeticion.ninguna);
        return;
      }
      if (_desfase > 0) {
        await _repo.terminarAntesDe(e!.id, dia);
        await _crearConLoVisible(titulo, repeticion: _rep, hasta: _hasta);
        return;
      }
      // Desde la primera repetición = toda la serie.
    }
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
        repetirHasta: _hasta,
        avisoMinutos: _aviso,
        alarma: _aviso != null && _alarma,
        calendario: _cal,
      );
      await ref.read(prefsCalendariosProvider.notifier).usar(_cal);
    } else if (_cambiado) {
      // Toda la serie: las fechas que se ven son las de la repetición abierta; se vuelve al inicio de la serie.
      final d = Duration(days: _desfase);
      await _repo.editar(
        e!.id,
        titulo: t.isEmpty ? e!.title : t,
        todoElDia: _todoElDia,
        inicio: _inicio.subtract(d),
        fin: _fin.subtract(d),
        fechaInicio: _fIni.sumarDias(-_desfase),
        fechaFin: _fFin.sumarDias(-_desfase),
        lugar: _lugar.text.trim(),
        notas: _notas.text,
        color: _color,
        repeticion: _rep,
        repetirHasta: _hasta,
        avisoMinutos: _aviso,
        alarma: _aviso != null && _alarma,
        calendario: _cal,
      );
    }
  }

  Future<void> _eliminar() async {
    final nav = Navigator.of(context);
    final avisos = ScaffoldMessenger.maybeOf(context);
    var alcance = Alcance.todos;
    if (_serie) {
      final a = await preguntarAlcance(context, borrar: true);
      if (a == null) return;
      alcance = a;
    }
    _borrado = true;
    final dia = widget.ocurrencia;
    switch (alcance) {
      case Alcance.soloEste:
        await _repo.quitarOcurrencia(e!.id, dia!);
      case Alcance.siguientes:
        await _repo.terminarAntesDe(e!.id, dia!);
      case Alcance.todos:
        await _repo.borrar(e!.id);
    }
    nav.pop();
    if (alcance == Alcance.todos || (alcance == Alcance.siguientes && _desfase == 0)) {
      avisos?.showSnackBar(SnackBar(
        content: const Text('Evento movido a Eliminados recientemente'),
        persist: false, // con un botón, Flutter lo dejaría puesto para siempre
        action: SnackBarAction(label: 'Deshacer', onPressed: () => _repo.restaurar(e!.id)),
      ));
    }
  }

  Future<void> _hecho() async {
    final nav = Navigator.of(context);
    var alcance = Alcance.todos;
    if (_serie && _cambiado) {
      final a = await preguntarAlcance(context, borrar: false);
      if (a == null) return;
      alcance = a;
    }
    await _guardar(alcance: alcance);
    nav.pop();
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
    final suscritos = ref.watch(suscripcionesProvider);
    final cals = [
      for (final c in ref.watch(calendariosProvider).value ?? const <Calendar>[])
        if (!suscritos.containsKey(c.id)) c,
    ];
    final cal = cals.where((c) => c.id == _cal).firstOrNull;
    final colorActual = colorElegible(cal?.color ?? _color);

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
                decoration: BoxDecoration(color: colorActual, shape: BoxShape.circle),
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
              SelectorRepeticion(valor: _rep, inicio: _fIni, onChanged: (v) => setState(() => _rep = v)),
            ),
            if (_rep != Repeticion.ninguna)
              fila(
                LucideIcons.calendarX,
                'Repetir hasta',
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: TextButton(
                      key: const ValueKey('fin-repeticion'),
                      onPressed: () async {
                        final n = await _pedirFecha(_hasta ?? _fIni.sumarMeses(1));
                        if (n != null) setState(() => _hasta = n < _fIni ? _fIni : n);
                      },
                      child: Text(_hasta == null ? 'Nunca' : fechaCorta(_hasta!),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (_hasta != null)
                    BotonIcono(
                        icono: LucideIcons.x,
                        ayuda: 'Sin fin',
                        color: p.secundario,
                        onPressed: () => setState(() => _hasta = null)),
                ]),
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
            fila(
              LucideIcons.calendarDays,
              'Calendario',
              PopupMenuButton<String>(
                key: const ValueKey('elegir-calendario'),
                tooltip: 'Elegir calendario',
                onSelected: (v) async {
                  if (v == '+') {
                    final id = await crearCalendario(context, ref);
                    if (id != null && mounted) setState(() => _cal = id);
                  } else {
                    setState(() => _cal = v.isEmpty ? null : v);
                  }
                },
                itemBuilder: (_) => [
                  for (final c in cals) opcionMenu(c.id, c.id == _cal ? LucideIcons.check : LucideIcons.circle, c.name),
                  opcionMenu('', cal == null ? LucideIcons.check : LucideIcons.circleDashed, 'Sin calendario'),
                  opcionMenu('+', LucideIcons.plus, 'Nuevo calendario…'),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: Esp.x2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: colorActual, shape: BoxShape.circle)),
                    const SizedBox(width: Esp.x2),
                    Flexible(
                      child: Text(cal?.name ?? 'Sin calendario',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
                    ),
                    const SizedBox(width: Esp.x1),
                    Icon(LucideIcons.chevronsUpDown, size: 16, color: p.secundario),
                  ]),
                ),
              ),
            ),
            if (cal == null) ...[
              fila(LucideIcons.palette, 'Color', const SizedBox.shrink()),
              SelectorColor(seleccionado: _color, onChanged: (i) => setState(() => _color = i)),
            ],
            const SizedBox(height: Esp.x3),
            TextField(
              controller: _notas,
              minLines: 2,
              maxLines: 6,
              style: Tipo.texto.copyWith(color: p.texto),
              decoration: const InputDecoration(hintText: 'Notas'),
            ),
            if (_serie)
              Padding(
                padding: const EdgeInsets.only(top: Esp.x2),
                child: Text('Al pulsar Hecho eliges si el cambio es solo para este día o para toda la serie.',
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
                onPressed: _eliminar,
              ),
            const Spacer(),
            ValueListenableBuilder(
              valueListenable: _titulo,
              builder: (context, v, _) => FilledButton(
                onPressed: _nuevo && v.text.trim().isEmpty ? null : _hecho,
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
