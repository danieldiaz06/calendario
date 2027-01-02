import 'package:diseno/diseno.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/src/notas/controlador.dart';
import 'package:pantallas/src/notas/imagenes.dart';
import 'package:pantallas/src/notas/imagenes_web.dart';
import 'package:pruebas/pruebas.dart';

import 'notas_mejoras_test.dart' show abrirReceta, foto;
import 'notas_test.dart' show abrir, contenido, controlador, cuerpo;

void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  testWidgets('galería: varias fotos, una debajo de otra, y aviso si una no se lee', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final antes = SelectorImagenes.galeria;
    SelectorImagenes.galeria = () async => [
          foto(ancho: 60, alto: 30),
          Uint8List.fromList([1, 2, 3]),
          foto(ancho: 40, alto: 40),
        ];
    addTearDown(() => SelectorImagenes.galeria = antes);
    final n = await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Todas las notas'));
    await asentar(tester);
    await abrirReceta(tester);
    await tester.tap(find.byKey(const ValueKey('adjuntar')));
    await asentar(tester);
    expect(find.text('Hacer una foto'), findsOneWidget);
    expect(find.text('Imagen de Archivos'), findsOneWidget);
    if (conCapturas) await capturar('imagenes_390_menu');
    await tester.tap(find.text('Fotos de la galería'));
    int cuantas() => 'data:image/'.allMatches(controlador(tester).markdown).length;
    for (var i = 0; i < 60 && cuantas() < 2; i++) {
      await asentar(tester, vueltas: 2);
    }
    await asentar(tester);
    expect(cuantas(), 2);
    expect(find.text('No se pudo leer una imagen'), findsOneWidget);
    expect(await contenido(tester, n, 'Receta de lentejas'), startsWith('1. Sofrito\n2. Lentejas\n'));
    await tester.pump(const Duration(seconds: 6));
    await asentar(tester);
    sinErrores(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  group('enlaces a imágenes', () {
    Future<ControladorNota> pegar(WidgetTester tester, String md, String url, {bool imagen = true}) async {
      final antes = ImagenesWeb.esImagen;
      ImagenesWeb.esImagen = (_) async => imagen;
      addTearDown(() => ImagenesWeb.esImagen = antes);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (m) async => m.method == 'Clipboard.getData' ? {'text': url} : null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final c = ControladorNota()..cargarMarkdown(md);
      addTearDown(c.dispose);
      c.selection = TextSelection.collapsed(offset: c.text.length);
      await Portapapeles.pegar(c);
      return c;
    }

    testWidgets('al pegar uno se ve la imagen y al deshacer vuelve el enlace', (tester) async {
      final c = await pegar(tester, 'hola\n', 'https://a.b/foto');
      expect(c.markdown.trimRight(), 'hola\n![](https://a.b/foto)');
      expect(c.selection, TextSelection.collapsed(offset: c.text.length));
      c.deshacer();
      expect(c.text, 'hola\nhttps://a.b/foto');
    });

    testWidgets('detrás de un texto, la imagen queda debajo', (tester) async {
      final c = await pegar(tester, 'mira: ', 'https://a.b/foto.png');
      expect(c.markdown, startsWith('mira:'));
      expect(c.markdown, contains('\n![](https://a.b/foto.png)'));
    });

    testWidgets('los demás enlaces y el código se quedan como están', (tester) async {
      expect((await pegar(tester, '', 'https://a.b/web', imagen: false)).text, 'https://a.b/web');
      expect((await pegar(tester, '```\nx \n```', 'https://a.b/f.png')).markdown, isNot(contains('![')));
    });

    test('si se sigue escribiendo mientras se averigua, no se toca', () {
      const url = 'https://a.b/f.png';
      final c = ControladorNota()..cargarMarkdown('$url y más');
      c.enlaceAImagen(0, url, url);
      expect(c.text, '$url y más');
      c.cargarMarkdown('$url\nabajo');
      c.selection = TextSelection.collapsed(offset: c.text.length - 2);
      c.enlaceAImagen(0, url, url);
      expect(c.markdown, startsWith('![]($url)\n'));
      expect(c.text.substring(c.selection.end), 'jo', reason: 'el cursor no se mueve de sitio');
    });

    test('direcciones y vista previa de una página', () {
      expect(soloDireccion(' https://a.b/c.png\n'), 'https://a.b/c.png');
      expect(soloDireccion('mira https://a.b'), isNull);
      expect(acabaComoImagen('https://a.b/c.JPG?w=2'), isTrue);
      expect(acabaComoImagen('https://a.b/png'), isFalse);
      final base = Uri.parse('https://a.b/pagina/');
      expect(imagenDePagina('<head><meta content="/i(1).jpg?a=1&amp;b=2" property="og:image"></head>', base),
          'https://a.b/i%281%29.jpg?a=1&b=2');
      expect(imagenDePagina("<meta name='twitter:image' content='https://c.d/x.png'>", base), 'https://c.d/x.png');
      expect(imagenDePagina('<meta property="og:title" content="x">', base), isNull);
    });
  });

  testWidgets('al pasar de pantalla, la de arriba tapa a la de debajo', (tester) async {
    await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Todas las notas'));
    await asentar(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await tester.pump();
    for (var i = 0; i < 20 && cuerpo.evaluate().isEmpty; i++) {
      await asentar(tester, vueltas: 1);
    }
    await asentar(tester);
    // A medio cerrar con el dedo: las dos pantallas están a la vista.
    final g = await tester.startGesture(const Offset(5, 400));
    await g.moveBy(const Offset(40, 0));
    await g.moveBy(const Offset(110, 0));
    await tester.pump();
    if (conCapturas) await capturar('transicion_390');
    final fondos = tester
        .widgetList<DecoratedBox>(find.ancestor(of: cuerpo, matching: find.byType(DecoratedBox)))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.boxShadow?.isNotEmpty ?? false);
    expect(fondos, isNotEmpty);
    for (final d in fondos) {
      expect(d.color, Paleta.claro.fondo);
      expect(d.color!.a, 1);
    }
    await g.up();
    await asentar(tester);
    sinErrores(tester);
  });
}
