import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';

import 'editor.dart';
import 'exportar.dart';
import 'markdown.dart';


typedef FiltroNotas = ({String? carpeta, bool papelera, String busqueda});

final notasProvider = StreamProvider.family<List<Note>, FiltroNotas>((ref, f) =>
    ref.watch(notasRepoProvider).notas(carpeta: f.carpeta, papelera: f.papelera, busqueda: f.busqueda));

final contadoresProvider = StreamProvider((ref) => ref.watch(notasRepoProvider).contadores());

/// Nota que otra sección (Hoy) pide abrir.
final notaPedidaProvider = StateProvider<String?>((ref) => null);

class InicioNotas extends ConsumerStatefulWidget {
  const InicioNotas({super.key, this.empezarEnTodas = false});

  /// App Notas separada: en el iPhone abre ya en «Todas las notas»; deslizando desde el
  /// borde izquierdo se vuelve a las carpetas.
  final bool empezarEnTodas;

  @override
  ConsumerState<InicioNotas> createState() => _InicioNotasState();
}

class _InicioNotasState extends ConsumerState<InicioNotas> {
  String? _carpeta; // null = todas
  bool _papelera = false;
  String? _nota;
  bool _verContenido = false;
  final _busqueda = TextEditingController();
  final _focoBusqueda = FocusNode();

  @override
  void initState() {
    super.initState();
    _verContenido = widget.empezarEnTodas;
  }

  @override
  void dispose() {
    _busqueda.dispose();
    _focoBusqueda.dispose();
    super.dispose();
  }

  bool get _compacta => disposicionDe(MediaQuery.sizeOf(context).width) == Disposicion.compacta;

  void _elegirCarpeta(String? id, {bool papelera = false}) => setState(() {
        _carpeta = id;
        _papelera = papelera;
        _verContenido = true;
        if (_compacta) _nota = null;
      });

  Future<void> _crear() async {
    if (_papelera) setState(() => _papelera = false);
    final id = await ref.read(notasRepoProvider).crearNota(carpeta: _carpeta);
    setState(() {
      _nota = id;
      _verContenido = true;
    });
  }

  void _buscar() {
    setState(() {
      _verContenido = true;
      if (_compacta) _nota = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focoBusqueda.requestFocus());
  }

  void _cerrar() {
    if (_busqueda.text.isNotEmpty) {
      setState(_busqueda.clear);
    } else if (_compacta && _nota != null) {
      setState(() => _nota = null);
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  void _volver() => setState(() {
        if (_compacta && _nota != null) {
          _nota = null;
        } else {
          _verContenido = false;
        }
      });

  Future<void> _nuevaCarpeta() async {
    final n = await pedirTexto(context, titulo: 'Nueva carpeta', hint: 'Nombre', aceptar: 'Crear');
    if (n == null) return;
    final id = await ref.read(notasRepoProvider).crearCarpeta(n);
    _elegirCarpeta(id);
  }

  Future<void> _menuCarpeta(Folder f, Offset pos) async {
    final repo = ref.read(notasRepoProvider);
    final v = await menuEn<String>(context, pos, [
      opcionMenu('renombrar', LucideIcons.pencil, 'Renombrar'),
      opcionMenu('borrar', LucideIcons.trash2, 'Eliminar carpeta', peligro: true),
    ]);
    if (!mounted) return;
    if (v == 'renombrar') {
      final n = await pedirTexto(context, titulo: 'Renombrar carpeta', inicial: f.name);
      if (n != null) await repo.renombrarCarpeta(f.id, n);
    } else if (v == 'borrar') {
      final ok = await confirmar(context,
          titulo: 'Eliminar "${f.name}"', mensaje: 'Sus notas irán a la papelera (se pueden recuperar durante 30 días).');
      if (ok) {
        await repo.borrarCarpeta(f.id);
        if (_carpeta == f.id) setState(() => _carpeta = null);
      }
    }
  }

  Future<void> _exportar(Note n, [Rect? origen]) async {
    final m = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await exportarNota(n, origen: origen);
      if (r != null) m?.showSnackBar(SnackBar(content: Text(r)));
    } catch (e) {
      m?.showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
    }
  }

  Future<void> _mover(Note n) async {
    final carpetas = ref.read(carpetasProvider).value ?? const <Folder>[];
    final elegida = await showDialog<(String?,)>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Mover a'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(context, (null,)), child: const Text('Sin carpeta')),
          for (final f in carpetas)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, (f.id,)), child: Text(f.name)),
        ],
      ),
    );
    if (elegida != null) await ref.read(notasRepoProvider).mover(n.id, elegida.$1);
  }

  Future<void> _aPapelera(Note n) async {
    await ref.read(notasRepoProvider).aPapelera(n.id);
    if (_nota == n.id) setState(() => _nota = null);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Nota movida a la papelera'),
        persist: false, // con un botón, Flutter lo dejaría puesto para siempre
        action: SnackBarAction(label: 'Deshacer', onPressed: () => ref.read(notasRepoProvider).restaurar(n.id)),
      ));
  }

  Future<void> _menuNota(Note n, Offset pos) async {
    final repo = ref.read(notasRepoProvider);
    final v = await menuEn<String>(context, pos, [
      if (!_papelera) ...[
        opcionMenu('fijar', n.pinned ? LucideIcons.pinOff : LucideIcons.pin, n.pinned ? 'No fijar' : 'Fijar'),
        opcionMenu('mover', LucideIcons.folderInput, 'Mover a carpeta'),
        opcionMenu('exportar', LucideIcons.download, 'Exportar a .md'),
        opcionMenu('borrar', LucideIcons.trash2, 'Eliminar', peligro: true),
      ] else ...[
        opcionMenu('restaurar', LucideIcons.rotateCcw, 'Recuperar'),
        opcionMenu('definitivo', LucideIcons.trash2, 'Eliminar definitivamente', peligro: true),
      ],
    ]);
    if (!mounted) return;
    switch (v) {
      case 'fijar':
        await repo.fijar(n.id, !n.pinned);
      case 'mover':
        await _mover(n);
      case 'exportar':
        await _exportar(n, pos & const Size(1, 1));
      case 'borrar':
        await _aPapelera(n);
      case 'restaurar':
        await repo.restaurar(n.id);
      case 'definitivo':
        final ok = await confirmar(context, titulo: 'Eliminar definitivamente', mensaje: 'No se podrá recuperar.');
        if (ok) {
          await repo.borrarDefinitivo(n.id);
          if (_nota == n.id) setState(() => _nota = null);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notaPedidaProvider, (_, id) {
      if (id == null) return;
      setState(() {
        _carpeta = null;
        _papelera = false;
        _busqueda.clear();
        _nota = id;
        _verContenido = true;
      });
      Future.microtask(() => ref.read(notaPedidaProvider.notifier).state = null);
    });
    final carpetas = ref.watch(carpetasProvider).value ?? const <Folder>[];
    if (_carpeta != null && !carpetas.any((f) => f.id == _carpeta) && ref.watch(carpetasProvider).hasValue) {
      _carpeta = null;
    }
    final d = disposicionDe(MediaQuery.sizeOf(context).width);
    return Atajos(
      onCrear: _crear,
      onBuscar: _buscar,
      onCerrar: _cerrar,
      child: MarcoAdaptable(
        contenidoActivo: _verContenido,
        onVolver: _volver,
        lateral: _lateral(carpetas),
        contenido: d == Disposicion.compacta
            ? PilaDeslizable(
                niveles: [_lista(carpetas), if (_nota != null) _editor()],
                onVolver: () => setState(() => _nota = null),
              )
            : Row(children: [
                SizedBox(width: d == Disposicion.amplia ? 340 : 280, child: _lista(carpetas)),
                VerticalDivider(width: 1, color: Paleta.de(context).linea),
                Expanded(
                  // El editor no muestra el botón de lateral (ya lo tiene la lista).
                  child: EstadoMarco(
                    disposicion: Disposicion.amplia,
                    lateralVisible: true,
                    alternarLateral: () {},
                    volver: null,
                    child: _nota != null
                        ? _editor()
                        : const Column(children: [
                            BarraContenido(titulo: ''),
                            Expanded(
                              child: Vacio(
                                icono: LucideIcons.notebookPen,
                                texto: 'Elige una nota o crea una nueva',
                                detalle: 'Ctrl+N nueva · Ctrl+F buscar',
                              ),
                            ),
                          ]),
                  ),
                ),
              ]),
      ),
    );
  }

  Widget _lateral(List<Folder> carpetas) {
    final cont = ref.watch(contadoresProvider).value ?? const <String?, int>{};
    final compacta = _compacta;
    return Column(children: [
      Expanded(
        child: ListView(padding: EdgeInsets.zero, children: [
          CabeceraLateral(titulo: 'Notas', acciones: [
            BotonIcono(icono: LucideIcons.folderPlus, ayuda: 'Nueva carpeta', onPressed: _nuevaCarpeta),
          ]),
          FilaLateral(
            titulo: 'Buscar',
            icono: LucideIcons.search,
            colorIcono: Paleta.de(context).secundario,
            onTap: _buscar,
          ),
          FilaLateral(
            titulo: 'Todas las notas',
            icono: LucideIcons.notebook,
            contador: cont['__todas'],
            seleccionada: !compacta && _carpeta == null && !_papelera,
            onTap: () => _elegirCarpeta(null),
          ),
          const TituloSeccion('Carpetas'),
          for (final f in carpetas)
            FilaLateral(
              titulo: f.name,
              icono: LucideIcons.folder,
              contador: cont[f.id] ?? 0,
              seleccionada: !compacta && _carpeta == f.id && !_papelera,
              onTap: () => _elegirCarpeta(f.id),
              onSecondaryTap: (pos) => _menuCarpeta(f, pos),
            ),
          FilaLateral(titulo: 'Nueva carpeta', icono: LucideIcons.plus, onTap: _nuevaCarpeta),
          const SizedBox(height: Esp.x3),
          FilaLateral(
            titulo: 'Papelera',
            icono: LucideIcons.trash2,
            colorIcono: Paleta.de(context).secundario,
            contador: cont['__papelera'],
            seleccionada: !compacta && _papelera,
            onTap: () => _elegirCarpeta(null, papelera: true),
          ),
          const SizedBox(height: Esp.x4),
        ]),
      ),
      const PieSesion(),
    ]);
  }

  Widget _lista(List<Folder> carpetas) {
    final p = Paleta.de(context);
    final filtro = (carpeta: _papelera ? null : _carpeta, papelera: _papelera, busqueda: _busqueda.text);
    final notas = ref.watch(notasProvider(filtro)).value ?? const <Note>[];
    final titulo = _papelera
        ? 'Papelera'
        : (_carpeta == null ? 'Todas las notas' : carpetas.where((f) => f.id == _carpeta).firstOrNull?.name ?? 'Notas');
    final nombreCarpeta = {for (final f in carpetas) f.id: f.name};
    final fijadas = _papelera ? const <Note>[] : notas.where((n) => n.pinned).toList();
    final resto = _papelera ? notas : notas.where((n) => !n.pinned).toList();

    final repo = ref.read(notasRepoProvider);
    Widget fila(Note n) => Deslizable(
          key: ValueKey(n.id),
          inicio: [
            if (_papelera)
              AccionDeslizar(
                  icono: LucideIcons.rotateCcw,
                  etiqueta: 'Recuperar',
                  color: p.acento,
                  quitaFila: true,
                  alPulsar: () => repo.restaurar(n.id))
            else
              AccionDeslizar(
                  icono: n.pinned ? LucideIcons.pinOff : LucideIcons.pin,
                  etiqueta: n.pinned ? 'No fijar' : 'Fijar',
                  color: p.acento,
                  alPulsar: () => repo.fijar(n.id, !n.pinned)),
          ],
          fin: [
            if (_papelera)
              AccionDeslizar(
                icono: LucideIcons.trash2,
                etiqueta: 'Eliminar',
                color: rojo,
                quitaFila: true,
                alPulsar: () async {
                  final ok = await confirmar(context, titulo: 'Eliminar definitivamente', mensaje: 'No se podrá recuperar.');
                  if (!ok) return false;
                  await repo.borrarDefinitivo(n.id);
                  if (mounted && _nota == n.id) setState(() => _nota = null);
                  return true;
                },
              )
            else ...[
              AccionDeslizar(
                  icono: LucideIcons.trash2, etiqueta: 'Eliminar', color: rojo, quitaFila: true, alPulsar: () => _aPapelera(n)),
              AccionDeslizar(icono: LucideIcons.folderInput, etiqueta: 'Mover', color: grisAccion, alPulsar: () => _mover(n)),
            ],
          ],
          child: _FilaNota(
          nota: n,
          elegida: n.id == _nota,
          carpeta: _carpeta == null && !_papelera ? nombreCarpeta[n.folderId] : null,
          papelera: _papelera,
          onTap: () => setState(() => _nota = n.id),
          onMenu: (pos) => _menuNota(n, pos),
        ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BarraContenido(
        titulo: titulo,
        acciones: [
          if (_papelera && notas.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await confirmar(context,
                    titulo: 'Vaciar la papelera', mensaje: 'Se eliminarán definitivamente ${notas.length} notas.');
                if (ok) {
                  await ref.read(notasRepoProvider).vaciarPapelera();
                  setState(() => _nota = null);
                }
              },
              child: const Text('Vaciar'),
            ),
          if (!_papelera) BotonIcono(icono: LucideIcons.squarePen, ayuda: 'Nueva nota (Ctrl+N)', onPressed: _crear),
        ],
      ),
      CampoBusqueda(
        controller: _busqueda,
        focusNode: _focoBusqueda,
        hint: 'Buscar en título y texto',
        onChanged: (_) => setState(() {}),
      ),
      if (_papelera)
        Padding(
          padding: const EdgeInsets.fromLTRB(Esp.x4, Esp.x1, Esp.x4, Esp.x2),
          child: Text('Las notas se eliminan definitivamente a los ${RepoNotas.diasPapelera} días.',
              style: Tipo.secundario.copyWith(color: p.secundario)),
        ),
      Expanded(
        child: notas.isEmpty
            ? Vacio(
                icono: _busqueda.text.isNotEmpty ? LucideIcons.search : (_papelera ? LucideIcons.trash2 : LucideIcons.notebookPen),
                texto: _busqueda.text.isNotEmpty
                    ? 'Sin resultados'
                    : (_papelera ? 'La papelera está vacía' : 'No hay notas'),
              )
            : ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + Esp.x4), children: [
                if (fijadas.isNotEmpty) ...[
                  const TituloSeccion('Fijadas'),
                  ...fijadas.map(fila),
                  if (resto.isNotEmpty) const TituloSeccion('Notas'),
                ],
                ...resto.map(fila),
              ]),
      ),
    ]);
  }

  Widget _editor() {
    final id = _nota!;
    final notaActual = ref.watch(notasRepoProvider).nota(id);
    return StreamBuilder<Note?>(
      // Con clave: al cambiar de nota no se usan ni un momento los datos de la anterior.
      key: ValueKey('nota-$id'),
      stream: notaActual,
      builder: (context, snap) {
        final n = snap.data;
        if (n == null) return const SizedBox.shrink();
        final enPapelera = n.trashedAt != null;
        final p = Paleta.de(context);
        return EditorNota(
          key: ValueKey('$id-$enPapelera'),
          id: id,
          enPapelera: enPapelera,
          onNueva: _crear,
          onAbrirNota: (otra) => setState(() => _nota = otra),
          acciones: enPapelera
                  ? [
                      TextButton.icon(
                        icon: const Icon(LucideIcons.rotateCcw, size: 18),
                        label: const Text('Recuperar'),
                        onPressed: () => ref.read(notasRepoProvider).restaurar(id),
                      ),
                    ]
                  : [
                      BotonIcono(
                        icono: n.pinned ? LucideIcons.pinOff : LucideIcons.pin,
                        ayuda: n.pinned ? 'No fijar' : 'Fijar',
                        onPressed: () => ref.read(notasRepoProvider).fijar(id, !n.pinned),
                      ),
                      Builder(
                        builder: (context) => BotonIcono(
                          icono: LucideIcons.download,
                          ayuda: 'Exportar a .md',
                          onPressed: () async {
                            final box = context.findRenderObject() as RenderBox?;
                            final origen = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                            final actual = await ref.read(notasRepoProvider).nota(id).first;
                            if (actual != null) await _exportar(actual, origen);
                          },
                        ),
                      ),
                      BotonIcono(
                        icono: LucideIcons.folderInput,
                        ayuda: 'Mover a carpeta',
                        onPressed: () => _mover(n),
                      ),
                      BotonIcono(
                        icono: LucideIcons.trash2,
                        ayuda: 'Eliminar',
                        color: p.secundario,
                        onPressed: () => _aPapelera(n),
                      ),
                    ],
        );
      },
    );
  }
}

class _FilaNota extends StatelessWidget {
  const _FilaNota({
    required this.nota,
    required this.elegida,
    required this.carpeta,
    required this.papelera,
    required this.onTap,
    required this.onMenu,
  });

  final Note nota;
  final bool elegida;
  final String? carpeta;
  final bool papelera;
  final VoidCallback onTap;
  final void Function(Offset) onMenu;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final f = Fecha.deInstante(nota.updatedAt);
    final cuando = f == Tiempo.hoy() ? horaTexto(nota.updatedAt) : fechaCorta(f);
    final previa = vistaPrevia(nota.content);
    String? aviso;
    if (papelera && nota.trashedAt != null) {
      final quedan = RepoNotas.diasPapelera - Tiempo.ahoraUtc().difference(nota.trashedAt!).inDays;
      aviso = quedan <= 1 ? 'Se elimina mañana' : 'Se elimina en $quedan días';
    }
    final fila = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: 1),
      child: Material(
        color: elegida ? p.seleccion : Colors.transparent,
        borderRadius: BorderRadius.circular(radio),
        child: InkWell(
          borderRadius: BorderRadius.circular(radio),
          onTap: onTap,
          onSecondaryTapUp: (d) => onMenu(d.globalPosition),
          onLongPress: () {
            final box = context.findRenderObject() as RenderBox?;
            onMenu(box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero)));
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2 + 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (nota.pinned && !papelera) ...[
                  Icon(LucideIcons.pin, size: 14, color: p.acento),
                  const SizedBox(width: Esp.x1),
                ],
                Expanded(
                  child: Text(
                    nota.title.isEmpty ? 'Nota sin título' : nota.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tipo.texto.copyWith(
                        color: nota.title.isEmpty ? p.secundario : p.texto, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: cuando, style: TextStyle(color: p.texto.withValues(alpha: 0.75))),
                  TextSpan(text: '  ${previa.isEmpty ? 'Sin texto' : previa}'),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Tipo.secundario.copyWith(color: p.secundario),
              ),
              if (carpeta != null || aviso != null) ...[
                const SizedBox(height: 2),
                Row(children: [
                  Icon(aviso != null ? LucideIcons.trash2 : LucideIcons.folder, size: 12, color: p.secundario),
                  const SizedBox(width: Esp.x1),
                  Text(aviso ?? carpeta!, style: Tipo.secundario.copyWith(color: p.secundario)),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
    // Línea fina entre notas (como en Recordatorios); no se ve bajo la elegida.
    return Column(mainAxisSize: MainAxisSize.min, children: [
      fila,
      Padding(
        padding: const EdgeInsets.only(left: Esp.x5, right: Esp.x2),
        child: Divider(height: 1, thickness: 1, color: elegida ? Colors.transparent : p.linea.withValues(alpha: 0.7)),
      ),
    ]);
  }
}
