import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'calendarios.dart';
import 'comun.dart';
import 'editor_evento.dart';
import 'anio.dart';
import 'lista.dart';
import 'mes.dart';
import 'meses.dart';
import 'rejilla.dart';

class InicioCalendario extends ConsumerStatefulWidget {
  const InicioCalendario({super.key});

  @override
  ConsumerState<InicioCalendario> createState() => _InicioCalendarioState();
}

class _InicioCalendarioState extends ConsumerState<InicioCalendario> {
  // Pantalla ancha (Windows, iPad): vista elegida con los botones de arriba.
  VistaCal _vista = VistaCal.semana;
  bool _verContenido = true;

  // iPhone: niveles como en Calendario de Apple (0 año, 1 mes, 2 día).
  int _nivel = 2;
  VistaCal _vistaDia = VistaCal.dia; // dia, varios o lista
  EstiloMes _estiloMes = EstiloMes.compacto;
  Fecha _mesVisible = Tiempo.hoy().inicioMes;

  Fecha _fecha = Tiempo.hoy();

  /// Sube cada vez que se pulsa «Hoy»: las vistas que se desplazan solas (meses y años seguidos,
  /// horas del día) se vuelven a crear colocadas en hoy y en la hora actual.
  int _saltos = 0;
  bool _buscando = false;
  final _busqueda = TextEditingController();
  final _focoBusqueda = FocusNode();

  @override
  void dispose() {
    _busqueda.dispose();
    _focoBusqueda.dispose();
    super.dispose();
  }

  void _ponerFecha(Fecha f) {
    _fecha = f;
    _mesVisible = f.inicioMes;
  }

  void _mover(int sentido) => setState(() {
        _ponerFecha(switch (_vista) {
          VistaCal.mes => _fecha.sumarMeses(sentido),
          VistaCal.anio => _fecha.sumarMeses(12 * sentido),
          VistaCal.semana || VistaCal.lista => _fecha.sumarDias(7 * sentido),
          VistaCal.varios => _fecha.sumarDias(3 * sentido),
          VistaCal.dia => _fecha.sumarDias(sentido),
        });
      });

  void _irADia(Fecha f, {bool vistaDia = true}) => setState(() {
        _ponerFecha(f);
        if (vistaDia) _vista = VistaCal.dia;
        _nivel = 2;
        if (_vistaDia == VistaCal.lista) _vistaDia = VistaCal.dia;
        _verContenido = true;
        _buscando = false;
        _busqueda.clear();
      });

  void _hoy() => setState(() {
        _ponerFecha(Tiempo.hoy());
        _saltos++;
      });

  /// iPhone: sube un nivel (día → mes → año).
  void _subir() => setState(() {
        if (_nivel > 0) _nivel--;
        _mesVisible = _fecha.inicioMes;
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

  String _titulo() => switch (_vista) {
        VistaCal.mes => mesAnio(_fecha),
        VistaCal.anio => '${_fecha.anio}',
        VistaCal.semana => _tituloSemana(_fecha.lunes),
        VistaCal.varios || VistaCal.lista => 'Desde el ${fechaCorta(_fecha)}',
        VistaCal.dia => fechaLarga(_fecha),
      };

  String _tituloSemana(Fecha lunes) {
    final domingo = lunes.sumarDias(6);
    if (lunes.mes == domingo.mes) return mesAnio(lunes);
    final a = nombresMes[lunes.mes - 1].substring(0, 3), b = nombresMes[domingo.mes - 1].substring(0, 3);
    return '${a[0].toUpperCase()}${a.substring(1)} – $b ${domingo.anio}';
  }

  @override
  Widget build(BuildContext context) {
    final d = disposicionDe(MediaQuery.sizeOf(context).width);
    if (d == Disposicion.compacta) {
      return Atajos(onCrear: _crear, onBuscar: _buscar, onCerrar: _cerrar, child: _compacta());
    }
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
          onDia: (f) => _irADia(f, vistaDia: _vista == VistaCal.dia),
          onBuscar: _buscar,
        ),
        contenido: _contenido(),
      ),
    );
  }

  // ---------------- Pantalla ancha ----------------

  static const _vistasAnchas = [VistaCal.dia, VistaCal.semana, VistaCal.mes, VistaCal.anio, VistaCal.lista];

  Widget _contenido() {
    final p = Paleta.de(context);
    final selector = SegmentedButton<VistaCal>(
      showSelectedIcon: false,
      style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Esp.x3))),
      segments: [
        for (final v in _vistasAnchas)
          ButtonSegment(value: v, label: Text(v.nombre, maxLines: 1, softWrap: false, overflow: TextOverflow.fade)),
      ],
      selected: {_vista},
      onSelectionChanged: (s) => setState(() => _vista = s.first),
    );
    final navegacion = Row(mainAxisSize: MainAxisSize.min, children: [
      BotonIcono(icono: LucideIcons.chevronLeft, ayuda: 'Anterior', onPressed: () => _mover(-1)),
      TextButton(onPressed: _hoy, child: const Text('Hoy')),
      BotonIcono(icono: LucideIcons.chevronRight, ayuda: 'Siguiente', onPressed: () => _mover(1)),
    ]);

    Widget cuerpo;
    if (_buscando) {
      cuerpo = _Resultados(consulta: _busqueda.text, onAbrir: (f) => _irADia(f));
    } else {
      cuerpo = switch (_vista) {
        VistaCal.mes => VistaMes(fecha: _fecha, onDia: (f) => _irADia(f)),
        VistaCal.semana => VistaRejilla(
            key: ValueKey('semana-$_saltos'),
            dias: [for (var i = 0; i < 7; i++) _fecha.lunes.sumarDias(i)],
            onDia: (f) => _irADia(f),
          ),
        VistaCal.varios => VistaRejilla(
            key: ValueKey('varios-$_saltos'),
            dias: [for (var i = 0; i < 3; i++) _fecha.sumarDias(i)],
            onDia: (f) => _irADia(f),
          ),
        VistaCal.dia => VistaRejilla(key: ValueKey('dia-$_saltos'), dias: [_fecha], onDia: (f) => _irADia(f)),
        VistaCal.anio => VistaAnio(
            key: ValueKey('anio-${_fecha.anio}'),
            anio: _fecha.anio,
            onMes: (m) => setState(() {
              _ponerFecha(m);
              _vista = VistaCal.mes;
            }),
          ),
        VistaCal.lista => VistaLista(key: ValueKey('lista-${_fecha.iso}'), desde: _fecha, onDia: (f) => _irADia(f)),
      };
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BarraContenido(
        centro: Text(
          _buscando ? 'Buscar' : _titulo(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Tipo.seccion.copyWith(color: p.texto, fontWeight: FontWeight.w600),
        ),
        acciones: [
          if (!_buscando) ...[navegacion, const SizedBox(width: Esp.x2)],
          if (!_buscando)
            BotonIcono(
              key: const ValueKey('calendarios'),
              icono: LucideIcons.layers,
              ayuda: 'Calendarios',
              onPressed: () => abrirCalendarios(context),
            ),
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
          child: Align(alignment: Alignment.centerLeft, child: selector),
        ),
      Expanded(child: AnimatedSwitcher(duration: duracion, switchInCurve: curva, child: cuerpo)),
    ]);
  }

  // ---------------- iPhone ----------------

  Widget _compacta() {
    final p = Paleta.de(context);
    Widget cuerpo;
    if (_buscando) {
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Barra(
          titulo: 'Buscar',
          acciones: [BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar búsqueda (Esc)', onPressed: _cerrar)],
        ),
        CampoBusqueda(
          controller: _busqueda,
          focusNode: _focoBusqueda,
          hint: 'Buscar eventos',
          onChanged: (_) => setState(() {}),
        ),
        Expanded(child: _Resultados(consulta: _busqueda.text, onAbrir: (f) => _irADia(f))),
      ]);
    } else {
      cuerpo = PilaDeslizable(
        niveles: [
          _nivelAnio(),
          if (_nivel >= 1) _nivelMes(),
          if (_nivel >= 2) _nivelDia(),
        ],
        onVolver: _subir,
      );
    }
    return PopScope(
      canPop: !_buscando && _nivel == 0,
      onPopInvokedWithResult: (hecho, _) {
        if (hecho) return;
        _buscando ? _cerrar() : _subir();
      },
      child: Scaffold(
        backgroundColor: p.fondo,
        body: Stack(children: [
          Positioned.fill(child: cuerpo),
          if (!_buscando)
            Positioned(
              left: Esp.x4,
              bottom: Esp.x4,
              child: Material(
                color: p.lateral,
                elevation: 4,
                shadowColor: Colors.black.withValues(alpha: 0.3),
                shape: StadiumBorder(side: BorderSide(color: p.linea)),
                child: InkWell(
                  key: const ValueKey('boton-hoy'),
                  customBorder: const StadiumBorder(),
                  onTap: _hoy,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x3),
                    child: Text('Hoy', style: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
          if (!_buscando)
            Positioned(
              right: Esp.x4,
              bottom: Esp.x4,
              child: Material(
                color: p.lateral,
                elevation: 4,
                shadowColor: Colors.black.withValues(alpha: 0.3),
                shape: StadiumBorder(side: BorderSide(color: p.linea)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Esp.x1),
                  child: BotonIcono(
                    key: const ValueKey('calendarios'),
                    icono: LucideIcons.layers,
                    ayuda: 'Calendarios',
                    color: p.texto,
                    onPressed: () => abrirCalendarios(context),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  List<Widget> _accionesComunes() => [
        BotonIcono(icono: LucideIcons.search, ayuda: 'Buscar (Ctrl+F)', onPressed: _buscar),
        BotonIcono(icono: LucideIcons.plus, ayuda: 'Nuevo evento (Ctrl+N)', onPressed: _crear),
      ];

  Widget _nivelAnio() => ColoredBox(
        color: Paleta.de(context).fondo,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Barra(titulo: 'Calendario', acciones: _accionesComunes()),
          Expanded(
            child: VistaAnio(
              key: ValueKey('anio-${_fecha.anio}-$_saltos'),
              anio: _fecha.anio,
              continua: true,
              onMes: (m) => setState(() {
                _mesVisible = m;
                _nivel = 1;
              }),
            ),
          ),
        ]),
      );

  Widget _nivelMes() {
    final p = Paleta.de(context);
    return ColoredBox(
      color: p.fondo,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Barra(
          volver: '${_mesVisible.anio}',
          onVolver: _subir,
          acciones: [
            _MenuOpciones<EstiloMes>(
              key: const ValueKey('estilo-mes'),
              ayuda: 'Estilo del mes',
              icono: _estiloMes.icono,
              valor: _estiloMes,
              opciones: [for (final e in EstiloMes.values) (e, e.nombre, e.icono)],
              onElegir: (e) => setState(() => _estiloMes = e),
            ),
            ..._accionesComunes(),
          ],
        ),
        Expanded(
          child: _estiloMes == EstiloMes.lista
              ? _Lateral(
                  fecha: _fecha,
                  cabecera: false,
                  onBuscar: _buscar,
                  onDia: (f) {
                    if (f == _fecha) {
                      _irADia(f);
                    } else {
                      setState(() => _ponerFecha(f));
                    }
                  },
                )
              : MesesContinuos(
                  key: ValueKey('meses-${_estiloMes.name}-$_saltos'),
                  mes: _mesVisible,
                  elegido: _fecha,
                  estilo: _estiloMes,
                  onDia: (f) => _irADia(f, vistaDia: false),
                ),
        ),
      ]),
    );
  }

  Widget _nivelDia() {
    final p = Paleta.de(context);
    final vista = _vistaDia;
    final paso = vista == VistaCal.varios ? 3 : 1;
    void moverDias(int n) => setState(() => _ponerFecha(_fecha.sumarDias(n)));

    Widget deslizable(Widget hijo) => GestureDetector(
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() > 250) moverDias(v < 0 ? paso : -paso);
          },
          child: hijo,
        );

    return ColoredBox(
      color: p.fondo,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Barra(
          volver: capitalizar(nombresMes[_fecha.mes - 1]),
          onVolver: _subir,
          acciones: [
            _MenuOpciones<VistaCal>(
              key: const ValueKey('vista-dia'),
              ayuda: 'Vista',
              icono: switch (vista) {
                VistaCal.varios => LucideIcons.columns3,
                VistaCal.lista => LucideIcons.list,
                _ => LucideIcons.rows3,
              },
              valor: vista,
              opciones: const [
                (VistaCal.dia, 'Un día', LucideIcons.rows3),
                (VistaCal.varios, 'Varios días', LucideIcons.columns3),
                (VistaCal.lista, 'Lista', LucideIcons.list),
              ],
              onElegir: (v) => setState(() => _vistaDia = v),
            ),
            ..._accionesComunes(),
          ],
        ),
        if (vista != VistaCal.lista)
          deslizable(_TiraSemana(
            fecha: _fecha,
            dias: paso,
            onDia: (f) => setState(() => _ponerFecha(f)),
            onSemana: (n) => moverDias(7 * n),
          )),
        if (vista == VistaCal.dia)
          Container(
            padding: const EdgeInsets.symmetric(vertical: Esp.x2),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
            child: Text(diaConAnio(_fecha),
                textAlign: TextAlign.center,
                style: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600)),
          ),
        Expanded(
          child: switch (vista) {
            VistaCal.lista => VistaLista(
                key: ValueKey('lista-${_fecha.iso}'),
                desde: _fecha,
                onDia: (f) => setState(() {
                  _ponerFecha(f);
                  _vistaDia = VistaCal.dia;
                }),
              ),
            VistaCal.varios => deslizable(VistaRejilla(
                key: ValueKey('varios-$_saltos'),
                dias: [for (var i = 0; i < 3; i++) _fecha.sumarDias(i)],
                onDia: (f) => setState(() {
                  _ponerFecha(f);
                  _vistaDia = VistaCal.dia;
                }),
              )),
            _ => deslizable(VistaRejilla(
                key: ValueKey('dia-$_saltos'),
                dias: [_fecha],
                cabecera: false,
                onDia: (f) => setState(() => _ponerFecha(f)),
              )),
          },
        ),
      ]),
    );
  }
}

/// Barra de arriba de cada nivel en el iPhone: "‹ Diciembre" para volver y acciones.
class _Barra extends StatelessWidget {
  const _Barra({this.volver, this.onVolver, this.titulo, this.acciones = const []});

  final String? volver;
  final VoidCallback? onVolver;
  final String? titulo;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 52,
        child: Row(children: [
          if (volver != null)
            Tooltip(
              message: 'Volver',
              child: TextButton.icon(
                key: const ValueKey('volver-nivel'),
                onPressed: onVolver,
                style: TextButton.styleFrom(padding: const EdgeInsets.only(left: Esp.x1, right: Esp.x3)),
                icon: Icon(LucideIcons.chevronLeft, size: 26, color: p.acento),
                label: Text(volver!,
                    style: Tipo.texto.copyWith(fontSize: 17, color: p.acento, fontWeight: FontWeight.w500)),
              ),
            )
          else
            const SizedBox(width: Esp.x4),
          Expanded(
            child: titulo == null
                ? const SizedBox.shrink()
                : Text(titulo!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tipo.seccion.copyWith(color: p.texto, fontWeight: FontWeight.w700)),
          ),
          ...acciones,
          const SizedBox(width: Esp.x1),
        ]),
      ),
    );
  }
}

/// Botón con un menú de opciones (con una marca en la elegida), como el de Calendario de Apple.
class _MenuOpciones<T> extends StatelessWidget {
  const _MenuOpciones({
    super.key,
    required this.ayuda,
    required this.icono,
    required this.valor,
    required this.opciones,
    required this.onElegir,
  });

  final String ayuda;
  final IconData icono;
  final T valor;
  final List<(T, String, IconData)> opciones;
  final ValueChanged<T> onElegir;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return PopupMenuButton<T>(
      tooltip: ayuda,
      icon: Icon(icono, size: 20, color: p.acento),
      initialValue: valor,
      onSelected: onElegir,
      itemBuilder: (context) => [
        for (final (v, nombre, ic) in opciones)
          PopupMenuItem<T>(
            value: v,
            child: Row(children: [
              SizedBox(
                width: 24,
                child: v == valor ? Icon(LucideIcons.check, size: 18, color: p.texto) : null,
              ),
              Icon(ic, size: 18, color: p.secundario),
              const SizedBox(width: Esp.x3),
              Text(nombre, style: Tipo.texto.copyWith(color: p.texto)),
            ]),
          ),
      ],
    );
  }
}

/// Tira de la semana (L M X J V S D) con el día elegido. Deslizar cambia de semana.
class _TiraSemana extends ConsumerWidget {
  const _TiraSemana({required this.fecha, required this.dias, required this.onDia, required this.onSemana});

  final Fecha fecha;

  /// Días que se ven a la vez (1 o 3): se marcan todos.
  final int dias;
  final ValueChanged<Fecha> onDia;
  final ValueChanged<int> onSemana;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final hoy = Tiempo.hoy();
    final lunes = fecha.lunes;
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final conAlgo = coloresPorDia(eventos, recs, const {}, p.acento, lunes, lunes.sumarDias(6)).keys.toSet();
    return Container(
      padding: const EdgeInsets.only(bottom: Esp.x2),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (context) {
              final f = lunes.sumarDias(i);
              final elegido = f == fecha;
              final enRango = f > fecha && f < fecha.sumarDias(dias);
              final esHoy = f == hoy;
              final finde = f.diaSemana >= 6;
              return InkWell(
                key: ValueKey('tira-${f.iso}'),
                onTap: () => onDia(f),
                customBorder: const CircleBorder(),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(iniciales[i],
                      style: Tipo.secundario.copyWith(
                          fontSize: 12, color: finde ? p.secundario : p.texto, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: elegido ? (esHoy ? rojo : p.texto) : (enRango ? p.secundario.withValues(alpha: 0.25) : null),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${f.dia}',
                      style: Tipo.texto.copyWith(
                        fontSize: 19,
                        fontWeight: elegido || esHoy ? FontWeight.w700 : FontWeight.w400,
                        color: elegido ? (esHoy ? Colors.white : p.fondo) : (esHoy ? rojo : (finde ? p.secundario : p.texto)),
                      ),
                    ),
                  ),
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.only(top: 3),
                    decoration: BoxDecoration(
                        color: conAlgo.contains(f) && !elegido ? p.secundario : Colors.transparent, shape: BoxShape.circle),
                  ),
                ]),
              );
            }),
          ),
      ]),
    );
  }
}

/// Barra lateral: mes pequeño para navegar y agenda del día elegido.
class _Lateral extends ConsumerStatefulWidget {
  const _Lateral({required this.fecha, required this.onDia, required this.onBuscar, this.cabecera = true});

  final Fecha fecha;
  final bool cabecera;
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
          if (widget.cabecera)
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
              onTap: () => abrirOcurrencia(context, ref, o),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: tactil),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x1),
                  child: Row(children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: colorEvento(o.evento), shape: BoxShape.circle)),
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
    final fondo = esHoy ? rojo : (elegido ? p.seleccion : null);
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
