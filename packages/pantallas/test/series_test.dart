import 'package:datos/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

import 'calendario_test.dart' show abrir, evento;

void main() {
  setUpAll(prepararTiempo);

  testWidgets('festivos incluidos: se ven, se abren y se pueden ocultar', (tester) async {
    await abrir(tester);
    // Hoy es martes 8 de diciembre de 2026: Inmaculada Concepción.
    expect(find.text('Inmaculada Concepción'), findsWidgets);
    await tester.tap(find.text('Inmaculada Concepción').first);
    await asentar(tester);
    expect(find.textContaining('Festivo'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('calendarios')));
    await asentar(tester);
    final ver = find.byKey(const ValueKey('ver-$idFestivos'));
    await tester.ensureVisible(ver);
    await tester.tap(ver);
    await asentar(tester);
    await tester.tap(find.byTooltip('Cerrar'));
    await asentar(tester);
    expect(find.text('Inmaculada Concepción'), findsNothing);
    expect(find.text('Puente de la Inmaculada'), findsWidgets, reason: 'los eventos propios siguen');
    sinErrores(tester);
  });

  testWidgets('cambiar solo una repetición de un evento repetido', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Reunión de equipo').first);
    await asentar(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Reunión de equipo'), 'Reunión movida');
    await tester.tap(find.text('Hecho'));
    await asentar(tester);
    expect(find.text('¿A qué repeticiones se aplican los cambios?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('alcance-este')));
    await asentar(tester);
    final serie = await evento(tester, n, 'Reunión de equipo');
    expect(serie.excludedDates, Tiempo.hoy().iso);
    final suelto = await evento(tester, n, 'Reunión movida');
    expect([suelto.repeat, suelto.startAt], ['none', serie.startAt]);
    sinErrores(tester);
  });

  testWidgets('eliminar una serie entera la manda a Eliminados recientemente', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Reunión de equipo').first);
    await asentar(tester);
    await tester.tap(find.text('Eliminar'));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('alcance-todos')));
    await asentar(tester);
    expect(find.text('Reunión de equipo'), findsNothing);
    final borrados = await real(tester, () => n.eventos.papelera().first);
    expect(borrados.single.title, 'Reunión de equipo');
    await tester.tap(find.byKey(const ValueKey('calendarios')));
    await asentar(tester);
    await tester.tap(find.text('Eliminados recientemente'));
    await asentar(tester);
    await tester.tap(find.byTooltip('Recuperar'));
    await asentar(tester);
    expect(await real(tester, () => n.eventos.papelera().first), isEmpty);
    sinErrores(tester);
  });

  testWidgets('editor de un evento repetido en el iPhone (390 px) sin desbordes, con días concretos', (tester) async {
    final n = await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.text('Reunión de equipo').first);
    await asentar(tester);
    final rep = find.byKey(const ValueKey('elegir-repeticion'));
    await tester.ensureVisible(rep);
    await tester.tap(rep);
    await asentar(tester);
    await tester.tap(find.text('Días concretos…'));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('dia-3')));
    await tester.tap(find.text('Aceptar'));
    await asentar(tester);
    expect(find.text('Cada martes y miércoles'), findsOneWidget);
    await tester.tap(find.text('Hecho'));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('alcance-todos')));
    await asentar(tester);
    expect((await evento(tester, n, 'Reunión de equipo')).repeat, 'weekly:2,3');
    sinErrores(tester);
  });
}
