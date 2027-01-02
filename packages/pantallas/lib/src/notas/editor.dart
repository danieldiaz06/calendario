import 'dart:async';

import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'controlador.dart';
import 'documento.dart';
import 'imagenes.dart';
import 'imagenes_web.dart';
import 'markdown.dart';

const _retrasoGuardado = Duration(milliseconds: 600);

/// Editor de una nota como en Apple Notas: se escribe con formato (sin ver Markdown),
/// con el panel «Formato» (Aa), listas de tareas, deshacer y guardado automático.
/// Por dentro la nota se guarda en Markdown.
class EditorNota extends ConsumerStatefulWidget {
  const EditorNota({
    super.key,
    required this.id,
    required this.onAbrirNota,
    required this.acciones,
    this.enPapelera = false,
    this.onNueva,
  });

  final String id;
  final ValueChanged<String> onAbrirNota;

  /// Botones de la barra superior (fijar, exportar, borrar...), los pone la pantalla.
  final List<Widget> acciones;
  final bool enPapelera;

  /// Crear otra nota (botón de abajo a la derecha en el iPhone).
  final VoidCallback? onNueva;

  @override
  ConsumerState<EditorNota> createState() => EditorNotaState();
}

enum _TipoMenu { bloques, enlaces }

class EditorNotaState extends ConsumerState<EditorNota> {
  late final RepoNotas _repo;
  final _titulo = TextEditingController();
  final _cuerpo = ControladorNota();
  final _focoTitulo = FocusNode();
  final _focoCuerpo = FocusNode();
  StreamSubscription<Note?>? _sub;
  Timer? _temporizador;
  bool _cargada = false;
  String _guardadoTitulo = '';
  String _guardadoCuerpo = '';
  String _ultimoTexto = '';

  /// Lo último que se ha guardado desde aquí: si la base de datos lo devuelve tarde (eco del propio
  /// guardado, ya con más texto escrito encima) no se vuelve a cargar.
  final _propios = <(String, String)>[];
  bool _ajustando = false;
  DateTime? _editada;

  /// Escrituras en la base de datos sin terminar: lo que llegue mientras tanto es anterior.
  int _guardando = 0;

  /// Panel «Formato» abierto (en lugar del teclado).
  bool _formato = false;

  /// Fila de colores de la letra abierta.
  bool _colores = false;

  /// En el móvil el panel «Formato» ocupa el sitio del teclado; en el ordenador se puede
  /// seguir escribiendo con él abierto.
  bool get _tecladoEnPantalla =>
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

  // Menú "/" o sugerencias "[[".
  _TipoMenu? _menu;
  int _inicioMenu = 0;
  String _consulta = '';
  int _elegida = 0;
  List<OpcionBloque> _opciones = const [];
  List<Note> _sugerencias = const [];
  int? _menuDescartadoEn;

  ControladorNota get controlador => _cuerpo;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(notasRepoProvider);
    _cuerpo.editable = !widget.enPapelera;
    _cuerpo.addListener(_alCambiarCuerpo);
    _titulo.addListener(_programarGuardado);
    _focoCuerpo.addListener(_alCambiarFoco);
    _focoTitulo.addListener(_alCambiarFoco);
    _sub = _repo.nota(widget.id).listen(_alLlegarNota);
  }

  void _alCambiarFoco() {
    if (_tecladoEnPantalla && (_focoCuerpo.hasFocus || _focoTitulo.hasFocus)) _formato = false;
    if (mounted) setState(() {});
  }

  void _alLlegarNota(Note? n) {
    if (n == null || !mounted) return;
    _editada = n.updatedAt;
    if (!_cargada) {
      _cargada = true;
      _ponerTexto(n);
      setState(() {});
      if (n.title.isEmpty && n.content.isEmpty && !widget.enPapelera) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _focoTitulo.requestFocus());
      }
      return;
    }
    // Cambio llegado por sincronización: se aplica si no hay nada pendiente de guardar aquí
    // y no es una versión que salió de este editor.
    if (_propios.contains((n.title, n.content))) {
      setState(() {});
      return;
    }
    final pendiente = (_temporizador?.isActive ?? false) || _guardando > 0;
    final cambiado = n.title != _guardadoTitulo || n.content != _guardadoCuerpo;
    if (cambiado && !pendiente && _titulo.text.trim() == _guardadoTitulo && _cuerpo.markdown == _guardadoCuerpo) {
      _ponerTexto(n, conservarCursor: true);
    }
    setState(() {});
  }

  void _ponerTexto(Note n, {bool conservarCursor = false}) {
    _ajustando = true;
    _titulo.text = n.title;
    _cuerpo.cargarMarkdown(n.content, seleccion: conservarCursor ? _cuerpo.selection : null);
    _ultimoTexto = _cuerpo.text;
    _guardadoTitulo = n.title;
    _guardadoCuerpo = n.content;
    _ajustando = false;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _temporizador?.cancel();
    _guardarYa(alCerrar: true);
    _cuerpo.removeListener(_alCambiarCuerpo);
    _titulo.dispose();
    _cuerpo.dispose();
    _focoTitulo.dispose();
    _focoCuerpo.dispose();
    super.dispose();
  }

  void _programarGuardado() {
    if (_ajustando || !_cargada || widget.enPapelera) return;
    _temporizador?.cancel();
    _temporizador = Timer(_retrasoGuardado, _guardarYa);
  }

  /// Guarda si hay cambios. Al cerrar, una nota totalmente vacía se elimina.
  void _guardarYa({bool alCerrar = false}) {
    if (!_cargada || widget.enPapelera) return;
    final t = _titulo.text.trim();
    final c = _cuerpo.markdown;
    if (alCerrar && t.isEmpty && c.trim().isEmpty) {
      _repo.borrarDefinitivo(widget.id);
      return;
    }
    if (t == _guardadoTitulo && c == _guardadoCuerpo) return;
    _guardadoTitulo = t;
    _guardadoCuerpo = c;
    _propios.add((t, c));
    if (_propios.length > 30) _propios.removeAt(0);
    _guardando++;
    _repo.guardar(widget.id, titulo: t, contenido: c).whenComplete(() => _guardando--);
  }

  void _alCambiarCuerpo() {
    if (_ajustando) return;
    if (_cuerpo.text != _ultimoTexto) {
      _ultimoTexto = _cuerpo.text;
      _programarGuardado();
      _menuDescartadoEn = null;
    } else {
      // Puede haber cambiado solo el formato (negrita, tipo de línea...).
      _programarGuardado();
    }
    _actualizarMenu();
  }

  void _actualizarMenu() {
    final v = _cuerpo.value;
    final barra = consultaBarra(v);
    final enlace = barra == null ? consultaEnlace(v) : null;
    if (_menuDescartadoEn != null && v.selection.baseOffset == _menuDescartadoEn) return;
    if (barra != null) {
      final op = filtrarOpciones(barra.$2);
      setState(() {
        _menu = op.isEmpty ? null : _TipoMenu.bloques;
        _inicioMenu = barra.$1;
        _consulta = barra.$2;
        _opciones = op;
        _elegida = _elegida.clamp(0, op.isEmpty ? 0 : op.length - 1);
      });
    } else if (enlace != null) {
      final q = enlace.$2;
      _inicioMenu = enlace.$1;
      _consulta = q;
      _repo.buscarTitulos(q).then((l) {
        // Si mientras tanto se ha seguido escribiendo fuera del enlace, no se abre: el menú se
        // quedaría con Intro, Tab y las flechas.
        if (!mounted || consultaEnlace(_cuerpo.value)?.$2 != q) return;
        final propias = l.where((n) => n.id != widget.id).toList();
        setState(() {
          _sugerencias = propias;
          _menu = (propias.isEmpty && q.trim().isEmpty) ? null : _TipoMenu.enlaces;
          _elegida = 0;
        });
      });
    } else if (_menu != null) {
      setState(() => _menu = null);
    }
  }

  int get _numOpciones => _menu == _TipoMenu.bloques ? _opciones.length : _sugerencias.length + (_hayCrear ? 1 : 0);

  bool get _hayCrear =>
      _consulta.trim().isNotEmpty && !_sugerencias.any((n) => n.title.toLowerCase() == _consulta.trim().toLowerCase());

  void _elegir(int i) {
    final c = _cuerpo.selection.baseOffset;
    if (_menu == _TipoMenu.bloques) {
      final o = _opciones[i];
      _cuerpo.sustituirConEstilo(_inicioMenu, c, '', Estilo.nada);
      if (o.separador) {
        _cuerpo.insertarObjeto(const Linea(TipoLinea.separador));
      } else if (o.imagen) {
        _ponerImagenes(_tecladoEnPantalla ? SelectorImagenes.galeria : SelectorImagenes.archivos);
      } else if (o.nota) {
        _cuerpo.sustituirConEstilo(_cuerpo.selection.baseOffset, _cuerpo.selection.baseOffset, '[[', Estilo.nada);
      } else if (o.tipo != null && o.tipo != _cuerpo.lineaActual.tipo) {
        _cuerpo.ponerTipo(o.tipo!);
      }
    } else {
      final titulo = i < _sugerencias.length ? _sugerencias[i].title : _consulta.trim();
      var fin = c;
      // Si ya había "]]" justo después, también se sustituye.
      if (_cuerpo.text.startsWith(']]', c)) fin = c + 2;
      _cuerpo.sustituirConEstilo(_inicioMenu, fin, titulo, const Estilo(nota: true));
    }
    setState(() => _menu = null);
    _focoCuerpo.requestFocus();
  }

  void _descartarMenu() {
    _menuDescartadoEn = _cuerpo.selection.baseOffset;
    setState(() => _menu = null);
  }

  // ---------------- Acciones ----------------

  void _abrirFormato() {
    _colores = false;
    if (!_tecladoEnPantalla) {
      setState(() => _formato = true);
      _focoCuerpo.requestFocus();
      return;
    }
    final sel = _cuerpo.selection.isValid ? _cuerpo.selection : TextSelection.collapsed(offset: _cuerpo.text.length);
    // El panel sustituye al teclado (como en Apple Notas); la selección se conserva.
    FocusScope.of(context).unfocus();
    setState(() => _formato = true);
    _cuerpo.selection = sel;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _formato) _cuerpo.selection = sel;
    });
  }

  // Toques en los círculos de las tareas.
  Offset? _abajoEn;
  DateTime _abajoCuando = DateTime(0);

  void _alLevantar(PointerUpEvent e) {
    final ini = _abajoEn;
    _abajoEn = null;
    if (ini == null || widget.enPapelera) return;
    if ((e.position - ini).distance > 12 || DateTime.now().difference(_abajoCuando) > const Duration(milliseconds: 600)) {
      return;
    }
    final linea = _cuerpo.tareaEn(e.position);
    if (linea != null) {
      HapticFeedback.selectionClick();
      _cuerpo.alternarTarea(linea);
    }
  }

  void _cerrarFormato() {
    setState(() => _formato = false);
    _focoCuerpo.requestFocus();
  }

  void _conCursor(VoidCallback f) {
    if (!_cuerpo.selection.isValid) _cuerpo.selection = TextSelection.collapsed(offset: _cuerpo.text.length);
    f();
    if (!_formato) _focoCuerpo.requestFocus();
  }

  void _alternarColores() => setState(() => _colores = !_colores);

  Widget _filaColores() => _FilaColores(
        controlador: _cuerpo,
        onElegir: (c) {
          _conCursor(() => _cuerpo.ponerColor(c));
          setState(() => _colores = false);
        },
      );

  Future<void> _adjuntar(Offset pos) async {
    final sel = _cuerpo.selection;
    final v = await menuEn<String>(context, pos, [
      if (_tecladoEnPantalla) ...[
        opcionMenu('galeria', LucideIcons.images, 'Fotos de la galería'),
        opcionMenu('camara', LucideIcons.camera, 'Hacer una foto'),
      ],
      opcionMenu('archivos', LucideIcons.image, _tecladoEnPantalla ? 'Imagen de Archivos' : 'Imagen del equipo'),
      opcionMenu('imagen', LucideIcons.imagePlus, 'Imagen desde un enlace'),
      opcionMenu('web', LucideIcons.link, 'Enlace web'),
      opcionMenu('nota', LucideIcons.link2, 'Enlace a otra nota'),
      opcionMenu('separador', LucideIcons.minus, 'Separador'),
    ]);
    if (!mounted || v == null) return;
    if (sel.isValid) _cuerpo.selection = sel;
    switch (v) {
      case 'galeria':
        await _ponerImagenes(SelectorImagenes.galeria);
      case 'camara':
        await _ponerImagenes(SelectorImagenes.camara);
      case 'archivos':
        await _ponerImagenes(SelectorImagenes.archivos);
      case 'imagen':
        final url = await pedirTexto(context, titulo: 'Añadir imagen', hint: 'https://…/foto.jpg', aceptar: 'Añadir');
        if (url == null || !mounted) return;
        final imagen = await ImagenesWeb.imagenDe(url.contains('://') ? url : 'https://$url');
        if (!mounted) return;
        _conCursor(() => _cuerpo.insertarObjeto(Linea(TipoLinea.imagen, url: direccionMarkdown(imagen))));
      case 'web':
        await _insertarEnlace(sel);
      case 'nota':
        _conCursor(() {
          final c = _cuerpo.selection.end;
          _cuerpo.sustituirConEstilo(c, c, '[[', Estilo.nada);
        });
      case 'separador':
        _conCursor(() => _cuerpo.insertarObjeto(const Linea(TipoLinea.separador)));
    }
  }

  /// Elige imágenes y las mete en la nota, una debajo de otra.
  Future<void> _ponerImagenes(Future<List<Uint8List>> Function() elegir) async {
    final avisos = ScaffoldMessenger.maybeOf(context);
    void avisar(String t) => avisos?.showSnackBar(SnackBar(content: Text(t)));
    final List<Uint8List> fotos;
    try {
      fotos = await elegir();
    } catch (e) {
      debugPrint('Imágenes: $e');
      avisar('No se pudieron abrir las imágenes. Comprueba los permisos de la app.');
      return;
    }
    var fallos = 0;
    for (final f in fotos) {
      final url = await imagenADatos(f);
      if (!mounted) return;
      if (url == null) {
        fallos++;
      } else {
        _conCursor(() => _cuerpo.insertarObjeto(Linea(TipoLinea.imagen, url: url)));
      }
    }
    if (fallos > 0) avisar(fallos == 1 ? 'No se pudo leer una imagen' : 'No se pudieron leer $fallos imágenes');
  }

  Future<void> _insertarEnlace(TextSelection sel) async {
    final url = await pedirTexto(context, titulo: 'Añadir enlace', hint: 'https://…', aceptar: 'Añadir');
    if (url == null || !mounted) return;
    final destino = url.contains('://') ? url : 'https://$url';
    if (sel.isValid) _cuerpo.selection = sel;
    (int, String)? puesto;
    _conCursor(() {
      final s = _cuerpo.selection;
      final texto = (s.isCollapsed ? (Uri.tryParse(destino)?.host ?? destino) : s.textInside(_cuerpo.text)).replaceAll(marca, '');
      if (s.isCollapsed) puesto = (s.start, texto);
      _cuerpo.sustituirConEstilo(s.start, s.end, texto, Estilo(enlace: destino));
    });
    // Si lleva a una imagen, se ve la imagen (salvo que se haya puesto sobre un texto elegido).
    if (puesto case (final ini, final texto) when await ImagenesWeb.esImagen(destino)) {
      _cuerpo.enlaceAImagen(ini, texto, destino);
    }
  }

  Future<void> _abrirEnlaceNota(String titulo) async {
    _guardarYa();
    final existente = await _repo.notaPorTitulo(titulo);
    final actual = await _repo.nota(widget.id).first;
    final id = existente?.id ?? await _repo.crearNota(titulo: titulo, carpeta: actual?.folderId);
    widget.onAbrirNota(id);
  }

  void _terminar() {
    FocusScope.of(context).unfocus();
    setState(() => _formato = _colores = false);
    _guardarYa();
  }

  // ---------------- Pantalla ----------------

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    _cuerpo.paleta = p;
    if (!_cargada) return const SizedBox.shrink();
    final md = _cuerpo.markdown;
    final enlaces = enlacesANotas(md);
    final webs = direccionesWeb(md);
    final compacta = disposicionDe(MediaQuery.sizeOf(context).width) == Disposicion.compacta;
    final escribiendo = _focoCuerpo.hasFocus || _focoTitulo.hasFocus;
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;

    final cuerpo = TextField(
      key: const ValueKey('cuerpo'),
      controller: _cuerpo,
      focusNode: _focoCuerpo,
      readOnly: widget.enPapelera,
      maxLines: null,
      minLines: 12,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: Tipo.texto.copyWith(color: p.texto, height: 1.45, fontSize: 16.5),
      // Cada línea con su propia altura: si no, las imágenes se pintan encima del texto de arriba.
      strutStyle: StrutStyle.disabled,
      contextMenuBuilder: (context, estado) => AdaptiveTextSelectionToolbar.buttonItems(
        anchors: estado.contextMenuAnchors,
        buttonItems: [
          for (final b in estado.contextMenuButtonItems)
            switch (b.type) {
              ContextMenuButtonType.copy => b.copyWith(onPressed: () {
                  Portapapeles.copiar(_cuerpo);
                  estado.hideToolbar();
                }),
              ContextMenuButtonType.cut => b.copyWith(onPressed: () {
                  Portapapeles.copiar(_cuerpo, cortar: true);
                  estado.hideToolbar();
                }),
              ContextMenuButtonType.paste => b.copyWith(onPressed: () {
                  Portapapeles.pegar(_cuerpo);
                  estado.hideToolbar();
                }),
              _ => b,
            },
        ],
      ),
      decoration: InputDecoration(
        hintText: widget.enPapelera ? '' : (compacta ? 'Escribe aquí…' : 'Escribe… (pulsa / para insertar bloques)'),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
    );

    final teclasMenu = <ShortcutActivator, VoidCallback>{
      ...Portapapeles.atajos(_cuerpo),
      if (_menu != null) ...{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            setState(() => _elegida = (_elegida + 1) % _numOpciones),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            setState(() => _elegida = (_elegida - 1 + _numOpciones) % _numOpciones),
        const SingleActivator(LogicalKeyboardKey.enter): () => _elegir(_elegida),
        const SingleActivator(LogicalKeyboardKey.tab): () => _elegir(_elegida),
        const SingleActivator(LogicalKeyboardKey.escape): _descartarMenu,
      } else ...{
        const SingleActivator(LogicalKeyboardKey.tab): () => _cuerpo.sangrar(1),
        const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _cuerpo.sangrar(-1),
      },
    };

    // Barra de arriba: deshacer y «Hecho» mientras se escribe, como en Apple Notas.
    final acciones = <Widget>[
      if (!widget.enPapelera)
        ListenableBuilder(
          listenable: _cuerpo,
          builder: (context, _) => BotonIcono(
            key: const ValueKey('deshacer'),
            icono: LucideIcons.undo2,
            ayuda: 'Deshacer (Ctrl+Z)',
            onPressed: _cuerpo.puedeDeshacer ? _cuerpo.deshacer : null,
          ),
        ),
      ...widget.acciones,
      if (escribiendo || _formato)
        Padding(
          padding: const EdgeInsets.only(left: Esp.x1),
          child: IconButton.filled(
            key: const ValueKey('hecho'),
            tooltip: 'Hecho',
            style: IconButton.styleFrom(
                backgroundColor: p.acento, foregroundColor: p.sobreAcento, shape: const CircleBorder()),
            icon: const Icon(LucideIcons.check, size: 20),
            onPressed: _terminar,
          ),
        ),
    ];

    final abajo = MediaQuery.paddingOf(context).bottom;
    final barraFlotante = !widget.enPapelera && compacta && !_formato;
    final coloresFlotantes = barraFlotante && _colores && escribiendo;
    final espacioAbajo = Esp.x12 + (barraFlotante ? 64 : 0) + (coloresFlotantes ? 56 : 0) + (_menu != null ? 240 : 0) + (teclado ? 0 : abajo);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // TextFieldTapRegion: pulsar un botón no le quita el cursor al texto (se puede seguir escribiendo).
      TextFieldTapRegion(child: BarraContenido(titulo: '', acciones: acciones)),
      if (!widget.enPapelera && !compacta)
        TextFieldTapRegion(
          child: _BarraFormato(
            controlador: _cuerpo,
            formatoAbierto: _formato,
            coloresAbiertos: _colores,
            onFormato: () => _formato ? _cerrarFormato() : _abrirFormato(),
            onColores: _alternarColores,
            onAccion: _conCursor,
            onAdjuntar: _adjuntar,
          ),
        ),
      if (!widget.enPapelera && !compacta && _colores)
        TextFieldTapRegion(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Esp.x2, Esp.x2, Esp.x2, 0),
            child: Align(alignment: Alignment.centerLeft, child: _filaColores()),
          ),
        ),
      Expanded(
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              // Tocar el espacio de debajo del texto pone el cursor al final.
              behavior: HitTestBehavior.translucent,
              onTap: widget.enPapelera
                  ? null
                  : () {
                      if (!_focoCuerpo.hasFocus && !_focoTitulo.hasFocus) {
                        _cuerpo.selection = TextSelection.collapsed(offset: _cuerpo.text.length);
                        _focoCuerpo.requestFocus();
                      }
                    },
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                padding: EdgeInsets.fromLTRB(compacta ? Esp.x5 : Esp.x6, Esp.x4, compacta ? Esp.x5 : Esp.x6, espacioAbajo),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (_editada != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Esp.x2),
                            child: Text(_textoEditada(_editada!),
                                textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 12)),
                          ),
                        TextField(
                          key: const ValueKey('titulo'),
                          controller: _titulo,
                          focusNode: _focoTitulo,
                          readOnly: widget.enPapelera,
                          maxLines: null,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _focoCuerpo.requestFocus(),
                          style: Tipo.titulo.copyWith(color: p.texto, fontSize: 28),
                          decoration: InputDecoration(
                            hintText: 'Título',
                            hintStyle: Tipo.titulo.copyWith(color: p.secundario.withValues(alpha: 0.6), fontSize: 28),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        const SizedBox(height: Esp.x2),
                        Listener(
                          onPointerDown: (e) {
                            _abajoEn = e.position;
                            _abajoCuando = DateTime.now();
                          },
                          onPointerUp: _alLevantar,
                          child: CallbackShortcuts(
                            bindings: teclasMenu,
                            child: Focus(
                              canRequestFocus: false,
                              skipTraversal: true,
                              onKeyEvent: (_, e) => _menu == null ? _cuerpo.teclaAlFinal(e) : KeyEventResult.ignored,
                              child: cuerpo,
                            ),
                          ),
                        ),
                        if (enlaces.isNotEmpty || webs.isNotEmpty) ...[
                          const SizedBox(height: Esp.x6),
                          Divider(color: p.linea),
                          const SizedBox(height: Esp.x2),
                          Text('ENLACES',
                              style: Tipo.secundario.copyWith(
                                  color: p.secundario, fontWeight: FontWeight.w600, letterSpacing: 0.4)),
                          const SizedBox(height: Esp.x2),
                          Wrap(spacing: Esp.x2, runSpacing: Esp.x2, children: [
                            for (final t in enlaces)
                              ActionChip(
                                avatar: Icon(LucideIcons.fileText, size: 16, color: p.acento),
                                label: Text(t),
                                onPressed: () => _abrirEnlaceNota(t),
                              ),
                            for (final u in webs)
                              ActionChip(
                                avatar: Icon(LucideIcons.link, size: 16, color: p.acento),
                                label: Text(Uri.tryParse(u)?.host ?? u, overflow: TextOverflow.ellipsis),
                                tooltip: u,
                                onPressed: () => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication),
                              ),
                          ]),
                        ],
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_menu != null)
            Positioned(
              left: Esp.x4,
              right: Esp.x4,
              bottom: Esp.x4 + (barraFlotante ? 64 : 0) + (teclado ? 0 : abajo),
              child: Center(child: TextFieldTapRegion(child: _menuFlotante(p))),
            ),
          if (coloresFlotantes)
            Positioned(
              left: Esp.x2,
              right: Esp.x2,
              bottom: Esp.x2 + 56 + (teclado ? 0 : abajo),
              child: TextFieldTapRegion(child: Center(child: _filaColores())),
            ),
          if (barraFlotante)
            Positioned(
              left: escribiendo ? Esp.x2 : Esp.x4,
              right: escribiendo ? Esp.x2 : Esp.x4,
              bottom: (escribiendo ? Esp.x2 : Esp.x3) + (teclado ? 0 : abajo),
              child: TextFieldTapRegion(
                child: _BarraFlotante(
                  controlador: _cuerpo,
                  escribiendo: escribiendo,
                  coloresAbiertos: _colores,
                  onFormato: _abrirFormato,
                  onColores: _alternarColores,
                  onAccion: _conCursor,
                  onAdjuntar: _adjuntar,
                  onNueva: widget.onNueva,
                ),
              ),
            ),
          if (_formato)
            Positioned(
              left: compacta ? Esp.x2 : null,
              right: Esp.x2,
              bottom: Esp.x2 + (teclado ? 0 : abajo),
              width: compacta ? null : 420,
              child: TextFieldTapRegion(child: PanelFormato(controlador: _cuerpo, onCerrar: _cerrarFormato)),
            ),
        ]),
      ),
    ]);
  }

  Widget _menuFlotante(Paleta p) {
    final filas = <Widget>[];
    if (_menu == _TipoMenu.bloques) {
      for (var i = 0; i < _opciones.length; i++) {
        filas.add(_FilaMenu(
            icono: _opciones[i].icono, texto: _opciones[i].nombre, elegida: i == _elegida, onTap: () => _elegir(i)));
      }
    } else {
      for (var i = 0; i < _sugerencias.length; i++) {
        final t = _sugerencias[i].title;
        filas.add(_FilaMenu(
            icono: LucideIcons.fileText, texto: t.isEmpty ? 'Sin título' : t, elegida: i == _elegida, onTap: () => _elegir(i)));
      }
      if (_hayCrear) {
        final i = _sugerencias.length;
        filas.add(_FilaMenu(
            icono: LucideIcons.plus,
            texto: 'Enlazar "${_consulta.trim()}" (nota nueva)',
            elegida: i == _elegida,
            onTap: () => _elegir(i)));
      }
    }
    return Material(
      color: p.fondo,
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: BorderSide(color: p.linea)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360, maxHeight: 232),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: Esp.x1),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Esp.x3, Esp.x1, Esp.x3, Esp.x1),
              child: Text(_menu == _TipoMenu.bloques ? 'Insertar' : 'Enlazar nota',
                  style: Tipo.secundario.copyWith(color: p.secundario)),
            ),
            ...filas,
          ],
        ),
      ),
    );
  }

  String _textoEditada(DateTime utc) {
    final f = Fecha.deInstante(utc);
    final hoy = Tiempo.hoy();
    return f == hoy ? 'Hoy, ${horaTexto(utc)}' : '${fechaCorta(f)}, ${horaTexto(utc)}';
  }
}

class _FilaMenu extends StatelessWidget {
  const _FilaMenu({required this.icono, required this.texto, required this.elegida, required this.onTap});
  final IconData icono;
  final String texto;
  final bool elegida;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Material(
      color: elegida ? p.seleccion : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: tactil,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
            child: Row(children: [
              Icon(icono, size: 18, color: p.acento),
              const SizedBox(width: Esp.x3),
              Expanded(
                child: Text(texto,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Colores para la letra: el normal y los mismos que en listas y calendarios.
class _FilaColores extends StatelessWidget {
  const _FilaColores({required this.controlador, required this.onElegir, this.suelta = true});

  final ControladorNota controlador;
  final ValueChanged<int?> onElegir;

  /// Con su propio fondo y borde (encima del teclado o bajo la barra); en el panel no lo lleva.
  final bool suelta;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return ListenableBuilder(
      listenable: controlador,
      builder: (context, _) {
        final activo = controlador.colorActivo;
        Widget muestra(int? c, String ayuda) {
          final color = c == null ? p.texto : Color(0xFF000000 | c);
          return Tooltip(
            message: ayuda,
            child: Semantics(
              button: true,
              selected: activo == c,
              child: InkResponse(
                key: ValueKey('color-${c?.toRadixString(16) ?? 'normal'}'),
                canRequestFocus: false,
                radius: 20,
                onTap: () => onElegir(c),
                child: SizedBox(
                  width: 36,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 26,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: activo == c ? color : Colors.transparent, width: 2),
                      ),
                      child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final fila = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Esp.x1),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            muestra(null, 'Color normal'),
            for (var i = 0; i < coloresElegibles.length; i++)
              muestra(coloresElegibles[i].toARGB32() & 0xFFFFFF, 'Color ${i + 1}'),
          ]),
        );
        if (!suelta) return fila;
        return Material(
          key: const ValueKey('fila-colores'),
          color: p.lateral,
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: 0.2),
          shape: StadiumBorder(side: BorderSide(color: p.linea)),
          clipBehavior: Clip.antiAlias,
          child: fila,
        );
      },
    );
  }
}

/// Barra de abajo en el iPhone. Mientras se escribe va encima del teclado con las opciones
/// principales a la vista (se desliza); si no, Aa, lista de tareas, adjuntar y nota nueva.
class _BarraFlotante extends StatelessWidget {
  const _BarraFlotante({
    required this.controlador,
    required this.escribiendo,
    required this.coloresAbiertos,
    required this.onFormato,
    required this.onColores,
    required this.onAccion,
    required this.onAdjuntar,
    required this.onNueva,
  });

  final ControladorNota controlador;
  final bool escribiendo;
  final bool coloresAbiertos;
  final VoidCallback onFormato;
  final VoidCallback onColores;
  final void Function(VoidCallback) onAccion;
  final void Function(Offset) onAdjuntar;
  final VoidCallback? onNueva;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    Widget pildora(List<Widget> hijos) => Material(
          color: p.lateral,
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: 0.2),
          shape: StadiumBorder(side: BorderSide(color: p.linea)),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: hijos),
          ),
        );
    Widget boton(Key key, IconData i, String ayuda, VoidCallback f, {bool activo = false, Color? color}) => ExcludeFocus(
          child: IconButton(
            key: key,
            icon: Icon(i, size: 22),
            tooltip: ayuda,
            color: color ?? p.texto,
            style: IconButton.styleFrom(backgroundColor: activo ? p.seleccion : null),
            onPressed: f,
          ),
        );
    final aa = ExcludeFocus(
      child: TextButton(
        key: const ValueKey('abrir-formato'),
        onPressed: onFormato,
        style: TextButton.styleFrom(minimumSize: const Size(52, tactil), foregroundColor: p.texto),
        child: Text('Aa', style: Tipo.texto.copyWith(fontSize: 19, color: p.texto, fontWeight: FontWeight.w500)),
      ),
    );
    final adjuntar = Builder(
      builder: (context) => boton(const ValueKey('adjuntar'), LucideIcons.paperclip, 'Adjuntar', () {
        final box = context.findRenderObject() as RenderBox?;
        onAdjuntar(box == null ? Offset.zero : box.localToGlobal(box.size.topCenter(Offset.zero)));
      }),
    );
    final c = controlador;
    if (!escribiendo) {
      return Row(children: [
        pildora([
          aa,
          boton(const ValueKey('boton-tareas'), LucideIcons.listTodo, 'Lista de tareas',
              () => onAccion(() => c.ponerTipo(TipoLinea.tarea))),
          adjuntar,
        ]),
        const Spacer(),
        if (onNueva != null)
          pildora([boton(const ValueKey('nota-nueva'), LucideIcons.squarePen, 'Nueva nota', onNueva!)]),
      ]);
    }
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final tipo = c.lineaActual.tipo;
        final color = c.colorActivo;
        Widget linea(String clave, TipoLinea t, IconData i, String ayuda) =>
            boton(ValueKey(clave), i, ayuda, () => onAccion(() => c.ponerTipo(t)), activo: tipo == t);
        Widget letra(Formato f, IconData i, String ayuda) => boton(
            ValueKey('barra-${f.name}'), i, ayuda, () => onAccion(() => c.alternarFormato(f)),
            activo: c.formatoActivo(f));
        return pildora([
          aa,
          linea('boton-tareas', TipoLinea.tarea, LucideIcons.listTodo, 'Lista de tareas'),
          boton(const ValueKey('barra-color'), LucideIcons.palette, 'Color de la letra', onColores,
              activo: coloresAbiertos, color: color == null ? null : Color(0xFF000000 | color)),
          letra(Formato.negrita, LucideIcons.bold, 'Negrita'),
          letra(Formato.cursiva, LucideIcons.italic, 'Cursiva'),
          letra(Formato.subrayado, LucideIcons.underline, 'Subrayado'),
          letra(Formato.tachado, LucideIcons.strikethrough, 'Tachado'),
          letra(Formato.resaltado, LucideIcons.highlighter, 'Resaltar'),
          adjuntar,
          linea('barra-lista', TipoLinea.vineta, LucideIcons.list, 'Lista'),
          linea('barra-numerada', TipoLinea.numerada, LucideIcons.listOrdered, 'Lista numerada'),
          boton(const ValueKey('barra-menos-sangria'), LucideIcons.indentDecrease, 'Menos sangría',
              () => onAccion(() => c.sangrar(-1))),
          boton(const ValueKey('barra-mas-sangria'), LucideIcons.indentIncrease, 'Más sangría',
              () => onAccion(() => c.sangrar(1))),
        ]);
      },
    );
  }
}

/// Barra de formato del ordenador (debajo de la barra de arriba).
class _BarraFormato extends StatelessWidget {
  const _BarraFormato({
    required this.controlador,
    required this.formatoAbierto,
    required this.coloresAbiertos,
    required this.onFormato,
    required this.onColores,
    required this.onAccion,
    required this.onAdjuntar,
  });

  final ControladorNota controlador;
  final bool formatoAbierto;
  final bool coloresAbiertos;
  final VoidCallback onFormato;
  final VoidCallback onColores;
  final void Function(VoidCallback) onAccion;
  final void Function(Offset) onAdjuntar;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return ListenableBuilder(
      listenable: controlador,
      builder: (context, _) {
        final c = controlador;
        final tipo = c.lineaActual.tipo;
        final color = c.colorActivo;
        Widget b(IconData i, String ayuda, VoidCallback f, {bool activo = false, Color? color}) => ExcludeFocus(
              child: IconButton(
                icon: Icon(i, size: 19),
                tooltip: ayuda,
                isSelected: activo,
                color: color ?? p.secundario,
                selectedIcon: Icon(i, size: 19, color: color ?? p.acento),
                style: IconButton.styleFrom(backgroundColor: activo ? p.seleccion : null),
                onPressed: () => onAccion(f),
              ),
            );
        Widget separador() => Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: Esp.x1), color: p.linea);
        return Container(
          height: 48,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Esp.x2),
            children: [
              ExcludeFocus(
                child: TextButton(
                  key: const ValueKey('abrir-formato'),
                  onPressed: onFormato,
                  style: TextButton.styleFrom(
                    foregroundColor: formatoAbierto ? p.acento : p.secundario,
                    backgroundColor: formatoAbierto ? p.seleccion : null,
                  ),
                  child: const Text('Aa', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
              separador(),
              b(LucideIcons.bold, 'Negrita (Ctrl+B)', () => c.alternarFormato(Formato.negrita),
                  activo: c.formatoActivo(Formato.negrita)),
              b(LucideIcons.italic, 'Cursiva (Ctrl+I)', () => c.alternarFormato(Formato.cursiva),
                  activo: c.formatoActivo(Formato.cursiva)),
              b(LucideIcons.underline, 'Subrayado (Ctrl+U)', () => c.alternarFormato(Formato.subrayado),
                  activo: c.formatoActivo(Formato.subrayado)),
              b(LucideIcons.strikethrough, 'Tachado', () => c.alternarFormato(Formato.tachado),
                  activo: c.formatoActivo(Formato.tachado)),
              b(LucideIcons.highlighter, 'Resaltar', () => c.alternarFormato(Formato.resaltado),
                  activo: c.formatoActivo(Formato.resaltado)),
              b(LucideIcons.palette, 'Color de la letra', onColores,
                  activo: coloresAbiertos, color: color == null ? null : Color(0xFF000000 | color)),
              separador(),
              b(LucideIcons.listTodo, 'Lista de tareas', () => c.ponerTipo(TipoLinea.tarea), activo: tipo == TipoLinea.tarea),
              b(LucideIcons.list, 'Lista', () => c.ponerTipo(TipoLinea.vineta), activo: tipo == TipoLinea.vineta),
              b(LucideIcons.listOrdered, 'Lista numerada', () => c.ponerTipo(TipoLinea.numerada),
                  activo: tipo == TipoLinea.numerada),
              b(LucideIcons.indentDecrease, 'Menos sangría (Mayús+Tab)', () => c.sangrar(-1)),
              b(LucideIcons.indentIncrease, 'Más sangría (Tab)', () => c.sangrar(1)),
              b(LucideIcons.textQuote, 'Cita', () => c.ponerTipo(TipoLinea.cita), activo: tipo == TipoLinea.cita),
              separador(),
              Builder(
                builder: (context) => b(LucideIcons.paperclip, 'Adjuntar', () {
                  final box = context.findRenderObject() as RenderBox?;
                  onAdjuntar(box == null ? Offset.zero : box.localToGlobal(box.size.bottomCenter(Offset.zero)));
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Panel «Formato» de Apple Notas: estilos de párrafo, negrita/cursiva/subrayado/tachado,
/// resaltado, listas, sangría y cita.
class PanelFormato extends StatelessWidget {
  const PanelFormato({super.key, required this.controlador, required this.onCerrar});

  final ControladorNota controlador;
  final VoidCallback onCerrar;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Material(
      key: const ValueKey('panel-formato'),
      color: p.lateral,
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: p.linea)),
      child: ListenableBuilder(
        listenable: controlador,
        builder: (context, _) {
          final c = controlador;
          final tipo = c.lineaActual.tipo;
          final base = Tipo.texto.copyWith(color: p.texto);

          Widget estiloParrafo(String nombre, TipoLinea t, TextStyle estilo) {
            final elegido = tipo == t;
            return Padding(
              padding: const EdgeInsets.only(right: Esp.x2),
              child: TextButton(
                key: ValueKey('parrafo-${t.name}'),
                onPressed: () => elegido && t != TipoLinea.cuerpo ? c.ponerTipo(TipoLinea.cuerpo) : c.ponerTipo(t),
                style: TextButton.styleFrom(
                  backgroundColor: elegido ? p.acento.withValues(alpha: 0.9) : null,
                  foregroundColor: elegido ? p.sobreAcento : p.texto,
                  padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(nombre, style: estilo.copyWith(color: elegido ? p.sobreAcento : p.texto)),
              ),
            );
          }

          Widget grupo(List<Widget> botones) => Container(
                height: 50,
                decoration: BoxDecoration(color: p.fondo, borderRadius: BorderRadius.circular(25)),
                clipBehavior: Clip.antiAlias,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < botones.length; i++) ...[
                    if (i > 0) Container(width: 1, height: 50, color: p.lateral),
                    botones[i],
                  ],
                ]),
              );

          Widget boton(Key key, Widget icono, String ayuda, VoidCallback f, {bool activo = false}) => Tooltip(
                message: ayuda,
                child: Material(
                  color: activo ? p.acento.withValues(alpha: 0.9) : Colors.transparent,
                  child: InkWell(
                    key: key,
                    onTap: f,
                    child: SizedBox(
                      width: 52,
                      height: 50,
                      child: Center(
                        child: IconTheme(
                          data: IconThemeData(color: activo ? p.sobreAcento : p.texto, size: 21),
                          child: DefaultTextStyle(
                            style: base.copyWith(color: activo ? p.sobreAcento : p.texto, fontSize: 20),
                            child: icono,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );

          Widget fmt(Formato f, Widget icono, String ayuda) => boton(
                ValueKey('formato-${f.name}'),
                icono,
                ayuda,
                () => c.alternarFormato(f),
                activo: c.formatoActivo(f),
              );

          return Padding(
            padding: const EdgeInsets.fromLTRB(Esp.x5, Esp.x3, Esp.x3, Esp.x5),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text('Formato',
                      style: Tipo.seccion.copyWith(color: p.texto, fontWeight: FontWeight.w700, fontSize: 20)),
                ),
                IconButton(
                  key: const ValueKey('cerrar-formato'),
                  tooltip: 'Cerrar',
                  onPressed: onCerrar,
                  style: IconButton.styleFrom(backgroundColor: p.fondo, foregroundColor: p.secundario),
                  icon: Icon(LucideIcons.x, size: 20, color: p.secundario),
                ),
              ]),
              const SizedBox(height: Esp.x2),
              SizedBox(
                height: 48,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  estiloParrafo('Título', TipoLinea.titulo, base.copyWith(fontSize: 22, fontWeight: FontWeight.w700)),
                  estiloParrafo('Encabezado', TipoLinea.encabezado, base.copyWith(fontSize: 18, fontWeight: FontWeight.w700)),
                  estiloParrafo('Subtítulo', TipoLinea.subtitulo, base.copyWith(fontSize: 16, fontWeight: FontWeight.w600)),
                  estiloParrafo('Cuerpo', TipoLinea.cuerpo, base),
                  estiloParrafo('Monoespaciado', TipoLinea.mono,
                      base.copyWith(fontFamily: 'Menlo', fontFamilyFallback: monoespaciada, fontSize: 15)),
                ]),
              ),
              const SizedBox(height: Esp.x3),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  grupo([
                    fmt(Formato.negrita, const Text('B', style: TextStyle(fontWeight: FontWeight.w800)), 'Negrita'),
                    fmt(Formato.cursiva, const Text('I', style: TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w500)), 'Cursiva'),
                    fmt(Formato.subrayado, const Text('U', style: TextStyle(decoration: TextDecoration.underline)), 'Subrayado'),
                    fmt(Formato.tachado, const Text('S', style: TextStyle(decoration: TextDecoration.lineThrough)), 'Tachado'),
                  ]),
                  const SizedBox(width: Esp.x3),
                  grupo([
                    fmt(Formato.resaltado, const Icon(LucideIcons.highlighter), 'Resaltar'),
                    fmt(Formato.codigo, const Icon(LucideIcons.code), 'Código'),
                  ]),
                ]),
              ),
              const SizedBox(height: Esp.x2),
              _FilaColores(controlador: c, onElegir: c.ponerColor, suelta: false),
              const SizedBox(height: Esp.x2),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  grupo([
                    boton(const ValueKey('lista-vineta'), const Icon(LucideIcons.list), 'Lista',
                        () => c.ponerTipo(TipoLinea.vineta), activo: tipo == TipoLinea.vineta),
                    boton(const ValueKey('lista-numerada'), const Icon(LucideIcons.listOrdered), 'Lista numerada',
                        () => c.ponerTipo(TipoLinea.numerada), activo: tipo == TipoLinea.numerada),
                    boton(const ValueKey('lista-tareas'), const Icon(LucideIcons.listTodo), 'Lista de tareas',
                        () => c.ponerTipo(TipoLinea.tarea), activo: tipo == TipoLinea.tarea),
                  ]),
                  const SizedBox(width: Esp.x3),
                  grupo([
                    boton(const ValueKey('menos-sangria'), const Icon(LucideIcons.indentDecrease), 'Menos sangría',
                        () => c.sangrar(-1)),
                    boton(const ValueKey('mas-sangria'), const Icon(LucideIcons.indentIncrease), 'Más sangría',
                        () => c.sangrar(1)),
                  ]),
                  const SizedBox(width: Esp.x3),
                  grupo([
                    boton(const ValueKey('cita'), const Icon(LucideIcons.textQuote), 'Cita',
                        () => c.ponerTipo(TipoLinea.cita), activo: tipo == TipoLinea.cita),
                  ]),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}
