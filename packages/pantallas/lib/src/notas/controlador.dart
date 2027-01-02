import 'dart:math' as math;

import 'package:diseno/diseno.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'documento.dart';
import 'imagenes.dart';
import 'imagenes_web.dart';

const monoespaciada = ['Menlo', 'Consolas', 'Courier New', 'monospace'];

final _reUrl = RegExp(r'https?://[^\s)\]]+');

/// Controlador del cuerpo de una nota: guarda un [Documento] con formato y lo pinta sin
/// símbolos de Markdown (como Apple Notas). Todo cambio que hace el teclado pasa por aquí.
class ControladorNota extends TextEditingController {
  ControladorNota();

  Documento _doc = Documento.vacio;
  Documento get documento => _doc;

  /// Formato elegido con el cursor quieto: se aplica a lo próximo que se escriba.
  Estilo? _pendiente;

  Paleta? paleta;

  /// Si es false, los círculos de las tareas no se pueden marcar.
  bool editable = true;

  String get markdown => _doc.aMarkdown();

  /// La nota se ha cerrado (p. ej. mientras se preparaba una imagen pegada).
  bool cerrado = false;

  @override
  void dispose() {
    cerrado = true;
    super.dispose();
  }

  void cargarMarkdown(String md, {TextSelection? seleccion}) {
    _doc = Documento.desdeMarkdown(md);
    _pendiente = null;
    final sel = seleccion != null && seleccion.end <= _doc.texto.length
        ? seleccion
        : TextSelection.collapsed(offset: _doc.texto.length);
    super.value = TextEditingValue(text: _doc.texto, selection: _ajustar(sel));
    _historial
      ..clear()
      ..add((_doc, sel));
    _posHistorial = 0;
  }

  // ---------------- Cambios desde el teclado ----------------

  @override
  set value(TextEditingValue nuevo) {
    final viejo = _doc.texto;
    final t = nuevo.text;
    if (t == viejo) {
      if (nuevo.selection != selection) _pendiente = null;
      super.value = nuevo.copyWith(selection: _ajustar(nuevo.selection));
      return;
    }
    // Qué ha cambiado: lo común al principio y al final.
    var p = 0;
    final minimo = math.min(viejo.length, t.length);
    while (p < minimo && viejo.codeUnitAt(p) == t.codeUnitAt(p)) {
      p++;
    }
    // Con letras repetidas («ll», «rr», espacios…) el cambio podría estar en varios sitios:
    // el cursor del teclado dice dónde fue.
    if (nuevo.selection.isValid && t.length > viejo.length) {
      p = math.min(p, math.max(0, nuevo.selection.end - (t.length - viejo.length)));
    } else if (nuevo.selection.isValid && nuevo.selection.isCollapsed && t.length < viejo.length) {
      p = math.min(p, nuevo.selection.end);
    }
    var s = 0;
    while (s < viejo.length - p && s < t.length - p && viejo.codeUnitAt(viejo.length - 1 - s) == t.codeUnitAt(t.length - 1 - s)) {
      s++;
    }
    _editar(p, viejo.length - s, t.substring(p, t.length - s), nuevo);
  }

  void _editar(int ini, int fin, String ins, TextEditingValue nuevo) {
    final d = _doc;
    // Intro en un elemento de lista vacío: sale de la lista (o sube un nivel).
    if (ins == '\n' && ini == fin) {
      final l = d.lineaDe(ini);
      if (d.lineas[l].tipo.conMarca && d.contenidoDe(l).isEmpty) {
        final (r, tr) = d.conLineas(ini, ini, (x, _) => x.sangria > 0 ? x.copyWith(sangria: x.sangria - 1) : Linea.cuerpo);
        _poner(r, TextSelection.collapsed(offset: tr(ini)));
        return;
      }
    }
    if (ins.isEmpty && fin == ini + 1) {
      final l = d.lineaDe(ini);
      // Borrar la viñeta o el círculo: la línea pasa a texto normal (o sube un nivel).
      if (d.esMarca(ini)) {
        if (d.lineas[l].tipo.esObjeto) {
          final (r, c) = d.quitarLinea(l);
          _poner(r, TextSelection.collapsed(offset: c));
        } else {
          final (r, tr) =
              d.conLineas(ini, ini, (x, _) => x.sangria > 0 ? x.copyWith(sangria: x.sangria - 1) : Linea.cuerpo);
          _poner(r, TextSelection.collapsed(offset: tr(ini + 1)));
        }
        return;
      }
      // Borrar justo detrás de una imagen o separador: se quita.
      if (d.texto[ini] == '\n' && d.lineas[l].tipo.esObjeto) {
        final (r, c) = d.quitarLinea(l);
        _poner(r, TextSelection.collapsed(offset: c));
        return;
      }
    }

    final estilo = _pendiente ?? d.estiloAlEscribir(ini);
    final frag = ins.length > 1 && pareceMarkdown(ins) ? Documento.desdeMarkdown(ins) : Documento.plano(ins, estilo);
    var (r, c) = d.reemplazar(ini, fin, frag);

    // Al escribir "- ", "1. ", "[] "... al principio de una línea normal, se convierte en lista.
    if (ins == ' ') {
      final l = r.lineaDe(c);
      if (r.lineas[l].tipo == TipoLinea.cuerpo) {
        final nueva = autoformato(r.texto.substring(r.inicioDeLinea(l), c));
        if (nueva != null) {
          final (r2, c2) = r.reemplazar(r.inicioDeLinea(l), c, Documento.vacio);
          final (r3, tr) = r2.conLineas(c2, c2, (_, _) => nueva);
          r = r3;
          c = tr(c2);
        }
      }
    }
    _pendiente = null;
    final mismo = r.texto == nuevo.text;
    // Si el texto queda tal cual lo propone el teclado, el cursor también va donde dice el teclado
    // (en el iPhone, el autocorrector y las sugerencias no siempre lo dejan al final de lo escrito).
    _poner(
      r,
      mismo && nuevo.selection.isValid ? nuevo.selection : TextSelection.collapsed(offset: c),
      composing: mismo ? nuevo.composing : TextRange.empty,
      agrupar: ins.length <= 1 && ins != '\n',
    );
  }

  void _poner(Documento d, TextSelection sel, {TextRange composing = TextRange.empty, bool agrupar = false}) {
    _doc = d;
    sel = TextSelection(
      baseOffset: sel.baseOffset.clamp(0, d.texto.length),
      extentOffset: sel.extentOffset.clamp(0, d.texto.length),
    );
    final v = TextEditingValue(text: d.texto, selection: _ajustar(sel), composing: composing);
    // Si solo cambia el formato el valor es igual y no se avisaría: se avisa a mano.
    if (v == super.value) {
      notifyListeners();
    } else {
      super.value = v;
    }
    _guardarHistorial(agrupar);
  }

  /// El cursor no se queda delante de una viñeta o círculo.
  TextSelection _ajustar(TextSelection s) {
    if (!s.isValid) return s;
    final largo = _doc.texto.length;
    if (s.end > largo) {
      s = s.copyWith(baseOffset: math.min(s.baseOffset, largo), extentOffset: math.min(s.extentOffset, largo));
    }
    if (!s.isCollapsed) return s;
    final o = s.baseOffset;
    final l = _doc.lineaDe(o);
    if (_doc.marcaDe(l) == 1 && o == _doc.inicioDeLinea(l)) return TextSelection.collapsed(offset: o + 1);
    return s;
  }

  // ---------------- Deshacer ----------------

  final _historial = <(Documento, TextSelection)>[];
  int _posHistorial = -1;
  DateTime _ultimoCambio = DateTime(0);
  bool _agrupable = false;

  void _guardarHistorial(bool agrupar) {
    final ahora = DateTime.now();
    final entrada = (_doc, selection);
    if (agrupar &&
        _agrupable &&
        _posHistorial == _historial.length - 1 &&
        _posHistorial > 0 &&
        ahora.difference(_ultimoCambio) < const Duration(seconds: 1)) {
      _historial[_posHistorial] = entrada;
    } else {
      _historial.removeRange(_posHistorial + 1, _historial.length);
      _historial.add(entrada);
      if (_historial.length > 300) _historial.removeAt(0);
      _posHistorial = _historial.length - 1;
    }
    _agrupable = agrupar;
    _ultimoCambio = ahora;
  }

  bool get puedeDeshacer => _posHistorial > 0;
  bool get puedeRehacer => _posHistorial < _historial.length - 1;

  void deshacer() => _irAlHistorial(_posHistorial - 1);
  void rehacer() => _irAlHistorial(_posHistorial + 1);

  void _irAlHistorial(int i) {
    if (i < 0 || i >= _historial.length) return;
    _posHistorial = i;
    _agrupable = false;
    final (d, sel) = _historial[i];
    _doc = d;
    _pendiente = null;
    super.value = TextEditingValue(
      text: d.texto,
      selection: sel.end <= d.texto.length ? sel : TextSelection.collapsed(offset: d.texto.length),
    );
  }

  // ---------------- Formato ----------------

  TextSelection get _sel =>
      selection.isValid ? selection : TextSelection.collapsed(offset: _doc.texto.length);

  bool formatoActivo(Formato f) {
    final s = _sel;
    if (s.isCollapsed) return f.en(_pendiente ?? _doc.estiloAlEscribir(s.baseOffset));
    return _doc.tieneFormato(s.start, s.end, f);
  }

  void alternarFormato(Formato f) {
    final s = _sel;
    if (s.isCollapsed) {
      final actual = _pendiente ?? _doc.estiloAlEscribir(s.baseOffset);
      _pendiente = f.poner(actual, !f.en(actual));
      notifyListeners();
      return;
    }
    final todo = _doc.tieneFormato(s.start, s.end, f);
    _poner(_doc.conEstilo(s.start, s.end, (e) => f.poner(e, !todo)), s);
  }

  /// Color de la letra elegida o de lo próximo que se escriba (null = el normal).
  int? get colorActivo {
    final s = _sel;
    return s.isCollapsed ? (_pendiente ?? _doc.estiloAlEscribir(s.baseOffset)).color : _doc.colorDe(s.start, s.end);
  }

  void ponerColor(int? color) {
    final s = _sel;
    if (s.isCollapsed) {
      _pendiente = (_pendiente ?? _doc.estiloAlEscribir(s.baseOffset)).conColor(color);
      notifyListeners();
    } else {
      _poner(_doc.conEstilo(s.start, s.end, (e) => e.conColor(color)), s);
    }
  }

  /// Tipo de la línea donde está el cursor.
  Linea get lineaActual => _doc.lineas[_doc.lineaDe(_sel.start)];

  /// Pone ese tipo a las líneas elegidas (o vuelve a texto normal si ya lo tenían todas).
  void ponerTipo(TipoLinea tipo) {
    final s = _sel;
    final la = _doc.lineaDe(s.start), lb = _doc.lineaDe(s.end);
    final todas = [for (var i = la; i <= lb; i++) _doc.lineas[i].tipo].every((t) => t == tipo);
    final (r, tr) = _doc.conLineas(s.start, s.end, (l, _) {
      if (todas) return Linea.cuerpo;
      final sangria = tipo.esLista && l.tipo.esLista ? l.sangria : 0;
      return Linea(tipo, sangria: sangria, hecha: tipo == TipoLinea.tarea && l.tipo == TipoLinea.tarea && l.hecha);
    });
    _poner(r, TextSelection(baseOffset: tr(s.baseOffset), extentOffset: tr(s.extentOffset)));
  }

  /// Sube o baja la sangría de las líneas de lista elegidas.
  void sangrar(int delta) {
    final s = _sel;
    final (r, tr) = _doc.conLineas(s.start, s.end, (l, _) {
      if (!l.tipo.esLista) return l;
      return l.copyWith(sangria: (l.sangria + delta).clamp(0, 6));
    });
    _poner(r, TextSelection(baseOffset: tr(s.baseOffset), extentOffset: tr(s.extentOffset)));
  }

  /// Marca o desmarca la tarea de la línea [linea].
  void alternarTarea(int linea) {
    if (!editable || linea >= _doc.lineas.length || _doc.lineas[linea].tipo != TipoLinea.tarea) return;
    final o = _doc.inicioDeLinea(linea);
    final (r, _) = _doc.conLineas(o, o, (l, _) => l.copyWith(hecha: !l.hecha));
    _poner(r, selection);
  }

  void insertarObjeto(Linea objeto) {
    final (r, c) = _doc.insertarObjeto(_sel.end, objeto);
    _poner(r, TextSelection.collapsed(offset: c));
  }

  /// Cambia el enlace recién puesto en [ini] (se lee [texto]) por la imagen a la que lleva. No hace
  /// nada si mientras se averiguaba se ha seguido escribiendo en su línea o se ha borrado.
  void enlaceAImagen(int ini, String texto, String url) {
    final fin = ini + texto.length;
    if (cerrado || fin > _doc.texto.length || _doc.texto.substring(ini, fin) != texto) return;
    final l = _doc.lineaDe(ini);
    if (_doc.finDeLinea(l) != fin || _doc.lineas[l].tipo == TipoLinea.mono) return;
    // El cursor, si ya estaba más abajo, se queda donde estaba.
    final s = _sel;
    final resto = s.isCollapsed && s.end > fin ? _doc.texto.length - s.end : null;
    final (sin, c) = _doc.reemplazar(ini, fin, Documento.vacio);
    final (r, c2) = sin.insertarObjeto(c, Linea(TipoLinea.imagen, url: direccionMarkdown(url)));
    _pendiente = null;
    _poner(r, TextSelection.collapsed(offset: resto == null ? c2 : r.texto.length - resto));
  }

  /// Sustituye el texto de [ini] a [fin] por [texto] con el estilo dado (enlaces a notas, webs).
  void sustituirConEstilo(int ini, int fin, String texto, Estilo estilo) {
    final (r, c) = _doc.reemplazar(ini, fin, Documento.plano(texto, estilo));
    _pendiente = null;
    _poner(r, TextSelection.collapsed(offset: c));
  }

  /// Markdown de lo seleccionado (para copiar).
  String markdownSeleccion() {
    final s = _sel;
    if (s.isCollapsed) return '';
    return _doc.fragmento(s.start, s.end).aMarkdown();
  }

  /// Pega Markdown (o texto) en el cursor, con su formato.
  void pegar(String texto) {
    final s = _sel;
    final frag = pareceMarkdown(texto)
        ? Documento.desdeMarkdown(texto)
        : Documento.plano(texto, _pendiente ?? _doc.estiloAlEscribir(s.start));
    final (r, c) = _doc.reemplazar(s.start, s.end, frag);
    _pendiente = null;
    _poner(r, TextSelection.collapsed(offset: c));
  }

  /// Borra lo seleccionado (para cortar).
  void borrarSeleccion() {
    final s = _sel;
    if (s.isCollapsed) return;
    final (r, c) = _doc.reemplazar(s.start, s.end, Documento.vacio);
    _poner(r, TextSelection.collapsed(offset: c));
  }

  // ---------------- Tareas ----------------

  final _clavesTareas = <int, GlobalKey>{};

  GlobalKey _claveTarea(int linea) => _clavesTareas[linea] ??= GlobalKey(debugLabel: 'tarea-$linea');

  /// Línea de la tarea cuyo círculo está en [posicion] (global), o null.
  int? tareaEn(Offset posicion) {
    for (final MapEntry(key: linea, value: clave) in _clavesTareas.entries) {
      if (linea >= _doc.lineas.length || _doc.lineas[linea].tipo != TipoLinea.tarea) continue;
      final box = clave.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.inflate(6).contains(posicion)) return linea;
    }
    return null;
  }

  // ---------------- Dibujo ----------------

  static TextStyle estiloDeLinea(Linea l, TextStyle base, Paleta p) => switch (l.tipo) {
        TipoLinea.titulo => base.copyWith(fontSize: 26, fontWeight: FontWeight.w700, height: 1.55, letterSpacing: -0.4),
        TipoLinea.encabezado => base.copyWith(fontSize: 21, fontWeight: FontWeight.w700, height: 1.55, letterSpacing: -0.2),
        TipoLinea.subtitulo => base.copyWith(fontSize: 17.5, fontWeight: FontWeight.w600, height: 1.6),
        TipoLinea.mono => base.copyWith(
            fontFamily: 'Menlo', fontFamilyFallback: monoespaciada, fontSize: 14.5, backgroundColor: p.lateral),
        TipoLinea.tarea when l.hecha => base.copyWith(color: p.secundario),
        _ => base,
      };

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final p = paleta ?? Paleta.de(context);
    final base = (style ?? Tipo.texto).copyWith(color: p.texto);
    final d = _doc;
    if (d.texto != text) return TextSpan(text: text, style: base);
    final numeros = d.numeros();
    // Número más alto, para que «10.» quepa y todos los elementos queden alineados.
    var mayor = 1;
    for (final n in numeros) {
      if (n != null && n > mayor) mayor = n;
    }
    _mayor = mayor;
    final hijos = <InlineSpan>[];
    for (var i = 0; i < d.lineas.length; i++) {
      final l = d.lineas[i];
      final estilo = estiloDeLinea(l, base, p);
      if (l.tipo.esObjeto) {
        hijos.add(_objeto(l, p));
      } else {
        if (l.tipo.conMarca) hijos.add(_marca(l, i, numeros[i], estilo, p));
        final tramos = _tramos(d.inicioDeLinea(i) + d.marcaDe(i), d.finDeLinea(i), estilo, p, l.tipo == TipoLinea.mono);
        if (tramos.isNotEmpty) hijos.add(TextSpan(style: estilo, children: tramos));
      }
      if (i < d.lineas.length - 1) hijos.add(TextSpan(text: '\n', style: estilo));
    }
    // Flutter da a una última línea vacía la altura de la anterior: tras una imagen quedaría un
    // hueco igual de alto. El carácter invisible (solo al pintar) le da la suya.
    if (_vaciaTrasObjeto) hijos.add(TextSpan(text: '\u200B', style: estiloDeLinea(d.lineas.last, base, p)));
    return TextSpan(style: base, children: hijos);
  }

  /// La última línea está vacía y detrás de una imagen o un separador.
  bool get _vaciaTrasObjeto {
    final n = _doc.lineas.length;
    return n > 1 && _doc.lineas[n - 2].tipo.esObjeto && _doc.inicioDeLinea(n - 1) == _doc.texto.length;
  }

  /// Fin, Abajo y Av Pág junto a esa última línea: al final del texto, sin contar el carácter
  /// invisible que se pinta en ella.
  KeyEventResult teclaAlFinal(KeyEvent e) {
    if (e is KeyUpEvent || !selection.isValid || !_vaciaTrasObjeto) return KeyEventResult.ignored;
    final linea = _doc.lineaDe(selection.extentOffset), ultima = _doc.lineas.length - 1;
    final baja = e.logicalKey == LogicalKeyboardKey.arrowDown || e.logicalKey == LogicalKeyboardKey.pageDown;
    if (!(linea == ultima && (baja || e.logicalKey == LogicalKeyboardKey.end)) && !(linea == ultima - 1 && baja)) {
      return KeyEventResult.ignored;
    }
    final fin = _doc.texto.length;
    selection = HardwareKeyboard.instance.isShiftPressed
        ? selection.copyWith(extentOffset: fin)
        : TextSelection.collapsed(offset: fin);
    return KeyEventResult.handled;
  }

  List<InlineSpan> _tramos(int ini, int fin, TextStyle estiloLinea, Paleta p, bool mono) {
    final res = <InlineSpan>[];
    if (ini >= fin) return res;
    final t = _doc.texto, e = _doc.estilos;
    var a = ini;
    for (var i = ini + 1; i <= fin; i++) {
      if (i < fin && e[i] == e[a]) continue;
      final trozo = t.substring(a, i);
      final est = e[a];
      final ts = mono ? null : _estiloDe(est, p);
      if (!mono && est.enlace == null && !est.codigo && !est.nota && _reUrl.hasMatch(trozo)) {
        // Direcciones web escritas a mano: se ven como enlace.
        var k = 0;
        for (final m in _reUrl.allMatches(trozo)) {
          if (m.start > k) res.add(TextSpan(text: trozo.substring(k, m.start), style: ts));
          res.add(TextSpan(
            text: m.group(0),
            style: (ts ?? const TextStyle())
                .copyWith(color: p.acento, decoration: TextDecoration.underline, decorationColor: p.acento),
          ));
          k = m.end;
        }
        if (k < trozo.length) res.add(TextSpan(text: trozo.substring(k), style: ts));
      } else {
        res.add(TextSpan(text: trozo, style: ts));
      }
      a = i;
    }
    return res;
  }

  TextStyle? _estiloDe(Estilo e, Paleta p) {
    if (e == Estilo.nada) return null;
    final decoraciones = [
      if (e.subrayado || e.enlace != null) TextDecoration.underline,
      if (e.tachado) TextDecoration.lineThrough,
    ];
    return TextStyle(
      fontWeight: e.negrita ? FontWeight.w700 : null,
      fontStyle: e.cursiva ? FontStyle.italic : null,
      decoration: decoraciones.isEmpty ? null : TextDecoration.combine(decoraciones),
      decorationColor: e.enlace != null ? p.acento : null,
      color: e.color != null ? Color(0xFF000000 | e.color!) : (e.enlace != null || e.nota ? p.acento : null),
      backgroundColor: e.resaltado
          ? const Color(0xFFFFD54F).withValues(alpha: 0.45)
          : (e.codigo ? p.lateral : null),
      fontFamily: e.codigo ? 'Menlo' : null,
      fontFamilyFallback: e.codigo ? monoespaciada : null,
    );
  }

  int _mayor = 1;

  /// Ancho que ocupa «n.» con ese estilo (medido con la fuente de verdad).
  static double _anchoNumero(int n, TextStyle estilo) {
    final tp = TextPainter(
      text: TextSpan(text: '$n.', style: estilo.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  InlineSpan _marca(Linea l, int linea, int? numero, TextStyle estilo, Paleta p) {
    final tam = estilo.fontSize ?? 16;
    final alto = tam * 1.5;
    final base = l.tipo == TipoLinea.numerada ? math.max(30.0, _anchoNumero(_mayor, estilo) + 10) : 30.0;
    final ancho = base + 24.0 * l.sangria;
    Widget hijo;
    switch (l.tipo) {
      case TipoLinea.tarea:
        // El toque lo detecta el editor con [tareaEn] (el campo de texto se queda los gestos).
        hijo = Semantics(
          checked: l.hecha,
          button: true,
          label: l.hecha ? 'Marcar como pendiente' : 'Marcar como hecha',
          child: KeyedSubtree(
            key: _claveTarea(linea),
            child: SizedBox(
              width: 30,
              height: alto,
              child: Center(
                child: AnimatedContainer(
                  duration: duracion,
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: l.hecha ? p.acento : Colors.transparent,
                    border: Border.all(color: l.hecha ? p.acento : p.secundario.withValues(alpha: 0.7), width: 1.5),
                  ),
                  child: l.hecha ? Icon(LucideIcons.check, size: 14, color: p.sobreAcento) : null,
                ),
              ),
            ),
          ),
        );
      case TipoLinea.cita:
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(
            width: 18,
            height: alto,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 3,
                height: alto,
                decoration: BoxDecoration(color: p.secundario.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        );
      case TipoLinea.numerada:
        hijo = Text('$numero.',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: estilo.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
      default:
        hijo = Text(l.sangria.isOdd ? '◦' : '•', style: estilo.copyWith(fontWeight: FontWeight.w700));
    }
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: SizedBox(
        width: ancho,
        height: alto,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(padding: EdgeInsets.only(right: l.tipo == TipoLinea.tarea ? 2 : 8), child: hijo),
        ),
      ),
    );
  }

  InlineSpan _objeto(Linea l, Paleta p) {
    if (l.tipo == TipoLinea.separador) {
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: FractionallySizedBox(
          widthFactor: 0.97,
          child: SizedBox(height: 24, child: Center(child: Container(height: 1, color: p.linea))),
        ),
      );
    }
    final pegada = l.url.startsWith(prefijoDatos);
    final bytes = pegada ? bytesDeDatos(l.url) : null;
    final tamano = pegada ? tamanoDeDatos(l.url) : null;
    Widget fallo(BuildContext _, Object _, StackTrace? _) => Container(
          padding: const EdgeInsets.all(Esp.x3),
          color: p.linea.withValues(alpha: 0.3),
          child: Row(children: [
            Icon(LucideIcons.imageOff, size: 18, color: p.secundario),
            const SizedBox(width: Esp.x2),
            Expanded(
              child: Text(l.alt.isEmpty ? 'No se pudo cargar la imagen' : l.alt,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.secundario)),
            ),
          ]),
        );
    return WidgetSpan(
      alignment: PlaceholderAlignment.bottom,
      child: FractionallySizedBox(
        widthFactor: 0.97,
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Esp.x2),
          child: GestureDetector(
            onTap: pegada ? null : () => launchUrl(Uri.parse(l.url), mode: LaunchMode.externalApplication),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radio),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: bytes != null && tamano != null
                    // A su tamaño como mucho: una imagen pequeña no se estira.
                    ? Align(
                        alignment: Alignment.centerLeft,
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: tamano.$1.toDouble()),
                          child: AspectRatio(
                            aspectRatio: tamano.$1 / tamano.$2,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(radio),
                              child: Image.memory(
                                bytes,
                                key: ValueKey('pegada-${l.url.hashCode}'),
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                semanticLabel: l.alt.isEmpty ? 'Imagen' : l.alt,
                                errorBuilder: fallo,
                              ),
                            ),
                          ),
                        ),
                      )
                    : pegada
                        ? Builder(builder: (context) => fallo(context, l, null))
                        : Image.network(
                            l.url,
                            key: ValueKey('imagen-${l.url}'),
                            fit: BoxFit.contain,
                            alignment: Alignment.centerLeft,
                            semanticLabel: l.alt.isEmpty ? null : l.alt,
                            loadingBuilder: (context, hijo, progreso) => progreso == null
                                ? hijo
                                : SizedBox(
                                    height: 160, child: Center(child: CircularProgressIndicator(color: p.secundario))),
                            errorBuilder: fallo,
                          ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copiar y pegar Markdown en lugar del texto interno (con sus marcas).
abstract final class Portapapeles {
  static Future<void> copiar(ControladorNota c, {bool cortar = false}) async {
    final md = c.markdownSeleccion();
    if (md.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: md));
    if (cortar) c.borrarSeleccion();
  }

  static Future<void> pegar(ControladorNota c) async {
    final datos = await Clipboard.getData(Clipboard.kTextPlain);
    final t = datos?.text;
    if (t != null && t.isNotEmpty) {
      final url = soloDireccion(t);
      if (url == null || !c.selection.isValid) {
        c.pegar(t);
        return;
      }
      // Un enlace a una imagen se ve como imagen; al deshacer vuelve a ser el enlace.
      final ini = c.selection.start;
      c.pegar(url);
      if (await ImagenesWeb.esImagen(url)) c.enlaceAImagen(ini, url, url);
      return;
    }
    final imagen = await leerImagen();
    if (imagen == null) return;
    final url = await imagenADatos(imagen);
    if (url != null && !c.cerrado) c.insertarObjeto(Linea(TipoLinea.imagen, url: url));
  }

  /// Imagen del portapapeles (los tests ponen otra).
  static Future<Uint8List?> Function() leerImagen = imagenDelPortapapeles;

  /// Atajos de teclado del cuerpo: copiar, cortar, pegar, deshacer y formato.
  static Map<ShortcutActivator, VoidCallback> atajos(ControladorNota c) {
    final res = <ShortcutActivator, VoidCallback>{};
    // Cmd solo en Apple. En Windows es la tecla Windows: si se quedaba «pulsada» (Win+Mayús+S,
    // Win+V…), las letras c, x, v, z, y, b, i, u se tomaban por atajos y no se escribían.
    final apple = defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;
    for (final cmd in [false, if (apple) true]) {
      SingleActivator k(LogicalKeyboardKey t, {bool shift = false}) =>
          SingleActivator(t, control: !cmd, meta: cmd, shift: shift);
      res[k(LogicalKeyboardKey.keyC)] = () => copiar(c);
      res[k(LogicalKeyboardKey.keyX)] = () => copiar(c, cortar: true);
      res[k(LogicalKeyboardKey.keyV)] = () => pegar(c);
      res[k(LogicalKeyboardKey.keyZ)] = c.deshacer;
      res[k(LogicalKeyboardKey.keyZ, shift: true)] = c.rehacer;
      res[k(LogicalKeyboardKey.keyY)] = c.rehacer;
      res[k(LogicalKeyboardKey.keyB)] = () => c.alternarFormato(Formato.negrita);
      res[k(LogicalKeyboardKey.keyI)] = () => c.alternarFormato(Formato.cursiva);
      res[k(LogicalKeyboardKey.keyU)] = () => c.alternarFormato(Formato.subrayado);
    }
    return res;
  }
}
