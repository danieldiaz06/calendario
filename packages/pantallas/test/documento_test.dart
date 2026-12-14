import 'package:pantallas/src/notas/controlador.dart';
import 'package:pantallas/src/notas/documento.dart';
import 'package:flutter/services.dart' show TextEditingValue, TextRange, TextSelection;
import 'package:flutter_test/flutter_test.dart';

String idaYVuelta(String md) => Documento.desdeMarkdown(md).aMarkdown();

/// Escribe [s] en [pos] como lo haría el teclado.
(Documento, int) escribir(Documento d, int pos, String s) =>
    d.reemplazar(pos, pos, Documento.plano(s, d.estiloAlEscribir(pos)));

void main() {
  group('Markdown ida y vuelta', () {
    for (final md in [
      '',
      'Hola',
      '# Lisboa\n## Qué ver\n- Alfama y el **tranvía 28**\n- Belém\n\n> Reservar con tiempo.\n\n'
          'Ver también [[Lista de la compra]] y https://www.visitlisboa.com\n\n```\nvuelo IB3108 10:40\n```',
      '- [x] Pan\n- [ ] Leche\n- [ ] Tomates',
      '1. Sofrito\n2. Lentejas\n3. 40 minutos a fuego lento',
      '- uno\n  - dos\n    - tres\n- cuatro',
      '1. a\n  - b\n2. c',
      'Texto con _cursiva_, ~~tachado~~, <u>subrayado</u>, ==resaltado== y `código`.',
      'Un [enlace](https://ejemplo.com) y **negrita con _cursiva_ dentro**.',
      '![Foto](https://ejemplo.com/a.png)\n---\nfin',
      'nombre_de_archivo.txt y 5\\*3',
      '### Subtítulo',
    ]) {
      test(md.isEmpty ? '(vacío)' : md.split('\n').first, () => expect(idaYVuelta(md), md));
    }

    test('lo que no es estándar se normaliza', () {
      expect(idaYVuelta('* uno\n+ dos'), '- uno\n- dos');
      expect(idaYVuelta('3. a\n7. b'), '1. a\n2. b');
      expect(idaYVuelta('#### Cuatro'), '### Cuatro');
      expect(idaYVuelta('- [X] Hecho'), '- [x] Hecho');
      expect(idaYVuelta('*cursiva* y __negrita__'), '_cursiva_ y **negrita**');
    });

    test('lee el formato sin dejar símbolos en el texto', () {
      final d = Documento.desdeMarkdown('# Título\n- [ ] **Leche** entera');
      expect(d.texto, 'Título\n${marca}Leche entera');
      expect(d.lineas[0].tipo, TipoLinea.titulo);
      expect(d.lineas[1].tipo, TipoLinea.tarea);
      expect(d.estilos[d.texto.indexOf('Leche')].negrita, isTrue);
      expect(d.estilos[d.texto.indexOf('entera')].negrita, isFalse);
    });

    test('un párrafo que parece lista se escapa', () {
      var d = Documento.desdeMarkdown('Hola');
      (d, _) = d.reemplazar(0, 4, Documento.plano('- no es lista'));
      expect(d.lineas.single.tipo, TipoLinea.cuerpo, reason: 'texto escrito, no pegado con formato');
      expect(d.aMarkdown(), r'\- no es lista');
      expect(idaYVuelta(r'\- no es lista'), r'\- no es lista');
      expect(Documento.desdeMarkdown(r'\- no es lista').lineas.single.tipo, TipoLinea.cuerpo);
    });
  });

  group('Edición', () {
    test('Intro en una lista crea otro elemento; en uno vacío sale de la lista', () {
      var d = Documento.desdeMarkdown('- [x] Pan');
      var c = d.texto.length;
      (d, c) = escribir(d, c, '\n');
      expect(d.aMarkdown(), '- [x] Pan\n- [ ] ');
      expect(c, d.texto.length, reason: 'el cursor queda detrás del círculo nuevo');
      (d, c) = escribir(d, c, 'Leche');
      expect(d.aMarkdown(), '- [x] Pan\n- [ ] Leche');
    });

    test('Intro tras un título sigue con texto normal', () {
      var d = Documento.desdeMarkdown('# Viaje');
      var c = d.texto.length;
      (d, c) = escribir(d, c, '\n');
      (d, c) = escribir(d, c, 'Día 1');
      expect(d.aMarkdown(), '# Viaje\nDía 1');
    });

    test('borrar la marca deja la línea como texto', () {
      var d = Documento.desdeMarkdown('- uno');
      (d, _) = d.reemplazar(0, 1, Documento.vacio);
      expect(d.aMarkdown(), 'uno');
    });

    test('pegar Markdown entra con formato', () {
      final d = Documento.desdeMarkdown('Hola ');
      final pegado = Documento.desdeMarkdown('**mundo**\n- a\n- b');
      final (r, _) = d.reemplazar(5, 5, pegado);
      expect(r.aMarkdown(), 'Hola **mundo**\n- a\n- b');
    });

    test('escribir detrás de negrita sigue en negrita; detrás de un enlace no', () {
      final d = Documento.desdeMarkdown('**Hola** [web](https://a.es)');
      var (r, _) = escribir(d, 4, 'aa');
      expect(r.aMarkdown(), '**Holaaa** [web](https://a.es)');
      (r, _) = escribir(d, d.texto.length, '!');
      expect(r.aMarkdown(), '**Hola** [web](https://a.es)!');
    });

    test('formato a una selección y quitarlo', () {
      var d = Documento.desdeMarkdown('uno dos tres');
      d = d.conEstilo(4, 7, (e) => Formato.negrita.poner(e, true));
      expect(d.aMarkdown(), 'uno **dos** tres');
      expect(d.tieneFormato(4, 7, Formato.negrita), isTrue);
      d = d.conEstilo(4, 7, (e) => Formato.negrita.poner(e, false));
      expect(d.aMarkdown(), 'uno dos tres');
    });

    test('negrita que acaba en espacio no rompe el Markdown', () {
      var d = Documento.desdeMarkdown('uno dos tres');
      d = d.conEstilo(3, 7, (e) => Formato.negrita.poner(e, true));
      expect(idaYVuelta(d.aMarkdown()), d.aMarkdown());
      expect(Documento.desdeMarkdown(d.aMarkdown()).estilos[4].negrita, isTrue);
      d = Documento.desdeMarkdown('uno dos tres').conEstilo(4, 8, (e) => Formato.negrita.poner(e, true));
      expect(d.aMarkdown(), 'uno **dos** tres');
    });

    test('cambiar el tipo de varias líneas y trasladar el cursor', () {
      final d = Documento.desdeMarkdown('a\nb\nc');
      final (r, tr) = d.conLineas(0, 4, (l, _) => const Linea(TipoLinea.vineta));
      expect(r.aMarkdown(), '- a\n- b\n- c');
      expect(r.texto[tr(2)], 'b', reason: 'la posición de "b" se traslada tras la viñeta');
    });

    test('numeración por niveles', () {
      final d = Documento.desdeMarkdown('1. a\n2. b\n  1. c\n  2. d\n3. e\ntexto\n1. f');
      expect(d.numeros(), [1, 2, 1, 2, 3, null, 1]);
    });

    test('escribir sobre una imagen pasa el texto a la línea siguiente', () {
      final d = Documento.desdeMarkdown('![x](https://a.es/x.png)');
      final (r, c) = escribir(d, 1, 'pie');
      expect(r.aMarkdown(), '![x](https://a.es/x.png)\npie');
      expect(c, r.texto.length);
    });

    test('insertar un separador', () {
      final d = Documento.desdeMarkdown('arriba');
      final (r, c) = d.insertarObjeto(3, const Linea(TipoLinea.separador));
      expect(r.aMarkdown(), 'arriba\n---\n');
      expect(c, r.texto.length);
    });

    test('copiar un trozo da su Markdown', () {
      final d = Documento.desdeMarkdown('# T\n- **uno**\n- dos');
      expect(d.fragmento(0, d.texto.length).aMarkdown(), '# T\n- **uno**\n- dos');
      final i = d.texto.indexOf('uno');
      expect(d.fragmento(i, i + 2).aMarkdown(), '**un**');
    });

    test('autoformato', () {
      expect(autoformato('- ')?.tipo, TipoLinea.vineta);
      expect(autoformato('1. ')?.tipo, TipoLinea.numerada);
      expect(autoformato('[] ')?.tipo, TipoLinea.tarea);
      expect(autoformato('hola'), isNull);
    });
  });

  group('el teclado y el cursor (iPhone)', () {
    test('borrar una letra repetida deja el cursor donde estaba', () {
      final c = ControladorNota()..cargarMarkdown('Hay que llevar arroz');
      // Cursor entre las dos «l» de «llevar» (Hay que l|levar): borrar la primera.
      final i = 'Hay que l'.length;
      c.value = TextEditingValue(text: 'Hay que levar arroz', selection: TextSelection.collapsed(offset: i - 1));
      expect(c.text, 'Hay que levar arroz');
      expect(c.selection.baseOffset, i - 1, reason: 'no salta al final de las «l»');
      // Y con negrita en la segunda: se conserva (se borró la primera, no la segunda).
      final n = ControladorNota()..cargarMarkdown('aa**a**');
      n.value = const TextEditingValue(text: 'aa', selection: TextSelection.collapsed(offset: 0));
      expect(n.markdown, 'a**a**');
    });

    test('el cursor va donde lo deja el teclado (autocorrector, sugerencias)', () {
      final c = ControladorNota()..cargarMarkdown('Hola qe tal');
      // El autocorrector cambia «qe» por «que» con el cursor al final de la frase.
      c.value = const TextEditingValue(text: 'Hola que tal', selection: TextSelection.collapsed(offset: 12));
      expect(c.text, 'Hola que tal');
      expect(c.selection.baseOffset, 12, reason: 'no se mueve detrás de «que»');
      // Texto compuesto (teclados con marcas): se respeta la composición.
      c.value = const TextEditingValue(
          text: 'Hola que tal ', selection: TextSelection.collapsed(offset: 13), composing: TextRange(start: 12, end: 13));
      expect(c.value.composing, const TextRange(start: 12, end: 13));
    });

    test('escribir «- » al principio sigue convirtiendo la línea en lista', () {
      final c = ControladorNota()..cargarMarkdown('');
      c.value = const TextEditingValue(text: '-', selection: TextSelection.collapsed(offset: 1));
      c.value = const TextEditingValue(text: '- ', selection: TextSelection.collapsed(offset: 2));
      c.value = TextEditingValue(text: '${c.text}Pan', selection: TextSelection.collapsed(offset: c.text.length + 3));
      expect(c.markdown, '- Pan');
    });
  });
}
