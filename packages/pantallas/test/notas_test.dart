import 'package:datos/datos.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/src/notas/inicio.dart' show InicioNotas;
import 'package:flutter/rendering.dart';
import 'package:pantallas/src/notas/controlador.dart';
import 'package:pruebas/pruebas.dart';

import 'app_prueba.dart';

Future<void> ejemplos(Nucleo n) async {
  final r = n.notas;
  final personal = await r.crearCarpeta('Personal');
  await r.crearCarpeta('Trabajo');
  final compra = await r.crearNota(
      carpeta: personal,
      titulo: 'Lista de la compra',
      contenido: '- [x] Pan\n- [ ] Leche\n- [ ] Tomates\n- [ ] Café');
  await r.fijar(compra, true);
  await r.crearNota(
    carpeta: personal,
    titulo: 'Ideas para el viaje a Lisboa',
    contenido: '# Lisboa\n## Qué ver\n- Alfama y el **tranvía 28**\n- Belém\n\n> Reservar con tiempo.\n\n'
        'Ver también [[Lista de la compra]] y https://www.visitlisboa.com\n\n```\nvuelo IB3108 10:40\n```',
  );
  await r.crearNota(titulo: 'Receta de lentejas', contenido: '1. Sofrito\n2. Lentejas\n3. 40 minutos a fuego lento');
  final vieja = await r.crearNota(titulo: 'Borrador antiguo', contenido: 'Ya no sirve');
  await r.aPapelera(vieja);
}

Future<Nucleo> abrir(WidgetTester tester, {double ancho = 1440, double alto = 900, bool oscuro = false}) async {
  pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
  final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
  await tester.pumpWidget(envolver(n, const AppPrueba(InicioNotas())));
  await asentar(tester);
  return n;
}

Future<List<Note>> todas(WidgetTester tester, Nucleo n) => real(tester, () => n.db.select(n.db.notes).get());

Finder get cuerpo => find.byKey(const ValueKey('cuerpo'));
Finder get titulo => find.byKey(const ValueKey('titulo'));

ControladorNota controlador(WidgetTester tester) => tester.widget<TextField>(cuerpo).controller! as ControladorNota;

Future<String> contenido(WidgetTester tester, Nucleo n, String titulo) async =>
    (await todas(tester, n)).firstWhere((x) => x.title == titulo).content;

void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  testWidgets('crear una nota y guardado automático en Markdown', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.byTooltip('Nueva nota (Ctrl+N)'));
    await asentar(tester);
    await tester.enterText(titulo, 'Reunión');
    await tester.enterText(cuerpo, '- [ ] Preparar **orden del día**');
    await asentar(tester);
    final nota = (await todas(tester, n)).firstWhere((x) => x.title == 'Reunión');
    expect(nota.content, '- [ ] Preparar **orden del día**');
    expect(find.text('Reunión'), findsWidgets, reason: 'aparece en la lista');
  });

  testWidgets('menú "/" inserta un bloque con el teclado', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    await tester.enterText(cuerpo, 'Notas\n/tít');
    await tester.pump();
    expect(find.text('Subtítulo'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.enterText(cuerpo, '${controlador(tester).text}Ingredientes');
    await asentar(tester);
    expect(await contenido(tester, n, 'Receta de lentejas'), 'Notas\n### Ingredientes');
  });

  testWidgets('[[ sugiere notas y el enlace abre la nota', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    await tester.enterText(cuerpo, 'Ver [[Lis');
    await asentar(tester);
    await tester.tap(find.text('Lista de la compra').last);
    await asentar(tester);
    expect(controlador(tester).markdown, 'Ver [[Lista de la compra]]');
    expect(controlador(tester).text, 'Ver Lista de la compra', reason: 'los corchetes no se ven');
    await tester.tap(find.widgetWithText(ActionChip, 'Lista de la compra'));
    await asentar(tester);
    expect(tester.widget<TextField>(titulo).controller!.text, 'Lista de la compra');
  });

  testWidgets('búsqueda por texto, papelera y recuperar', (tester) async {
    final n = await abrir(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Buscar en título y texto'), 'tranvía');
    await asentar(tester);
    expect(find.text('Ideas para el viaje a Lisboa'), findsOneWidget);
    expect(find.text('Receta de lentejas'), findsNothing);
    await tester.tap(find.byTooltip('Borrar búsqueda'));
    await asentar(tester);

    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    await tester.tap(find.byTooltip('Eliminar'));
    await asentar(tester);
    expect((await todas(tester, n)).firstWhere((x) => x.title == 'Receta de lentejas').trashedAt, isNotNull);

    await tester.tap(find.text('Papelera'));
    await asentar(tester);
    expect(find.text('Receta de lentejas'), findsOneWidget);
    expect(find.text('Borrador antiguo'), findsOneWidget);
    expect(find.textContaining('Se elimina en'), findsWidgets);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    await tester.tap(find.text('Recuperar'));
    await asentar(tester);
    expect((await todas(tester, n)).firstWhere((x) => x.title == 'Receta de lentejas').trashedAt, isNull);
  });

  testWidgets('una nota nueva que se deja vacía no se guarda', (tester) async {
    final n = await abrir(tester);
    final antes = (await todas(tester, n)).where((x) => x.deletedAt == null).length;
    await tester.tap(find.byTooltip('Nueva nota (Ctrl+N)'));
    await asentar(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    expect((await todas(tester, n)).where((x) => x.deletedAt == null).length, antes);
  });

  for (final oscuro in [false, true]) {
    final modo = oscuro ? 'oscuro' : 'claro';
    for (final (ancho, alto) in [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('pantallas a ${ancho.toInt()} px en $modo sin desbordes', (tester) async {
        await abrir(tester, ancho: ancho, alto: alto, oscuro: oscuro);
        final nombre = '${ancho.toInt()}_$modo';
        sinErrores(tester);
        if (conCapturas) await capturar('notas_${nombre}_1_inicio');
        if (ancho < 600) {
          await tester.tap(find.text('Todas las notas'));
          await asentar(tester);
          sinErrores(tester);
          if (conCapturas) await capturar('notas_${nombre}_2_lista');
        }
        await tester.tap(find.text('Ideas para el viaje a Lisboa'));
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('notas_${nombre}_3_nota');
        final c = controlador(tester);
        await tester.enterText(cuerpo, '${c.text}\n/');
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('notas_${nombre}_4_menu');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await asentar(tester);
      });
    }
  }

  testWidgets('deslizar: a la derecha fija, a la izquierda manda a la papelera con Deshacer', (tester) async {
    final n = await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Todas las notas'));
    await asentar(tester);
    Future<Note> nota(String t) async => (await todas(tester, n)).firstWhere((x) => x.title == t);

    await tester.drag(find.text('Receta de lentejas'), const Offset(330, 0));
    await asentar(tester);
    expect((await nota('Receta de lentejas')).pinned, isTrue);

    await tester.drag(find.text('Receta de lentejas'), const Offset(-330, 0));
    await asentar(tester, vueltas: 6);
    expect((await nota('Receta de lentejas')).trashedAt, isNotNull);
    expect(find.text('Receta de lentejas'), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await asentar(tester);
    expect((await nota('Receta de lentejas')).trashedAt, isNull);
    sinErrores(tester);
  });

  testWidgets('se escribe sin ver Markdown y se guarda en Markdown', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Ideas para el viaje a Lisboa'));
    await asentar(tester);
    final c = controlador(tester);
    expect(c.text.contains('**'), isFalse);
    expect(c.text.contains('#'), isFalse);
    expect(c.text, contains('Alfama y el tranvía 28'));
    // Sin tocar nada, el Markdown queda igual.
    expect(c.markdown, (await todas(tester, n)).firstWhere((x) => x.title.startsWith('Ideas')).content);
  });

  testWidgets('Aa: panel Formato con negrita, título y listas', (tester) async {
    final n = await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Todas las notas'));
    await asentar(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    final c = controlador(tester);
    final i = c.text.indexOf('Sofrito');
    c.selection = TextSelection(baseOffset: i, extentOffset: i + 'Sofrito'.length);
    await tester.tap(find.byKey(const ValueKey('abrir-formato')));
    await asentar(tester);
    expect(find.byKey(const ValueKey('panel-formato')), findsOneWidget);
    expect(find.text('Formato'), findsOneWidget);
    if (conCapturas) await capturar('notas_390_claro_5_formato');
    await tester.tap(find.byKey(const ValueKey('formato-negrita')));
    await asentar(tester);
    expect(await contenido(tester, n, 'Receta de lentejas'), '1. **Sofrito**\n2. Lentejas\n3. 40 minutos a fuego lento');
    await tester.tap(find.byKey(const ValueKey('parrafo-titulo')));
    await asentar(tester);
    expect(await contenido(tester, n, 'Receta de lentejas'), '# **Sofrito**\n1. Lentejas\n2. 40 minutos a fuego lento');
    await tester.tap(find.byKey(const ValueKey('lista-tareas')));
    await asentar(tester);
    expect(await contenido(tester, n, 'Receta de lentejas'), '- [ ] **Sofrito**\n1. Lentejas\n2. 40 minutos a fuego lento');
    await tester.tap(find.byKey(const ValueKey('cerrar-formato')));
    await asentar(tester);
    expect(find.byKey(const ValueKey('panel-formato')), findsNothing);
    sinErrores(tester);
  });

  testWidgets('tocar el círculo marca la tarea; Intro sigue la lista; deshacer', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Lista de la compra').first);
    await asentar(tester);
    await tester.tapAt(tester.getCenter(find.bySemanticsLabel('Marcar como hecha').first));
    await asentar(tester);
    expect(await contenido(tester, n, 'Lista de la compra'), '- [x] Pan\n- [x] Leche\n- [ ] Tomates\n- [ ] Café');
    await tester.enterText(cuerpo, '${controlador(tester).text}\nYogur');
    await asentar(tester);
    expect(await contenido(tester, n, 'Lista de la compra'),
        '- [x] Pan\n- [x] Leche\n- [ ] Tomates\n- [ ] Café\n- [ ] Yogur');
    await tester.tap(find.byKey(const ValueKey('deshacer')));
    await asentar(tester);
    expect(await contenido(tester, n, 'Lista de la compra'), '- [x] Pan\n- [x] Leche\n- [ ] Tomates\n- [ ] Café');
  });

  testWidgets('escribir "- " al empezar una línea la convierte en lista', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.byTooltip('Nueva nota (Ctrl+N)'));
    await asentar(tester);
    await tester.enterText(titulo, 'Prueba');
    final c = controlador(tester);
    for (final t in ['Hola', '\n', '-', ' ', 'x']) {
      final antes = c.text;
      c.value = TextEditingValue(text: '$antes$t', selection: TextSelection.collapsed(offset: antes.length + t.length));
    }
    await asentar(tester);
    expect(await contenido(tester, n, 'Prueba'), 'Hola\n- x');
  });

  testWidgets('iPhone: deslizar desde el borde cierra la nota y vuelve a la lista', (tester) async {
    await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Todas las notas'));
    await asentar(tester);
    await tester.tap(find.text('Receta de lentejas'));
    await asentar(tester);
    expect(cuerpo, findsOneWidget);
    await tester.timedDragFrom(const Offset(4, 400), const Offset(300, 0), const Duration(milliseconds: 200));
    await asentar(tester);
    expect(cuerpo, findsNothing);
    expect(find.text('Receta de lentejas'), findsOneWidget, reason: 'vuelve a la lista de notas');
    await tester.timedDragFrom(const Offset(4, 400), const Offset(300, 0), const Duration(milliseconds: 200));
    await asentar(tester);
    expect(find.text('Todas las notas'), findsOneWidget, reason: 'y otra vez, a las carpetas');
    sinErrores(tester);
  });

  testWidgets('listas numeradas de 10 o más: el número se ve entero', (tester) async {
    final n = await abrir(tester, oscuro: true);
    await tester.tap(find.byTooltip('Nueva nota (Ctrl+N)'));
    await asentar(tester);
    await tester.enterText(titulo, 'Palabros');
    controlador(tester).cargarMarkdown([for (var i = 1; i <= 13; i++) '$i. palabra $i'].join('\n'));
    await asentar(tester);
    for (final t in ['9.', '10.', '13.']) {
      final f = find.text(t);
      expect(f, findsOneWidget);
      final r = tester.renderObject<RenderParagraph>(f);
      expect(r.didExceedMaxLines, isFalse, reason: '"$t" cabe en su sitio');
      expect(r.size.width, greaterThanOrEqualTo(r.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: '"$t" no se corta');
    }
    // Los números terminan en la misma columna.
    expect(tester.getTopRight(find.text('9.')).dx, closeTo(tester.getTopRight(find.text('13.')).dx, 0.5));
    if (conCapturas) await capturar('notas_1440_oscuro_5_numerada');
    sinErrores(tester);
    expect(n, isNotNull);
  });
}
