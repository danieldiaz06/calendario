import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';
import 'editor_evento.dart';
import 'mes.dart';
import 'rejilla.dart';

class InicioCalendario extends ConsumerStatefulWidget {
  const InicioCalendario({super.key});

  @override
  ConsumerState<InicioCalendario> createState() => _InicioCalendarioState();
}

class _InicioCalendarioState extends ConsumerState<InicioCalendario> {
  VistaCal? _vista; // null hasta conocer el ancho
  Fecha _fecha = Tiempo.hoy();
  bool _verContenido = true;
  bool _buscando = false;
  final _busqueda = TextEditingController();
  final _focoBusqueda = FocusNode();

  @override
  void dispose() {
    _busqueda.dispose();
    _focoBusqueda.dispose();
    super.dispose();
  }

  void _mover(int sentido) => setState(() {
        _fecha = switch (_vista!) {
          VistaCal.mes => _fecha.sumarMeses(sentido),
          VistaCal.semana => _fecha.sumarDias(7 * sentido),
          VistaCal.dia => _fecha.sumarDias(sentido),
        };
      });

  void _irADia(Fecha f, {bool vistaDia = true}) => setState(() {
        _fecha = f;
        if (vistaDia) _vista = VistaCal.dia;
        _verContenido = true;
        _buscando = false;
        _busqueda.clear();
      });

  void _crear() {
    final hoy = Tiempo.hoy();
    int minutos = 9 * 60;
    if (_fecha == hoy) {
      final m = Tiempo.aMadrid(Tiempo.ahoraUtc());
      minutos = ((m.hour + 1) * 60).clamp(0, 23 * 60);
    }
    nuevoEvento(context, _fecha, minutos: minutos);
  }

  void _buscar() {
    setState(() {
      _buscando = true;
      _verContenido = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focoBusqueda.requestFocus());
  }

  void _cerrar() {
    if (_buscando) {
      setState(() {
        _buscando = false;
        _busqueda.clear();
      });
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  String _titulo(bool compacta) => switch (_vista!) {
        VistaCal.mes => mesAnio(_fecha),
        VistaCal.semana => _tituloSemana(_fecha.lunes),
        VistaCal.dia => compacta ? _diaCorto(_fecha) : fechaLarga(_fecha),
      };

  /// "Martes 8 dic" (el año solo si no es el actual).
  String _diaCorto(Fecha f) {
    final d = nombresDia[f.diaSemana - 1];
    final anio = f.anio == Tiempo.hoy().anio ? '' : ' ${f.anio}';
    return '${d[0].toUpperCase()}${d.substring(1)} ${f.dia} ${nombresMes[f.mes - 1].substring(0, 3)}$anio';
  }

  String _tituloSemana(Fecha lunes) {
    final domingo = lunes.sumarDias(6);
    if (lunes.mes == domingo.mes) return mesAnio(lunes);
    final a = nombresMes[lunes.mes - 1].substring(0, 3), b = nombresMes[domingo.mes - 1].substring(0, 3);
    return '${a[0].toUpperCase()}${a.substring(1)} – $b ${domingo.anio}';
  }

  @override
  Widget build(BuildContext context) {
    final d = disposicionDe(MediaQuery.sizeOf(context).width);
    _vista ??= d == Disposicion.compacta ? VistaCal.dia : VistaCal.semana;
    return Atajos(
      onCrear: _crear,
      onBuscar: _buscar,
      onCerrar: _cerrar,
      child: MarcoAdaptable(
        contenidoActivo: _verContenido,
        onVolver: () => setState(() {
          _verContenido = false;
          _buscando = false;
          _busqueda.clear();
        }),
        lateral: _Lateral(
          fecha: _fecha,
          onDia: (f) => _irADia(f, vistaDia: d == Disposicion.compacta || _vista == VistaCal.dia),
          onBuscar: _buscar,
        ),
        contenido: _contenido(d),
      ),
    );
  }

  Widget _contenido(Disposicion d) {
    final p = Paleta.de(context);
    final compacta = d == Disposicion.compacta;
    final vista = _vista!;

    final selector = SegmentedButton<VistaCal>(
      showSelectedIcon: false,
      style: ButtonStyle(
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: compacta ? Esp.x1 : Esp.x3))),
      segments: [
        for (final v in VistaCal.values)
          ButtonSegment(value: v, label: Text(v.nombre, maxLines: 1, softWrap: false, overflow: TextOverflow.fade)),
      ],
      selected: {vista},
      onSelectionChanged: (s) => setState(() => _vista = s.first),
    );
    final navegacion = Row(mainAxisSize: MainAxisSize.min, children: [
      BotonIcono(icono: LucideIcons.chevronLeft, ayuda: 'Anterior', onPressed: () => _mover(-1)),
      TextButton(onPressed: () => setState(() => _fecha = Tiempo.hoy()), child: const Text('Hoy')),
      BotonIcono(icono: LucideIcons.chevronRight, ayuda: 'Siguiente', onPressed: () => _mover(1)),
    ]);

    Widget cuerpo;
    if (_buscando) {
      cuerpo = _Resultados(consulta: _busqueda.text, onAbrir: (f) => _irADia(f));
    } else {
      cuerpo = switch (vista) {
        VistaCal.mes => VistaMes(fecha: _fecha, onDia: (f) => _irADia(f)),
        VistaCal.semana => VistaRejilla(
            key: const ValueKey('semana'),
            dias: [for (var i = 0; i < 7; i++) _fecha.lunes.sumarDias(i)],
            onDia: (f) => _irADia(f),
          ),
        VistaCal.dia => VistaRejilla(key: const ValueKey('dia'), dias: [_fecha], onDia: (f) => _irADia(f)),
      };
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BarraContenido(
        centro: Text(
          _buscando ? 'Buscar' : _titulo(compacta),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: (compacta ? Tipo.texto : Tipo.seccion).copyWith(color: p.texto, fontWeight: FontWeight.w600),
        ),
        acciones: [
          if (!compacta && !_buscando) ...[navegacion, const SizedBox(width: Esp.x2)],
          BotonIcono(
            icono: _buscando ? LucideIcons.x : LucideIcons.search,
            ayuda: _buscando ? 'Cerrar búsqueda (Esc)' : 'Buscar (Ctrl+F)',
            onPressed: _buscando ? _cerrar : _buscar,
          ),
          BotonIcono(icono: LucideIcons.plus, ayuda: 'Nuevo evento (Ctrl+N)', onPressed: _crear),
        ],
      ),
      if (_buscando)
        CampoBusqueda(
          controller: _busqueda,
          focusNode: _focoBusqueda,
          hint: 'Buscar eventos',
          onChanged: (_) => setState(() {}),
        )
      else
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
          padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2),
          child: Row(children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: selector)),
            if (compacta) navegacion,
          ]),
        ),
      Expanded(child: AnimatedSwitcher(duration: duracion, switchInCurve: curva, child: cuerpo)),
    ]);
  }
}

/// Barra lateral: mes pequeño para navegar y agenda del día elegido.
class _Lateral extends ConsumerStatefulWidget {
  const _Lateral({required this.fecha, required this.onDia, required this.onBuscar});

  final Fecha fecha;
  final ValueChanged<Fecha> onDia;
  final VoidCallback onBuscar;

  @override
  ConsumerState<_Lateral> createState() => _LateralState();
}

class _LateralState extends ConsumerState<_Lateral> {
  late Fecha _mes = widget.fecha.inicioMes;

  @override
  void didUpdateWidget(_Lateral old) {
    super.didUpdateWidget(old);
    if (old.fecha != widget.fecha) _mes = widget.fecha.inicioMes;
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};
    final repoR = ref.watch(recordatoriosRepoProvider);
    final hoy = Tiempo.hoy();
    final inicio = inicioRejillaMes(_mes);
    final ocsMes = RepoEventos.expandir(eventos, inicio, inicio.sumarDias(41));
    final conAlgo = <Fecha>{
      for (final o in ocsMes)
        for (var f = o.dia; f <= o.ultimoDia; f = f.sumarDias(1)) f,
      for (final r in recs)
        if (r.parentId == null && !r.completado && r.fecha != null) r.fecha!,
    };
    final dia = widget.fecha;
    final ocsDia = RepoEventos.expandir(eventos, dia, dia);
    final recsDia = recordatoriosDelDia(recs, dia);

    return Column(children: [
      Expanded(
        child: ListView(padding: EdgeInsets.zero, children: [
          CabeceraLateral(titulo: 'Calendario', acciones: [
            BotonIcono(icono: LucideIcons.search, ayuda: 'Buscar (Ctrl+F)', onPressed: widget.onBuscar),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
            child: Row(children: [
              const SizedBox(width: Esp.x2),
              Expanded(child: Text(mesAnio(_mes), style: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600))),
              BotonIcono(
                  icono: LucideIcons.chevronLeft,
                  ayuda: 'Mes anterior',
                  onPressed: () => setState(() => _mes = _mes.sumarMeses(-1))),
              BotonIcono(
                  icono: LucideIcons.chevronRight,
                  ayuda: 'Mes siguiente',
                  onPressed: () => setState(() => _mes = _mes.sumarMeses(1))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
            child: Column(children: [
              Row(children: [
                for (final i in iniciales)
                  Expanded(
                      child: Text(i, textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario))),
              ]),
              for (var s = 0; s < 6; s++)
                Row(children: [
                  for (var d = 0; d < 7; d++)
                    Expanded(
                      child: _DiaMini(
                        dia: inicio.sumarDias(s * 7 + d),
                        delMes: inicio.sumarDias(s * 7 + d).mes == _mes.mes,
                        esHoy: inicio.sumarDias(s * 7 + d) == hoy,
                        elegido: inicio.sumarDias(s * 7 + d) == dia,
                        conAlgo: conAlgo.contains(inicio.sumarDias(s * 7 + d)),
                        onTap: () => widget.onDia(inicio.sumarDias(s * 7 + d)),
                      ),
                    ),
                ]),
            ]),
          ),
          TituloSeccion(fechaCorta(dia)),
          if (ocsDia.isEmpty && recsDia.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x2),
              child: Text('Sin eventos', style: Tipo.secundario.copyWith(color: p.secundario)),
            ),
          for (final o in ocsDia)
            InkWell(
              onTap: () => abrirEvento(context, ref, o.evento.id),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: tactil),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x1),
                  child: Row(children: [
                    Container(
                        width: 3,
                        height: 32,
                        decoration: BoxDecoration(color: colorEvento(o.evento), borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: Esp.x3),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.evento.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
                        Text(o.evento.allDay ? 'Todo el día' : rangoHoras(o),
                            style: Tipo.secundario.copyWith(color: p.secundario)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          for (final r in recsDia)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Esp.x4),
              child: SizedBox(
                height: tactil,
                child: ChipRecordatorio(
                  r: r,
                  tamano: 18,
                  color: r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento),
                  onCompletar: (v) => repoR.completar(r.id, v),
                ),
              ),
            ),
          const SizedBox(height: Esp.x4),
        ]),
      ),
      const PieSesion(),
    ]);
  }
}

class _DiaMini extends StatelessWidget {
  const _DiaMini({
    required this.dia,
    required this.delMes,
    required this.esHoy,
    required this.elegido,
    required this.conAlgo,
    required this.onTap,
  });

  final Fecha dia;
  final bool delMes;
  final bool esHoy;
  final bool elegido;
  final bool conAlgo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final fondo = esHoy ? p.acento : (elegido ? p.seleccion : null);
    return InkResponse(
      onTap: onTap,
      radius: 20,
      child: SizedBox(
        height: 40,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
            child: Text(
              '${dia.dia}',
              style: Tipo.secundario.copyWith(
                color: esHoy ? Colors.white : (delMes ? p.texto : p.secundario.withValues(alpha: 0.5)),
                fontWeight: esHoy || elegido ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          Container(
            width: 4,
            height: 4,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(color: conAlgo ? p.secundario : Colors.transparent, shape: BoxShape.circle),
          ),
        ]),
      ),
    );
  }
}

/// Resultados de búsqueda de eventos.
class _Resultados extends ConsumerWidget {
  const _Resultados({required this.consulta, required this.onAbrir});
  final String consulta;
  final ValueChanged<Fecha> onAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final q = consulta.trim().toLowerCase();
    if (q.isEmpty) {
      return const Vacio(icono: LucideIcons.search, texto: 'Escribe para buscar eventos');
    }
    final eventos = (ref.watch(eventosProvider).value ?? const <Event>[])
        .where((e) =>
            e.title.toLowerCase().contains(q) ||
            e.location.toLowerCase().contains(q) ||
            e.notes.toLowerCase().contains(q))
        .toList();
    Fecha inicioDe(Event e) => e.allDay ? Fecha.parse(e.startDate)! : Fecha.deInstante(e.startAt!);
    eventos.sort((a, b) => inicioDe(b).compareTo(inicioDe(a)));
    if (eventos.isEmpty) {
      return Vacio(icono: LucideIcons.search, texto: 'Sin resultados para "${consulta.trim()}"');
    }
    return ListView(children: [
      for (final e in eventos)
        InkWell(
          onTap: () => onAbrir(inicioDe(e)),
          child: Container(
            constraints: const BoxConstraints(minHeight: tactil),
            padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x2),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
            child: Row(children: [
              Container(
                  width: 10, height: 10, decoration: BoxDecoration(color: colorEvento(e), shape: BoxShape.circle)),
              const SizedBox(width: Esp.x3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title, style: Tipo.texto.copyWith(color: p.texto)),
                  Text(
                    [
                      fechaLarga(inicioDe(e)),
                      if (!e.allDay) horaTexto(e.startAt!),
                      if (Repeticion.de(e.repeat) != Repeticion.ninguna) Repeticion.de(e.repeat).texto.toLowerCase(),
                      if (e.location.isNotEmpty) e.location,
                    ].join(' · '),
                    style: Tipo.secundario.copyWith(color: p.secundario),
                  ),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}
