import 'package:datos/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';
import 'package:pantallas/src/recordatorios/inicio.dart' show InicioRecordatorios;
import 'package:pantallas/src/recordatorios/fila.dart';

import 'app_prueba.dart';

Future<void> ejemplos(Nucleo n) async {
  final r = n.recordatorios;
  final hoy = Tiempo.hoy();
  final casa = await r.crearLista('Casa', 4);
  final trabajo = await r.crearLista('Trabajo', 0);
  await r.crearLista('Viaje a Lisboa', 6);
  await r.crear(titulo: 'Comprar pan', lista: casa, fecha: hoy, hora: 18, minuto: 0);
  final informe = await r.crear(
      titulo: 'Enviar el informe trimestral al equipo de finanzas con las cifras revisadas',
      lista: trabajo,
      fecha: hoy.sumarDias(-1),
      hora: 9,
      minuto: 30,
      prioridad: 3);
  await r.crear(titulo: 'Revisar cifras', lista: trabajo, padre: informe);
  await r.crear(titulo: 'Adjuntar gráficos', lista: trabajo, padre: informe);
  await r.crear(titulo: 'Regar las plantas', lista: casa, fecha: hoy, repeticion: Repeticion.semanal);
  await r.crear(titulo: 'Llamar al dentista', lista: casa, fecha: hoy.sumarDias(2), hora: 11, minuto: 0, prioridad: 1, alarma: true);
  await r.crear(titulo: 'Reservar hotel', lista: trabajo, notas: 'Cerca del centro');
  final hecho = await r.crear(titulo: 'Pagar la luz', lista: casa);
  await r.completar(hecho, true);
}

void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  testWidgets('alta rápida crea "comprar pan mañana 18:00" con fecha y hora', (tester) async {
    pantalla(tester, ancho: 1440, alto: 900);
    final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
    await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios())));
    await asentar(tester);

    await tester.enterText(find.widgetWithText(TextField, 'Nuevo recordatorio'), 'comprar leche mañana 18:00');
    await tester.pump();
    expect(find.textContaining('Mañana, 18:00'), findsOneWidget, reason: 'vista previa de lo interpretado');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await asentar(tester);

    final todos = await real(tester, () => n.recordatorios.todos().first);
    final nuevo = todos.firstWhere((x) => x.title == 'comprar leche');
    expect(nuevo.dueAt, DateTime.utc(2026, 12, 9, 17), reason: '18:00 en Madrid = 17:00 UTC');
    expect(nuevo.listId, isNotNull, reason: 'va a la primera lista');
    sinErrores(tester);
  });

  testWidgets('completar desde la casilla marca el recordatorio y lo quita de Hoy', (tester) async {
    pantalla(tester, ancho: 1440, alto: 900);
    final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
    await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios())));
    await asentar(tester);

    expect(find.text('Comprar pan'), findsOneWidget);
    final casilla = find.descendant(
        of: find.ancestor(of: find.text('Comprar pan'), matching: find.byType(FilaRecordatorio)),
        matching: find.byType(Casilla));
    await tester.tap(casilla.first);
    await asentar(tester);

    expect(find.text('Comprar pan'), findsNothing);
    final todos = await real(tester, () => n.recordatorios.todos().first);
    expect(todos.firstWhere((x) => x.title == 'Comprar pan').completedAt, isNotNull);
  });

  testWidgets('el detalle guarda los cambios al cerrarse', (tester) async {
    pantalla(tester, ancho: 1440, alto: 900);
    final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
    await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios())));
    await asentar(tester);

    await tester.tap(find.text('Comprar pan'));
    await asentar(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Notas'), 'Integral');
    await tester.tap(find.text('Alta'));
    await tester.pump();
    final alarma = find.descendant(
        of: find.ancestor(of: find.text('Sonar como alarma'), matching: find.byType(Row)).first,
        matching: find.byType(Switch));
    await tester.ensureVisible(alarma);
    await tester.tap(alarma);
    await tester.pump();
    expect(find.textContaining('aunque el iPhone esté en silencio'), findsOneWidget);
    await tester.tap(find.text('Hecho'));
    await asentar(tester);

    final todos = await real(tester, () => n.recordatorios.todos().first);
    final r = todos.firstWhere((x) => x.title == 'Comprar pan');
    expect(r.notes, 'Integral');
    expect(r.priority, 3);
    expect(r.alarm, isTrue);
  });

  for (final oscuro in [false, true]) {
    final modo = oscuro ? 'oscuro' : 'claro';
    for (final (ancho, alto) in [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('pantallas a ${ancho.toInt()} px en $modo sin desbordes', (tester) async {
        pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
        final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
        await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios())));
        await asentar(tester);
        final nombre = '${ancho.toInt()}_$modo';
        sinErrores(tester);
        if (conCapturas) await capturar('recordatorios_${nombre}_1_inicio');

        if (ancho < 600) {
          await tester.tap(find.descendant(of: find.byType(IndexedStack), matching: find.text('Hoy')));
          await asentar(tester);
          sinErrores(tester);
          if (conCapturas) await capturar('recordatorios_${nombre}_2_hoy');
          await tester.tap(find.byTooltip('Volver'));
          await asentar(tester);
        }
        await tester.tap(find.text('Programados').last);
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('recordatorios_${nombre}_3_programados');

        await tester.tap(find.textContaining('Enviar el informe').first);
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('recordatorios_${nombre}_4_detalle');
      });
    }
  }

  group('deslizar', () {
    Future<Nucleo> abrirMovil(WidgetTester tester) async {
      pantalla(tester, ancho: 390, alto: 844);
      final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
      await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios())));
      await asentar(tester);
      await tester.tap(find.descendant(of: find.byType(IndexedStack), matching: find.text('Hoy')));
      await asentar(tester);
      return n;
    }

    Future<Reminder?> buscar(WidgetTester tester, Nucleo n, String t) async {
      final l = await real(tester, () => n.db.select(n.db.reminders).get());
      return l.where((r) => r.title == t).firstOrNull;
    }

    testWidgets('a la izquierda del todo elimina con animación y Deshacer lo recupera', (tester) async {
      final n = await abrirMovil(tester);
      await tester.drag(find.text('Comprar pan'), const Offset(-330, 0));
      await asentar(tester, vueltas: 6);
      expect((await buscar(tester, n, 'Comprar pan'))!.trashedAt, isNotNull);
      expect(find.text('Comprar pan'), findsNothing);
      expect(find.text('Recordatorio eliminado'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await asentar(tester);
      expect((await buscar(tester, n, 'Comprar pan'))!.trashedAt, isNull);
      expect(find.text('Comprar pan'), findsOneWidget);
      sinErrores(tester);
    });

    testWidgets('a la derecha del todo lo marca como hecho', (tester) async {
      final n = await abrirMovil(tester);
      await tester.drag(find.text('Comprar pan'), const Offset(330, 0));
      await asentar(tester);
      expect((await buscar(tester, n, 'Comprar pan'))!.completedAt, isNotNull);
      sinErrores(tester);
    });

    testWidgets('un poco a la izquierda muestra Detalles y Eliminar; Detalles abre el editor', (tester) async {
      await abrirMovil(tester);
      await tester.drag(find.text('Comprar pan'), const Offset(-110, 0));
      await asentar(tester);
      expect(find.text('Eliminar'), findsOneWidget);
      expect(find.text('Detalles'), findsOneWidget);
      if (conCapturas) await capturar('recordatorios_390_claro_deslizar');
      await tester.tap(find.text('Detalles'));
      await asentar(tester);
      expect(find.text('Prioridad'), findsOneWidget);
      sinErrores(tester);
    });
  });
}
