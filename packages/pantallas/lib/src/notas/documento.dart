/// Modelo del editor de notas: texto con formato (como Apple Notas) que se guarda en Markdown.
///
/// El texto se edita en un único campo: cada línea tiene un tipo (título, lista, tarea...) y
/// cada carácter un estilo (negrita, cursiva...). Las líneas de lista, tarea y cita empiezan
/// por un carácter [marca] que se dibuja como viñeta, número, círculo o barra; las imágenes y
/// separadores son una línea con solo esa marca. Nada de Markdown se ve al escribir.
library;

import 'dart:math' as math;

/// Carácter que ocupa el sitio de una viñeta, casilla, imagen... (se dibuja con un widget).
const marca = '￼';

enum TipoLinea { cuerpo, titulo, encabezado, subtitulo, mono, vineta, numerada, tarea, cita, separador, imagen }

extension TipoLineaX on TipoLinea {
  /// Líneas que empiezan por una marca dibujada (viñeta, número, círculo, barra de cita).
  bool get conMarca =>
      this == TipoLinea.vineta || this == TipoLinea.numerada || this == TipoLinea.tarea || this == TipoLinea.cita;

  /// Líneas que son solo un objeto (imagen o separador).
  bool get esObjeto => this == TipoLinea.separador || this == TipoLinea.imagen;

  bool get esLista => this == TipoLinea.vineta || this == TipoLinea.numerada || this == TipoLinea.tarea;
}

class Linea {
  const Linea(this.tipo, {this.sangria = 0, this.hecha = false, this.url = '', this.alt = ''});

  static const cuerpo = Linea(TipoLinea.cuerpo);

  final TipoLinea tipo;
  final int sangria;
  final bool hecha;
  final String url;
  final String alt;

  Linea copyWith({TipoLinea? tipo, int? sangria, bool? hecha}) =>
      Linea(tipo ?? this.tipo, sangria: sangria ?? this.sangria, hecha: hecha ?? this.hecha, url: url, alt: alt);

  /// Tipo de la línea que se crea al pulsar Intro al final de esta.
  Linea get siguiente => switch (tipo) {
        TipoLinea.vineta || TipoLinea.numerada || TipoLinea.cita || TipoLinea.mono => Linea(tipo, sangria: sangria),
        TipoLinea.tarea => Linea(TipoLinea.tarea, sangria: sangria),
        _ => Linea.cuerpo,
      };

  @override
  bool operator ==(Object other) =>
      other is Linea &&
      other.tipo == tipo &&
      other.sangria == sangria &&
      other.hecha == hecha &&
      other.url == url &&
      other.alt == alt;

  @override
  int get hashCode => Object.hash(tipo, sangria, hecha, url, alt);

  @override
  String toString() => 'Linea($tipo, $sangria${hecha ? ', hecha' : ''})';
}

class Estilo {
  const Estilo({
    this.negrita = false,
    this.cursiva = false,
    this.subrayado = false,
    this.tachado = false,
    this.codigo = false,
    this.resaltado = false,
    this.color,
    this.enlace,
    this.nota = false,
  });

  static const nada = Estilo();

  final bool negrita;
  final bool cursiva;
  final bool subrayado;
  final bool tachado;
  final bool codigo;
  final bool resaltado;

  /// Color de la letra (0xRRGGBB); null = el normal.
  final int? color;

  /// Dirección web de un enlace [texto](url).
  final String? enlace;

  /// Enlace a otra nota: [[título]].
  final bool nota;

  Estilo copyWith({
    bool? negrita,
    bool? cursiva,
    bool? subrayado,
    bool? tachado,
    bool? codigo,
    bool? resaltado,
    String? enlace,
    bool sinEnlace = false,
    bool? nota,
  }) =>
      Estilo(
        negrita: negrita ?? this.negrita,
        cursiva: cursiva ?? this.cursiva,
        subrayado: subrayado ?? this.subrayado,
        tachado: tachado ?? this.tachado,
        codigo: codigo ?? this.codigo,
        resaltado: resaltado ?? this.resaltado,
        color: color,
        enlace: sinEnlace ? null : (enlace ?? this.enlace),
        nota: nota ?? this.nota,
      );

  /// El mismo estilo con otro color (null = el normal).
  Estilo conColor(int? c) => Estilo(
        negrita: negrita,
        cursiva: cursiva,
        subrayado: subrayado,
        tachado: tachado,
        codigo: codigo,
        resaltado: resaltado,
        color: c,
        enlace: enlace,
        nota: nota,
      );

  /// El estilo con el que se sigue escribiendo detrás de este (los enlaces no se alargan).
  Estilo get alEscribir => (enlace == null && !nota) ? this : copyWith(sinEnlace: true, nota: false);

  @override
  bool operator ==(Object other) =>
      other is Estilo &&
      other.negrita == negrita &&
      other.cursiva == cursiva &&
      other.subrayado == subrayado &&
      other.tachado == tachado &&
      other.codigo == codigo &&
      other.resaltado == resaltado &&
      other.color == color &&
      other.enlace == enlace &&
      other.nota == nota;

  @override
  int get hashCode => Object.hash(negrita, cursiva, subrayado, tachado, codigo, resaltado, color, enlace, nota);
}

/// Atributo de formato que se puede poner o quitar a un trozo de texto.
enum Formato { negrita, cursiva, subrayado, tachado, codigo, resaltado }

extension FormatoX on Formato {
  bool en(Estilo e) => switch (this) {
        Formato.negrita => e.negrita,
        Formato.cursiva => e.cursiva,
        Formato.subrayado => e.subrayado,
        Formato.tachado => e.tachado,
        Formato.codigo => e.codigo,
        Formato.resaltado => e.resaltado,
      };

  Estilo poner(Estilo e, bool v) => switch (this) {
        Formato.negrita => e.copyWith(negrita: v),
        Formato.cursiva => e.copyWith(cursiva: v),
        Formato.subrayado => e.copyWith(subrayado: v),
        Formato.tachado => e.copyWith(tachado: v),
        Formato.codigo => e.copyWith(codigo: v),
        Formato.resaltado => e.copyWith(resaltado: v),
      };
}

/// Contenido de una línea sin su marca.
class _Fila {
  _Fila(this.linea, this.texto, this.estilos, {this.explicita = false});
  Linea linea;
  String texto;
  List<Estilo> estilos;

  /// El tipo viene escrito (p. ej. "- " al pegar Markdown) y debe respetarse al pegar.
  bool explicita;
}

class Documento {
  Documento._(this.texto, this.estilos, this.lineas, [List<bool>? explicitas])
      : _explicitas = explicitas ?? List.filled(lineas.length, false) {
    assert(estilos.length == texto.length);
    assert(lineas.length == '\n'.allMatches(texto).length + 1);
  }

  static final vacio = Documento._('', const [], const [Linea.cuerpo]);

  /// Texto tal cual lo ve el campo de edición (con las marcas).
  final String texto;

  /// Estilo de cada carácter de [texto].
  final List<Estilo> estilos;

  /// Tipo de cada línea de [texto].
  final List<Linea> lineas;

  final List<bool> _explicitas;

  /// Texto sin formato, con el estilo dado (lo que se escribe con el teclado).
  factory Documento.plano(String s, [Estilo estilo = Estilo.nada]) {
    s = s.replaceAll('\r\n', '\n').replaceAll(marca, '');
    return Documento._(s, List.filled(s.length, estilo), List.filled('\n'.allMatches(s).length + 1, Linea.cuerpo));
  }

  static Documento _deFilas(List<_Fila> filas) {
    final b = StringBuffer();
    final estilos = <Estilo>[];
    for (var i = 0; i < filas.length; i++) {
      final f = filas[i];
      if (i > 0) {
        b.write('\n');
        estilos.add(Estilo.nada);
      }
      if (f.linea.tipo.esObjeto) {
        b.write(marca);
        estilos.add(Estilo.nada);
        continue;
      }
      if (f.linea.tipo.conMarca) {
        b.write(marca);
        estilos.add(Estilo.nada);
      }
      b.write(f.texto);
      estilos.addAll(f.estilos);
    }
    return Documento._(b.toString(), estilos, [for (final f in filas) f.linea], [for (final f in filas) f.explicita]);
  }

  List<_Fila> _filas() {
    final res = <_Fila>[];
    var ini = 0;
    for (var i = 0; i < lineas.length; i++) {
      var fin = texto.indexOf('\n', ini);
      if (fin < 0) fin = texto.length;
      final l = lineas[i];
      final salto = l.tipo.esObjeto ? (fin - ini) : (l.tipo.conMarca && fin > ini && texto[ini] == marca ? 1 : 0);
      res.add(_Fila(l, texto.substring(ini + salto, fin), estilos.sublist(ini + salto, fin), explicita: _explicitas[i]));
      ini = fin + 1;
    }
    return res;
  }

  // ---------------- Posiciones ----------------

  late final List<int> _inicios = () {
    final r = <int>[0];
    for (var i = 0; i < texto.length; i++) {
      if (texto.codeUnitAt(i) == 10) r.add(i + 1);
    }
    return r;
  }();

  int inicioDeLinea(int i) => _inicios[i];
  int finDeLinea(int i) => i + 1 < _inicios.length ? _inicios[i + 1] - 1 : texto.length;

  /// Número de línea en la que cae [offset].
  int lineaDe(int offset) {
    offset = offset.clamp(0, texto.length);
    var lo = 0, hi = _inicios.length - 1;
    while (lo < hi) {
      final m = (lo + hi + 1) >> 1;
      if (_inicios[m] <= offset) {
        lo = m;
      } else {
        hi = m - 1;
      }
    }
    return lo;
  }

  /// Longitud de la marca al principio de la línea [i] (0 o 1).
  int marcaDe(int i) => lineas[i].tipo.conMarca || lineas[i].tipo.esObjeto ? 1 : 0;

  /// Columna dentro del contenido de la línea (sin contar la marca).
  int _colContenido(int linea, int offset) {
    if (lineas[linea].tipo.esObjeto) return 0;
    return math.max(0, offset - _inicios[linea] - marcaDe(linea));
  }

  int _offsetDe(int linea, int colContenido) => _inicios[linea] + marcaDe(linea) + colContenido;

  /// Texto de la línea [i] sin su marca.
  String contenidoDe(int i) =>
      lineas[i].tipo.esObjeto ? '' : texto.substring(_inicios[i] + marcaDe(i), finDeLinea(i));

  /// Si en [offset] está la marca de una línea.
  bool esMarca(int offset) {
    if (offset < 0 || offset >= texto.length || texto[offset] != marca) return false;
    final l = lineaDe(offset);
    return offset == _inicios[l] && marcaDe(l) == 1;
  }

  /// Primera posición en la que se puede escribir de la línea [i].
  int inicioEscritura(int i) => _inicios[i] + marcaDe(i);

  /// Estilo con el que se escribe en [offset] (el del carácter anterior de la misma línea).
  Estilo estiloAlEscribir(int offset) {
    final l = lineaDe(offset);
    final ini = inicioEscritura(l);
    if (offset <= ini || offset > texto.length) {
      // Al principio de la línea, el del primer carácter.
      if (ini < finDeLinea(l)) return estilos[ini].alEscribir;
      return Estilo.nada;
    }
    return estilos[offset - 1].alEscribir;
  }

  /// Números que se ven en las listas numeradas (null en el resto de líneas).
  List<int?> numeros() {
    final res = List<int?>.filled(lineas.length, null);
    final contadores = <int, int>{};
    for (var i = 0; i < lineas.length; i++) {
      final l = lineas[i];
      if (!l.tipo.esLista) {
        contadores.clear();
        continue;
      }
      contadores.removeWhere((s, _) => s > l.sangria);
      if (l.tipo == TipoLinea.numerada) {
        final n = (contadores[l.sangria] ?? 0) + 1;
        contadores[l.sangria] = n;
        res[i] = n;
      } else {
        contadores.remove(l.sangria);
      }
    }
    return res;
  }

  // ---------------- Edición ----------------

  /// Cambia el texto entre [ini] y [fin] por [nuevo]. Devuelve el documento y dónde queda el cursor.
  (Documento, int) reemplazar(int ini, int fin, Documento nuevo) {
    ini = ini.clamp(0, texto.length);
    fin = fin.clamp(ini, texto.length);
    final filas = _filas();
    final la = lineaDe(ini), lb = lineaDe(fin);
    // ¿Se borra la marca de la primera línea (selección que empieza antes de ella)?
    final borraMarca = fin > ini && marcaDe(la) == 1 && ini == _inicios[la] && !lineas[la].tipo.esObjeto;
    final ca = _colContenido(la, ini), cb = _colContenido(lb, fin);
    final fa = filas[la], fb = filas[lb];
    final prefijo = fa.texto.substring(0, ca), prefijoE = fa.estilos.sublist(0, ca);
    final sufijo = fb.texto.substring(math.min(cb, fb.texto.length)),
        sufijoE = fb.estilos.sublist(math.min(cb, fb.estilos.length));
    final frag = nuevo._filas();
    var lineaA = borraMarca ? Linea.cuerpo : fa.linea;

    final nuevas = <_Fila>[];
    if (frag.length == 1) {
      final f = frag.first;
      if (prefijo.isEmpty && sufijo.isEmpty && f.explicita) lineaA = f.linea;
      nuevas.add(_Fila(lineaA, prefijo + f.texto + sufijo, [...prefijoE, ...f.estilos, ...sufijoE]));
    } else {
      final primera = frag.first, ultima = frag.last;
      nuevas.add(_Fila(prefijo.isEmpty && primera.explicita ? primera.linea : lineaA, prefijo + primera.texto,
          [...prefijoE, ...primera.estilos]));
      for (var i = 1; i < frag.length - 1; i++) {
        nuevas.add(_Fila(frag[i].linea, frag[i].texto, frag[i].estilos));
      }
      // La última sigue el tipo de la línea donde se pulsó Intro (lista → otro elemento).
      final tipoUltima = ultima.explicita ? ultima.linea : (fa.linea.tipo.esObjeto ? Linea.cuerpo : lineaA.siguiente);
      nuevas.add(_Fila(tipoUltima, ultima.texto + sufijo, [...ultima.estilos, ...sufijoE]));
    }
    // Cursor: al final de lo insertado.
    var lineaCursor = la + nuevas.length - 1;
    final colCursor = nuevas.last.texto.length - sufijo.length;

    // Una imagen o separador no lleva texto: lo escrito pasa a una línea nueva debajo.
    for (var i = 0; i < nuevas.length; i++) {
      final f = nuevas[i];
      if (f.linea.tipo.esObjeto && f.texto.isNotEmpty) {
        nuevas.insert(i + 1, _Fila(Linea.cuerpo, f.texto, f.estilos));
        f.texto = '';
        f.estilos = [];
        if (la + i == lineaCursor) {
          lineaCursor++;
        } else if (la + i < lineaCursor) {
          lineaCursor++;
        }
      }
    }
    // El código no lleva formato.
    for (final f in nuevas) {
      if (f.linea.tipo == TipoLinea.mono) f.estilos = List.filled(f.texto.length, Estilo.nada);
    }

    final todas = [...filas.sublist(0, la), ...nuevas, ...filas.sublist(lb + 1)];
    for (final f in todas) {
      f.explicita = false;
    }
    final doc = _deFilas(todas);
    return (doc, doc._offsetDe(lineaCursor, math.min(colCursor, doc.contenidoDe(lineaCursor).length)));
  }

  /// Aplica [f] al estilo de los caracteres entre [ini] y [fin] (sin tocar marcas ni saltos).
  Documento conEstilo(int ini, int fin, Estilo Function(Estilo) f) {
    final e = [...estilos];
    for (var i = ini; i < fin && i < texto.length; i++) {
      final c = texto[i];
      if (c == '\n' || c == marca) continue;
      if (lineas[lineaDe(i)].tipo == TipoLinea.mono) continue;
      e[i] = f(e[i]);
    }
    return Documento._(texto, e, lineas);
  }

  /// Si todo el texto entre [ini] y [fin] tiene el formato.
  bool tieneFormato(int ini, int fin, Formato fmt) {
    var alguno = false;
    for (var i = ini; i < fin && i < texto.length; i++) {
      final c = texto[i];
      if (c == '\n' || c == marca) continue;
      alguno = true;
      if (!fmt.en(estilos[i])) return false;
    }
    return alguno;
  }

  /// Color de la letra entre [ini] y [fin], o null si es el normal o hay varios.
  int? colorDe(int ini, int fin) {
    int? color;
    var primero = true;
    for (var i = ini; i < fin && i < texto.length; i++) {
      if (texto[i] == '\n' || texto[i] == marca) continue;
      if (!primero && estilos[i].color != color) return null;
      color = estilos[i].color;
      primero = false;
    }
    return color;
  }

  /// Cambia el tipo de las líneas entre [ini] y [fin]. Devuelve el documento y una función que
  /// traslada posiciones del documento viejo al nuevo.
  (Documento, int Function(int)) conLineas(int ini, int fin, Linea Function(Linea l, int i) f) {
    final filas = _filas();
    final la = lineaDe(ini), lb = lineaDe(fin);
    for (var i = la; i <= lb; i++) {
      final antes = filas[i].linea;
      final despues = f(antes, i);
      if (despues.tipo.esObjeto || antes.tipo.esObjeto) continue;
      filas[i].linea = despues;
      if (despues.tipo == TipoLinea.mono) filas[i].estilos = List.filled(filas[i].texto.length, Estilo.nada);
    }
    final doc = _deFilas(filas);
    int trasladar(int o) {
      final l = lineaDe(o);
      return doc._offsetDe(l, math.min(_colContenido(l, o), doc.contenidoDe(l).length));
    }

    return (doc, trasladar);
  }

  /// Quita la línea [i] entera (imágenes y separadores). Devuelve el documento y el cursor.
  (Documento, int) quitarLinea(int i) {
    final filas = _filas()..removeAt(i);
    if (filas.isEmpty) filas.add(_Fila(Linea.cuerpo, '', []));
    final doc = _deFilas(filas);
    final l = math.max(0, i - 1);
    return (doc, doc._offsetDe(l, doc.contenidoDe(l).length));
  }

  /// Inserta líneas-objeto (imagen o separador) debajo de la línea de [offset].
  (Documento, int) insertarObjeto(int offset, Linea objeto) {
    final filas = _filas();
    final l = lineaDe(offset);
    final actualVacia = filas[l].texto.isEmpty && !filas[l].linea.tipo.esObjeto;
    if (actualVacia) {
      filas[l] = _Fila(objeto, '', []);
      filas.insert(l + 1, _Fila(Linea.cuerpo, '', []));
    } else {
      filas.insert(l + 1, _Fila(objeto, '', []));
      filas.insert(l + 2, _Fila(Linea.cuerpo, '', []));
    }
    final doc = _deFilas(filas);
    final cursorLinea = actualVacia ? l + 1 : l + 2;
    return (doc, doc._offsetDe(cursorLinea, 0));
  }

  /// Trozo entre [ini] y [fin] como documento propio (para copiar).
  Documento fragmento(int ini, int fin) {
    final filas = _filas();
    final la = lineaDe(ini), lb = lineaDe(fin);
    final res = <_Fila>[];
    for (var i = la; i <= lb; i++) {
      final f = filas[i];
      final desde = i == la ? _colContenido(i, ini) : 0;
      final hasta = i == lb ? math.min(_colContenido(i, fin), f.texto.length) : f.texto.length;
      final entera = (i > la || desde == 0) && (i < lb || hasta == f.texto.length);
      res.add(_Fila(
        entera || f.linea.tipo.esObjeto ? f.linea : Linea.cuerpo,
        f.texto.substring(math.min(desde, hasta), hasta),
        f.estilos.sublist(math.min(desde, hasta), hasta),
      ));
    }
    return _deFilas(res);
  }

  // ---------------- Markdown ----------------

  static final _reTitulo = RegExp(r'^(#{1,6})[ \t]+(.*)$');
  static final _reTarea = RegExp(r'^([ \t]*)[-*+][ \t]+\[([ xX])\][ \t]?(.*)$');
  static final _reVineta = RegExp(r'^([ \t]*)[-*+][ \t]+(.*)$');
  static final _reNumerada = RegExp(r'^([ \t]*)\d{1,9}[.)][ \t]+(.*)$');
  static final _reCita = RegExp(r'^>[ \t]?(.*)$');
  static final _reSeparador = RegExp(r'^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$');
  static final _reImagen = RegExp(r'^[ \t]*!\[([^\]\n]*)\]\((\S+?)\)[ \t]*$');

  static int _sangria(String espacios) {
    final n = espacios.replaceAll('\t', '    ').length;
    return (n ~/ 2).clamp(0, 6);
  }

  /// Lee Markdown (lo que hay guardado en la base de datos).
  factory Documento.desdeMarkdown(String md) {
    final filas = <_Fila>[];
    var enCodigo = false;
    for (final l in md.replaceAll('\r\n', '\n').replaceAll(marca, '').split('\n')) {
      if (l.trimLeft().startsWith('```')) {
        if (!enCodigo) {
          enCodigo = true;
        } else {
          enCodigo = false;
        }
        continue;
      }
      if (enCodigo) {
        filas.add(_Fila(const Linea(TipoLinea.mono), l, List.filled(l.length, Estilo.nada), explicita: true));
        continue;
      }
      _Fila fila(Linea linea, String resto, {bool explicita = true}) {
        final (t, e) = _enLinea(resto);
        return _Fila(linea, t, e, explicita: explicita);
      }

      Match? m;
      if ((m = _reSeparador.firstMatch(l)) != null) {
        filas.add(_Fila(const Linea(TipoLinea.separador), '', [], explicita: true));
      } else if ((m = _reImagen.firstMatch(l)) != null) {
        filas.add(_Fila(Linea(TipoLinea.imagen, url: m!.group(2)!, alt: m.group(1)!.trim()), '', [], explicita: true));
      } else if ((m = _reTitulo.firstMatch(l)) != null) {
        final n = m!.group(1)!.length;
        final tipo = n == 1 ? TipoLinea.titulo : (n == 2 ? TipoLinea.encabezado : TipoLinea.subtitulo);
        filas.add(fila(Linea(tipo), m.group(2)!));
      } else if ((m = _reTarea.firstMatch(l)) != null) {
        filas.add(fila(
            Linea(TipoLinea.tarea, sangria: _sangria(m!.group(1)!), hecha: m.group(2)!.toLowerCase() == 'x'),
            m.group(3)!));
      } else if ((m = _reVineta.firstMatch(l)) != null) {
        filas.add(fila(Linea(TipoLinea.vineta, sangria: _sangria(m!.group(1)!)), m.group(2)!));
      } else if ((m = _reNumerada.firstMatch(l)) != null) {
        filas.add(fila(Linea(TipoLinea.numerada, sangria: _sangria(m!.group(1)!)), m.group(2)!));
      } else if ((m = _reCita.firstMatch(l)) != null) {
        filas.add(fila(const Linea(TipoLinea.cita), m!.group(1)!));
      } else {
        filas.add(fila(Linea.cuerpo, l, explicita: false));
      }
    }
    if (filas.isEmpty) filas.add(_Fila(Linea.cuerpo, '', []));
    return _deFilas(filas);
  }

  /// Escribe el documento en Markdown.
  String aMarkdown() {
    final filas = _filas();
    final numeros = this.numeros();
    final out = <String>[];
    var i = 0;
    while (i < filas.length) {
      final f = filas[i];
      final l = f.linea;
      if (l.tipo == TipoLinea.mono) {
        out.add('```');
        while (i < filas.length && filas[i].linea.tipo == TipoLinea.mono) {
          out.add(filas[i].texto);
          i++;
        }
        out.add('```');
        continue;
      }
      final contenido = _mdEnLinea(f.texto, f.estilos);
      final sangria = '  ' * l.sangria;
      out.add(switch (l.tipo) {
        TipoLinea.titulo => '# $contenido',
        TipoLinea.encabezado => '## $contenido',
        TipoLinea.subtitulo => '### $contenido',
        TipoLinea.vineta => '$sangria- $contenido',
        TipoLinea.numerada => '$sangria${numeros[i]}. $contenido',
        TipoLinea.tarea => '$sangria- [${l.hecha ? 'x' : ' '}] $contenido',
        TipoLinea.cita => '> $contenido',
        TipoLinea.separador => '---',
        TipoLinea.imagen => '![${l.alt}](${l.url})',
        _ => _escaparInicio(contenido),
      });
      i++;
    }
    return out.join('\n');
  }

  /// Un párrafo que empieza como una lista o un título se escapa para que siga siendo texto.
  static String _escaparInicio(String s) {
    if (_reNumerada.hasMatch(s)) return s.replaceFirstMapped(RegExp(r'[.)]'), (m) => '\\${m[0]}');
    if (_reTitulo.hasMatch(s) ||
        _reVineta.hasMatch(s) ||
        _reCita.hasMatch(s) ||
        _reSeparador.hasMatch(s) ||
        s.trimLeft().startsWith('```')) {
      final n = s.length - s.trimLeft().length;
      return '${s.substring(0, n)}\\${s.substring(n)}';
    }
    return s;
  }

  static const _puntuacion = r'\`*_{}[]()#+-.!~=<>|';

  static final _reColor = RegExp('<span style="color:#([0-9a-fA-F]{6})">');

  /// Formato en línea: **negrita**, _cursiva_, <u>subrayado</u>, ~~tachado~~, ==resaltado==,
  /// `código`, `<span style="color:#rrggbb">color</span>`, [enlace](url) y [[nota]].
  static (String, List<Estilo>) _enLinea(String s) {
    final b = StringBuffer();
    final e = <Estilo>[];
    void emitir(String t, Estilo estilo) {
      b.write(t);
      e.addAll(List.filled(t.length, estilo));
    }

    bool alnum(int i) => i >= 0 && i < s.length && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(s[i]);

    int cierre(int desde, String d, {bool simple = false}) {
      var j = desde;
      while (j < s.length) {
        if (s[j] == '\\') {
          j += 2;
          continue;
        }
        if (s[j] == '`') {
          final k = s.indexOf('`', j + 1);
          if (k > 0) {
            j = k + 1;
            continue;
          }
        }
        if (s.startsWith(d, j)) {
          if (simple && j + 1 < s.length && s[j + 1] == d) {
            // "**" dentro de una cursiva con "*": se salta.
            final k = s.indexOf('$d$d', j + 2);
            if (k > 0) {
              j = k + 2;
              continue;
            }
          }
          if (j > desde && s[j - 1] != ' ') {
            if (d == '_' && alnum(j + 1)) {
              j++;
              continue;
            }
            return j;
          }
        }
        j++;
      }
      return -1;
    }

    void leer(int ini, int fin, Estilo base) {
      var i = ini;
      while (i < fin) {
        final c = s[i];
        if (c == '\\' && i + 1 < fin && _puntuacion.contains(s[i + 1])) {
          emitir(s[i + 1], base);
          i += 2;
          continue;
        }
        if (c == '`') {
          final j = s.indexOf('`', i + 1);
          if (j > i + 1 && j < fin) {
            emitir(s.substring(i + 1, j), base.copyWith(codigo: true));
            i = j + 1;
            continue;
          }
        }
        if (s.startsWith('[[', i)) {
          final j = s.indexOf(']]', i + 2);
          if (j > i + 2 && j < fin && !s.substring(i + 2, j).contains('[')) {
            emitir(s.substring(i + 2, j), base.copyWith(nota: true));
            i = j + 2;
            continue;
          }
        }
        if (c == '[') {
          final m = RegExp(r'\[([^\]\n]+)\]\(([^)\s]+)\)').matchAsPrefix(s, i);
          if (m != null && m.end <= fin) {
            leer(i + 1, i + 1 + m.group(1)!.length, base.copyWith(enlace: m.group(2)));
            i = m.end;
            continue;
          }
        }
        if (s.startsWith('<u>', i)) {
          final j = s.indexOf('</u>', i + 3);
          if (j > i + 3 && j <= fin) {
            leer(i + 3, j, base.copyWith(subrayado: true));
            i = j + 4;
            continue;
          }
        }
        if (c == '<') {
          final m = _reColor.matchAsPrefix(s, i);
          final j = m == null ? -1 : s.indexOf('</span>', m.end);
          if (m != null && j > m.end && j < fin) {
            leer(m.end, j, base.conColor(int.parse(m.group(1)!, radix: 16)));
            i = j + 7;
            continue;
          }
        }
        var hecho = false;
        for (final (d, fmt) in const [
          ('**', Formato.negrita),
          ('__', Formato.negrita),
          ('~~', Formato.tachado),
          ('==', Formato.resaltado),
        ]) {
          if (s.startsWith(d, i) && i + 2 < fin && s[i + 2] != ' ') {
            if (d == '__' && alnum(i - 1)) continue;
            final j = cierre(i + 2, d);
            if (j > 0 && j + 2 <= fin) {
              leer(i + 2, j, fmt.poner(base, true));
              i = j + 2;
              hecho = true;
              break;
            }
          }
        }
        if (hecho) continue;
        if ((c == '*' || c == '_') && i + 1 < fin && s[i + 1] != ' ' && s[i + 1] != c) {
          if (!(c == '_' && alnum(i - 1))) {
            final j = cierre(i + 1, c, simple: true);
            if (j > 0 && j < fin) {
              leer(i + 1, j, base.copyWith(cursiva: true));
              i = j + 1;
              continue;
            }
          }
        }
        emitir(c, base);
        i++;
      }
    }

    leer(0, s.length, Estilo.nada);
    return (b.toString(), e);
  }

  static String _escapar(String t) {
    final b = StringBuffer();
    bool alnum(int i) => i >= 0 && i < t.length && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t[i]);
    for (var i = 0; i < t.length; i++) {
      final c = t[i];
      if (c == '\\' && i + 1 < t.length && _puntuacion.contains(t[i + 1])) {
        b.write(r'\\');
      } else if (c == '*' || c == '`') {
        b.write('\\$c');
      } else if (c == '_' && !(alnum(i - 1) && alnum(i + 1))) {
        b.write(r'\_');
      } else if ((c == '~' || c == '=') && i + 1 < t.length && t[i + 1] == c) {
        b.write('\\$c\\$c');
        i++;
      } else {
        b.write(c);
      }
    }
    return b.toString();
  }

  static String _mdEnLinea(String texto, List<Estilo> estilos) {
    if (texto.isEmpty) return '';
    // Tramos con el mismo estilo.
    final tramos = <(String, Estilo)>[];
    var ini = 0;
    for (var i = 1; i <= texto.length; i++) {
      if (i == texto.length || estilos[i] != estilos[ini]) {
        tramos.add((texto.substring(ini, i), estilos[ini]));
        ini = i;
      }
    }
    // Atributos de cada tramo, de fuera a dentro.
    List<String> atributos(Estilo e) => [
          if (e.color != null) 'color:${e.color!.toRadixString(16).padLeft(6, '0')}',
          if (e.enlace != null) 'enlace:${e.enlace}',
          if (e.nota) 'nota',
          if (e.negrita) 'negrita',
          if (e.cursiva) 'cursiva',
          if (e.tachado) 'tachado',
          if (e.subrayado) 'subrayado',
          if (e.resaltado) 'resaltado',
          if (e.codigo) 'codigo',
        ];
    String abrir(String a) => switch (a) {
          'nota' => '[[',
          'negrita' => '**',
          'cursiva' => '_',
          'tachado' => '~~',
          'subrayado' => '<u>',
          'resaltado' => '==',
          'codigo' => '`',
          _ when a.startsWith('color:') => '<span style="color:#${a.substring(6)}">',
          _ => '[',
        };
    String cerrar(String a) => switch (a) {
          'nota' => ']]',
          'negrita' => '**',
          'cursiva' => '_',
          'tachado' => '~~',
          'subrayado' => '</u>',
          'resaltado' => '==',
          'codigo' => '`',
          _ when a.startsWith('color:') => '</span>',
          _ => '](${a.substring(7)})',
        };

    final b = StringBuffer();
    final abiertos = <String>[];
    var espacios = ''; // espacios del final del tramo anterior: van fuera de los formatos que se cierran
    for (final (t, e) in tramos) {
      final quiere = atributos(e);
      // Se conservan los abiertos que siguen (en el mismo orden); el resto se cierra.
      var k = 0;
      while (k < abiertos.length && k < quiere.length && abiertos[k] == quiere[k]) {
        k++;
      }
      // Espacios al borde de un formato: fuera (Markdown no admite "** hola**").
      for (var j = abiertos.length - 1; j >= k; j--) {
        b.write(cerrar(abiertos[j]));
      }
      abiertos.removeRange(k, abiertos.length);
      b.write(espacios);
      espacios = '';
      final nuevos = quiere.sublist(k);
      var cuerpo = t;
      if (nuevos.isNotEmpty) {
        final antes = cuerpo.length - cuerpo.trimLeft().length;
        b.write(cuerpo.substring(0, antes));
        cuerpo = cuerpo.substring(antes);
      }
      for (final a in nuevos) {
        b.write(abrir(a));
        abiertos.add(a);
      }
      if (abiertos.isNotEmpty) {
        final sin = cuerpo.trimRight();
        espacios = cuerpo.substring(sin.length);
        cuerpo = sin;
      }
      if (e.codigo || e.nota) {
        b.write(cuerpo.replaceAll('`', "'"));
      } else {
        b.write(_escapar(cuerpo));
      }
    }
    for (var j = abiertos.length - 1; j >= 0; j--) {
      b.write(cerrar(abiertos[j]));
    }
    b.write(espacios);
    return b.toString();
  }
}

/// Si un texto pegado parece Markdown (para leerlo con formato).
bool pareceMarkdown(String s) =>
    s.contains('\n') ||
    RegExp(r'(\*\*|__|~~|==|`|\[\[|\]\(|<u>|<span style="color:#)').hasMatch(s) ||
    RegExp(r'^\s*([-*+] |#{1,6} |> |\d+[.)] )').hasMatch(s);

/// Conversión automática al escribir el principio de una línea, como en Apple Notas:
/// "- " o "* " → viñeta, "1. " → numerada, "[] " → tarea, "> " → cita, "# " → título.
Linea? autoformato(String inicio) => switch (inicio) {
      '- ' || '* ' || '• ' => const Linea(TipoLinea.vineta),
      '1. ' || '1) ' => const Linea(TipoLinea.numerada),
      '[] ' || '[ ] ' || '- [ ] ' || '-[] ' => const Linea(TipoLinea.tarea),
      '- [x] ' => const Linea(TipoLinea.tarea, hecha: true),
      '> ' => const Linea(TipoLinea.cita),
      '# ' => const Linea(TipoLinea.titulo),
      '## ' => const Linea(TipoLinea.encabezado),
      '### ' => const Linea(TipoLinea.subtitulo),
      _ => null,
    };
