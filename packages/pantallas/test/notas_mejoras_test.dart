

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/src/notas/controlador.dart';
import 'package:pantallas/src/notas/documento.dart';
import 'package:pantallas/src/notas/imagenes.dart';
import 'package:pruebas/pruebas.dart';

import 'notas_test.dart' show abrir, contenido, controlador, cuerpo;

Uint8List foto({int ancho = 2400, int alto = 1200}) {
  final i = img.Image(width: ancho, height: alto);
  for (final p in i) {
    p.setRgb(p.x % 256, p.y % 256, (p.x + p.y) % 256);
  }
  return img.encodePng(i);
}

Future<void> abrirReceta(WidgetTester tester) async {
  await tester.tap(find.text('Receta de lentejas'));
  await asentar(tester);
}

void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  group('color de la letra', () {
    test('se guarda en Markdown y se lee igual, también con otros formatos', () {
      for (final md in [
        'hola <span style="color:#ff453a">rojo</span> fin',
        '<span style="color:#0a84ff">**azul** y _más_</span>',
        '**a** <span style="color:#30d158">**b**</span> c',
        '- [ ] <span style="color:#0a84ff">[[Nota]]</span>',
      ]) {
        final d = Documento.desdeMarkdown(md);
        expect(d.texto.contains('span'), isFalse);
        expect(d.aMarkdown(), md);
      }
    });

    testWidgets('en el móvil, desde la barra de encima del teclado', (tester) async {
      final n = await abrir(tester, ancho: 390, alto: 844);
      await tester.tap(find.text('Todas las notas'));
      await asentar(tester);
      await abrirReceta(tester);
      expect(find.byKey(const ValueKey('barra-negrita')), findsNothing);
      await tester.showKeyboard(cuerpo);
      await asentar(tester);
      expect(find.byKey(const ValueKey('barra-negrita')), findsOneWidget, reason: 'opciones desplegadas al escribir');
      final c = controlador(tester);
      final i = c.text.indexOf('Sofrito');
      c.selection = TextSelection(baseOffset: i, extentOffset: i + 7);
      await tester.tap(find.byKey(const ValueKey('barra-color')));
      await asentar(tester);
      if (conCapturas) await capturar('mejoras_390_barra');
      await tester.tap(find.byKey(const ValueKey('color-ff453a')));
      await asentar(tester);
      expect(await contenido(tester, n, 'Receta de lentejas'), startsWith('1. <span style="color:#ff453a">Sofrito</span>\n'));
      c.selection = TextSelection(baseOffset: i, extentOffset: i + 7);
      await tester.tap(find.byKey(const ValueKey('barra-negrita')));
      await asentar(tester);
      if (conCapturas) await capturar('mejoras_390_color');
      await tester.tap(find.byKey(const ValueKey('barra-color')));
      await asentar(tester);
      await tester.tap(find.byKey(const ValueKey('color-normal')));
      await asentar(tester);
      expect(await contenido(tester, n, 'Receta de lentejas'), startsWith('1. **Sofrito**\n'));
      sinErrores(tester);
    });
  });

  group('teclas', () {
    testWidgets('con la tecla Windows atascada se siguen escribiendo c, v, x, z…', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await abrir(tester);
      await abrirReceta(tester);
      await tester.tap(cuerpo);
      await tester.pump();
      await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
      for (final t in 'cxvzybiunf'.split('')) {
        final tecla = LogicalKeyboardKey(t.codeUnitAt(0));
        expect(await simulateKeyDownEvent(tecla), isFalse, reason: '«$t» debe llegar al texto');
        await simulateKeyUpEvent(tecla);
      }
      // Al cambiar de ventana se suelta.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(HardwareKeyboard.instance.isMetaPressed, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('en el ordenador, los botones no le quitan el cursor al texto', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await abrir(tester);
      await abrirReceta(tester);
      await tester.tap(cuerpo, kind: PointerDeviceKind.mouse);
      await asentar(tester);
      bool foco() => tester.widget<TextField>(cuerpo).focusNode!.hasFocus;
      expect(foco(), isTrue);
      controlador(tester).pegar('x');
      await tester.pump();
      for (final b in [
        find.byKey(const ValueKey('deshacer')),
        find.byTooltip('Fijar'),
        find.byTooltip('Negrita (Ctrl+B)'),
        find.byKey(const ValueKey('abrir-formato')),
        find.byKey(const ValueKey('formato-cursiva')),
        find.byTooltip('Color de la letra'),
      ]) {
        await tester.tap(b, kind: PointerDeviceKind.mouse);
        await asentar(tester);
        expect(foco(), isTrue, reason: '$b');
      }
      if (conCapturas) await capturar('mejoras_1440_formato');
      sinErrores(tester);
      debugDefaultTargetPlatformOverride = null;
    });

    test('ninguna tecla se pierde en ningún sitio de la nota', () {
      const md = '# Título\ntexto **negrita** y [web](https://a.b)\n- uno\n- [ ] tarea\n\n> cita\n---\n'
          '![f](https://a.b/c.png)\n```\ncódigo\n```\n1. fin\n<span style="color:#ff453a">rojo</span>';
      final c = ControladorNota();
      const teclas = 'aáeñzxcvbynmiu0189 .,;:-_/\\*#+<>[]()"\'!¿?@€`~=|';
      c.cargarMarkdown(md);
      final largo = c.text.length;
      String limpio(String s) => s.replaceAll(marca, '').replaceAll('\n', '');
      for (var o = 0; o <= largo; o++) {
        for (final t in teclas.split('')) {
          c.cargarMarkdown(md);
          c.selection = TextSelection.collapsed(offset: o);
          final p = c.selection.baseOffset;
          final antes = c.text;
          c.value = TextEditingValue(
              text: antes.replaceRange(p, p, t), selection: TextSelection.collapsed(offset: p + 1));
          expect(limpio(c.text), limpio(antes.replaceRange(p, p, t)), reason: 'tecla «$t» en $o');
          expect(c.text[c.selection.baseOffset - 1], t, reason: 'cursor tras «$t» en $o');
        }
      }
    });
  });

  group('imágenes', () {
    test('se reducen y se vuelven a leer', () {
      final url = reducirImagen(foto())!;
      expect(url, startsWith('data:image/'));
      final b = bytesDeDatos(url)!;
      expect(b.length, lessThanOrEqualTo(600 * 1024));
      final i = img.decodeImage(b)!;
      expect(i.width, lessThanOrEqualTo(1600));
      expect(i.width / i.height, closeTo(2, 0.02));
      expect(reducirImagen(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });

    test('DIB del portapapeles de 32 bits con alfa a cero: se ve opaco', () {
      final bmp = ByteData(40 + 4 * 4)
        ..setUint32(0, 40, Endian.little)
        ..setInt32(4, 2, Endian.little)
        ..setInt32(8, 2, Endian.little)
        ..setUint16(12, 1, Endian.little)
        ..setUint16(14, 32, Endian.little);
      for (var i = 0; i < 4; i++) {
        bmp.setUint8(40 + i * 4 + 2, 200);
      }
      final i = img.decodeImage(bmpDeDib(bmp.buffer.asUint8List())!)!;
      expect((i.width, i.height), (2, 2));
      expect(i.getPixel(0, 0).r, 200);
      expect(i.getPixel(0, 0).a, 255);
    });

    testWidgets('Ctrl+V pega la imagen en la nota y se guarda', (tester) async {
      final png = foto(ancho: 300, alto: 150);
      Portapapeles.leerImagen = () async => png;
      addTearDown(() => Portapapeles.leerImagen = imagenDelPortapapeles);
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (m) async => null); // sin texto
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final n = await abrir(tester);
      await abrirReceta(tester);
      await tester.tap(cuerpo);
      await tester.pump();
      await simulateKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await simulateKeyDownEvent(LogicalKeyboardKey.keyV);
      await simulateKeyUpEvent(LogicalKeyboardKey.keyV);
      await simulateKeyUpEvent(LogicalKeyboardKey.controlLeft);
      for (var i = 0; i < 40 && !controlador(tester).markdown.contains('data:image/'); i++) {
        await asentar(tester, vueltas: 2);
      }
      await asentar(tester, vueltas: 6);
      expect(await contenido(tester, n, 'Receta de lentejas'), contains('![](data:image/'));
      expect(find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage), findsOneWidget);
      // Debajo de lo que había escrito, sin taparlo.
      final foto1 = tester.getRect(find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage));
      expect(foto1.top, greaterThan(tester.getTopLeft(cuerpo).dy + 60));
      expect(foto1.bottom, lessThanOrEqualTo(tester.getBottomLeft(cuerpo).dy));
      expect(foto1.size, const Size(300, 150));
      expect(tester.getBottomLeft(cuerpo).dy - foto1.bottom, lessThan(60), reason: 'sin hueco debajo');
      // El cursor no se sale del texto y se sigue escribiendo debajo.
      final c = controlador(tester);
      for (final t in [LogicalKeyboardKey.end, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight]) {
        await tester.sendKeyEvent(t);
        await tester.pump();
        expect(c.selection, TextSelection.collapsed(offset: c.text.length));
      }
      if (conCapturas) {
        await tester.runAsync(() => precacheImage(
            tester.widget<Image>(find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage)).image,
            tester.element(cuerpo)));
        await tester.pump();
        await capturar('mejoras_1440_imagen');
      }
      // Lo que solo aparece dentro de la imagen no sale al buscar.
      final dentro = controlador(tester).markdown.split('base64,')[1].substring(20, 26);
      final halladas = await real(tester, () => n.notas.notas(busqueda: dentro).first);
      expect(halladas, isEmpty);
      sinErrores(tester);
    });
  });

  testWidgets('el aviso de la papelera se quita solo', (tester) async {
    await abrir(tester);
    await abrirReceta(tester);
    await tester.tap(find.byTooltip('Eliminar'));
    await asentar(tester);
    expect(find.text('Nota movida a la papelera'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Nota movida a la papelera'), findsNothing);
  });
}
