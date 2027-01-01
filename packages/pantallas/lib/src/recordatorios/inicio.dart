import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../papelera.dart';
import 'comun.dart';
import 'editor.dart';
import 'fila.dart';

class InicioRecordatorios extends ConsumerStatefulWidget {
  const InicioRecordatorios({super.key, this.empezarEnTodos = false});

  /// App Recordatorios separada: abre en «Todos» (en el iPhone, ya dentro de la lista;
  /// deslizando desde el borde izquierdo se vuelve a las listas).
  final bool empezarEnTodos;

  @override
  ConsumerState<InicioRecordatorios> createState() => _InicioRecordatoriosState();
}

class _InicioRecordatoriosState extends ConsumerState<InicioRecordatorios> {
  VistaRecordatorios _vista = VistaRecordatorios.hoy;
  String? _lista;
  bool _verContenido = false;
  bool _buscando = false;

  @override
  void initState() {
    super.initState();
    if (widget.empezarEnTodos) {
      _vista = VistaRecordatorios.todos;
      _verContenido = true;
    }
  }

  final _alta = TextEditingController();
  final _focoAlta = FocusNode();
  final _busqueda = TextEditingController();
  final _focoBusqueda = FocusNode();

  @override
  void dispose() {
    _alta.dispose();
    _focoAlta.dispose();
    _busqueda.dispose();
    _focoBusqueda.dispose();
    super.dispose();
  }

  void _elegirVista(VistaRecordatorios v) => setState(() {
        _vista = v;
        _lista = null;
        _verContenido = true;
      });

  void _elegirLista(String id) => setState(() {
        _lista = id;
        _verContenido = true;
      });

  void _crear() {
    setState(() {
      _verContenido = true;
      if (_vista == VistaRecordatorios.completados && _lista == null) _vista = VistaRecordatorios.todos;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focoAlta.requestFocus());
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

  Future<void> _nuevaLista() async {
    final r = await pedirLista(context);
    if (r == null) return;
    final id = await ref.read(recordatoriosRepoProvider).crearLista(r.$1, r.$2);
    _elegirLista(id);
  }

  Future<void> _menuLista(ReminderList l, Offset pos) async {
    final repo = ref.read(recordatoriosRepoProvider);
    final v = await menuEn<String>(context, pos, [
      opcionMenu('editar', LucideIcons.pencil, 'Editar lista'),
      opcionMenu('borrar', LucideIcons.trash2, 'Eliminar lista', peligro: true),
    ]);
    if (!mounted) return;
    if (v == 'editar') {
      final r = await pedirLista(context, nombre: l.name, color: l.color, nueva: false);
      if (r != null) await repo.editarLista(l.id, r.$1, r.$2);
    } else if (v == 'borrar') {
      final ok = await confirmar(context,
          titulo: 'Eliminar "${l.name}"', mensaje: 'También se eliminarán todos sus recordatorios.');
      if (ok) {
        await repo.borrarLista(l.id);
        if (_lista == l.id) setState(() => _lista = null);
      }
    }
  }

  Future<void> _enviarAlta() async {
    final texto = _alta.text.trim();
    if (texto.isEmpty) return;
    final a = interpretarAltaRapida(texto);
    var fecha = a.fecha;
    // En Hoy y Programados, lo que se crea sin fecha es para hoy (si no, desaparecería de la vista).
    if (fecha == null && _lista == null &&
        (_vista == VistaRecordatorios.hoy || _vista == VistaRecordatorios.programados)) {
      fecha = Tiempo.hoy();
    }
    var lista = _lista;
    if (lista == null) {
      final listas = ref.read(listasProvider).value ?? const [];
      if (listas.isNotEmpty) lista = listas.first.id;
    }
    await ref.read(recordatoriosRepoProvider).crear(
          titulo: a.titulo,
          lista: lista,
          fecha: fecha,
          hora: a.hora,
          minuto: a.minuto,
          repeticion: a.repeticion,
          prioridad: a.prioridad,
        );
    _alta.clear();
    _focoAlta.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final todos = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final ahora = ref.watch(relojProvider).value;
    // Si la lista elegida desaparece (borrada en otro dispositivo), se vuelve a Hoy.
    if (_lista != null && !listas.any((l) => l.id == _lista)) _lista = null;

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
        lateral: _lateral(listas, todos, ahora),
        contenido: _contenido(listas, todos, ahora),
      ),
    );
  }

  Widget _lateral(List<ReminderList> listas, List<Reminder> todos, DateTime? ahora) {
    final p = Paleta.de(context);
    final compacta = disposicionDe(MediaQuery.sizeOf(context).width) == Disposicion.compacta;
    int cuenta(VistaRecordatorios v) => RepoRecordatorios.filtrar(todos, v, ahora: ahora).length;
    return Column(children: [
      Expanded(
        child: ListView(padding: EdgeInsets.zero, children: [
          CabeceraLateral(titulo: 'Recordatorios', acciones: [
            BotonIcono(icono: LucideIcons.listPlus, ayuda: 'Nueva lista', onPressed: _nuevaLista),
          ]),
          FilaLateral(titulo: 'Buscar', icono: LucideIcons.search, colorIcono: p.secundario, onTap: _buscar),
          for (final v in VistaRecordatorios.values)
            FilaLateral(
              titulo: v.nombre,
              icono: v.icono,
              contador: v == VistaRecordatorios.completados ? null : cuenta(v),
              seleccionada: !compacta && _lista == null && _vista == v,
              onTap: () => _elegirVista(v),
            ),
          const TituloSeccion('Mis listas'),
          if (listas.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Esp.x5, vertical: Esp.x2),
              child: Text('Crea una lista con el botón +.', style: Tipo.secundario.copyWith(color: p.secundario)),
            ),
          for (final l in listas)
            FilaLateral(
              titulo: l.name,
              icono: LucideIcons.list,
              colorIcono: colorElegible(l.color),
              contador: todos.where((r) => r.listId == l.id && r.parentId == null && !r.completado).length,
              seleccionada: !compacta && _lista == l.id,
              onTap: () => _elegirLista(l.id),
              onSecondaryTap: (pos) => _menuLista(l, pos),
            ),
          if (listas.isNotEmpty)
            FilaLateral(titulo: 'Nueva lista', icono: LucideIcons.plus, onTap: _nuevaLista),
          const SizedBox(height: Esp.x2),
          FilaLateral(
            titulo: 'Eliminados recientemente',
            icono: LucideIcons.trash2,
            colorIcono: p.secundario,
            onTap: () => abrirEliminados(context),
          ),
          const SizedBox(height: Esp.x4),
        ]),
      ),
      const PieSesion(),
    ]);
  }

  Widget _contenido(List<ReminderList> listas, List<Reminder> todos, DateTime? ahora) {
    final p = Paleta.de(context);
    final porId = {for (final l in listas) l.id: l};
    final lista = _lista == null ? null : porId[_lista];
    final q = _busqueda.text.trim().toLowerCase();
    final buscandoTexto = _buscando && q.isNotEmpty;

    List<Reminder> visibles;
    String titulo;
    Color colorTitulo;
    if (buscandoTexto) {
      visibles = todos
          .where((r) => r.parentId == null && (r.title.toLowerCase().contains(q) || r.notes.toLowerCase().contains(q)))
          .toList()
        ..sort(RepoRecordatorios.porFecha);
      titulo = 'Resultados';
      colorTitulo = p.texto;
    } else if (lista != null) {
      visibles = RepoRecordatorios.filtrar(todos, _vista, lista: lista.id, ahora: ahora);
      titulo = lista.name;
      colorTitulo = p.texto;
    } else {
      visibles = RepoRecordatorios.filtrar(todos, _vista, ahora: ahora);
      titulo = _vista.nombre;
      colorTitulo = p.acento;
    }

    final hijosDe = <String, List<Reminder>>{};
    for (final r in todos) {
      if (r.parentId != null) (hijosDe[r.parentId!] ??= []).add(r);
    }
    final mostrarLista = lista == null;
    final agrupar = !buscandoTexto && lista == null && _vista == VistaRecordatorios.programados;
    final puedeCrear = !(lista == null && _vista == VistaRecordatorios.completados && !buscandoTexto);

    final filas = <Widget>[];
    Fecha? grupo;
    for (final r in visibles) {
      if (agrupar && r.fecha != grupo) {
        grupo = r.fecha;
        filas.add(TituloSeccion(fechaCorta(grupo!)));
      }
      filas.add(FilaRecordatorio(
        key: ValueKey(r.id),
        r: r,
        hijos: hijosDe[r.id] ?? const [],
        lista: r.listId == null ? null : porId[r.listId],
        mostrarLista: mostrarLista,
        onAbrir: () => abrirEditor(context, ref, r.id),
      ));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BarraContenido(
        titulo: '',
        acciones: [
          BotonIcono(
            icono: _buscando ? LucideIcons.x : LucideIcons.search,
            ayuda: _buscando ? 'Cerrar búsqueda (Esc)' : 'Buscar (Ctrl+F)',
            onPressed: _buscando ? _cerrar : _buscar,
          ),
          if (puedeCrear) BotonIcono(icono: LucideIcons.plus, ayuda: 'Nuevo recordatorio (Ctrl+N)', onPressed: _crear),
        ],
      ),
      AnimatedSize(
        duration: duracion,
        curve: curva,
        child: _buscando
            ? CampoBusqueda(
                controller: _busqueda,
                focusNode: _focoBusqueda,
                hint: 'Buscar recordatorios',
                onChanged: (_) => setState(() {}),
              )
            : const SizedBox(width: double.infinity),
      ),
      Expanded(
        child: ListView(
          padding: EdgeInsets.only(bottom: Esp.x8 + MediaQuery.paddingOf(context).bottom),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Esp.x5, Esp.x4, Esp.x5, Esp.x2),
              child: Row(children: [
                Expanded(child: Text(titulo, style: Tipo.titulo.copyWith(color: colorTitulo))),
                if (!buscandoTexto)
                  Text('${visibles.length}', style: Tipo.titulo.copyWith(color: p.secundario)),
              ]),
            ),
            if (puedeCrear && !buscandoTexto) _CampoAlta(controller: _alta, focusNode: _focoAlta, onEnviar: _enviarAlta),
            if (visibles.isEmpty)
              SizedBox(
                height: 240,
                child: Vacio(
                  icono: buscandoTexto ? LucideIcons.search : (lista == null ? _vista.icono : LucideIcons.list),
                  texto: buscandoTexto
                      ? 'Sin resultados para "${_busqueda.text.trim()}"'
                      : (lista == null ? _vista.vacio : 'No hay recordatorios pendientes'),
                  detalle: puedeCrear && !buscandoTexto ? 'Escribe arriba, por ejemplo: comprar pan mañana 18:00' : null,
                ),
              ),
            ...filas,
          ],
        ),
      ),
    ]);
  }
}

/// Alta rápida: entiende "comprar pan mañana 18:00", "cada lunes", "!!"...
class _CampoAlta extends StatelessWidget {
  const _CampoAlta({required this.controller, required this.focusNode, required this.onEnviar});

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onEnviar;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Esp.x4, 0, Esp.x4, Esp.x2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onEnviar(),
          style: Tipo.texto.copyWith(color: p.texto),
          decoration: InputDecoration(
            hintText: 'Nuevo recordatorio',
            prefixIcon: Icon(LucideIcons.plus, size: 18, color: p.acento),
            suffixIcon: ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, v, _) => v.text.trim().isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      icon: Icon(LucideIcons.cornerDownLeft, size: 18, color: p.acento),
                      tooltip: 'Añadir',
                      onPressed: onEnviar,
                    ),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, v, _) {
            final t = v.text.trim();
            if (t.isEmpty) return const SizedBox.shrink();
            final a = interpretarAltaRapida(t);
            final partes = <String>[
              if (a.fecha != null) a.hora != null ? '${fechaCorta(a.fecha!)}, ${dosDigitos(a.hora!)}:${dosDigitos(a.minuto ?? 0)}' : fechaCorta(a.fecha!),
              if (a.repeticion != Repeticion.ninguna) a.repeticion.texto,
              if (a.prioridad > 0) 'Prioridad ${nombresPrioridad[a.prioridad].toLowerCase()}',
            ];
            if (partes.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: Esp.x1, left: Esp.x3),
              child: Text('"${a.titulo}" · ${partes.join(' · ')}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.secundario)),
            );
          },
        ),
      ]),
    );
  }
}
