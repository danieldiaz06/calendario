import 'package:datos/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/src/notas/exportar.dart';
import 'package:pantallas/src/notas/markdown.dart';

TextEditingValue v(String t, [int? c]) => TextEditingValue(text: t, selection: TextSelection.collapsed(offset: c ?? t.length));

void main() {
  test('menú "/" y sugerencias "[["', () {
    expect(consultaBarra(v('Hola\n/tít')), (5, 'tít'));
    expect(consultaBarra(v('a/b')), isNull, reason: 'solo al inicio de línea');
    expect(filtrarOpciones('tit').map((o) => o.nombre), ['Título', 'Subtítulo']);
    expect(consultaEnlace(v('ver [[Lis')), (4, 'Lis'));
    expect(consultaEnlace(v('ver [[Lista]] y')), isNull);
  });

  test('enlaces, vista previa y exportación', () {
    const md = '# Plan\nVer [[Lista de la compra]] y **[[Recetas]]**.\nWeb: https://example.com/a y [doc](https://docs.example.org)\n```\ncodigo\n```\n- [ ] tarea';
    expect(enlacesANotas(md), ['Lista de la compra', 'Recetas']);
    expect(direccionesWeb(md), ['https://example.com/a', 'https://docs.example.org']);
    expect(vistaPrevia(md), startsWith('Plan Ver Lista de la compra y Recetas.'));
    expect(vistaPrevia('~~a~~ <u>b</u> ==c== _d_'), 'a b c d');
    expect(nombreArchivo('Ideas: viaje/2027?'), 'Ideas viaje 2027.md');
    expect(nombreArchivo('   '), 'Nota.md');
    final n = Note(
        id: 'x', title: 'Mi nota', content: 'Hola\n', pinned: false,
        createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026), dirty: false, rev: 0);
    expect(contenidoMarkdown(n), '# Mi nota\n\nHola\n');
  });
}
