import 'package:pantallas/src/calendario/inicio.dart' show InicioCalendario;
import 'package:pantallas/src/calendario/comun.dart';
import 'package:pantallas/src/calendario/mes.dart';
import 'package:pantallas/src/calendario/meses.dart';
import 'package:pantallas/src/calendario/rejilla.dart';
import 'package:datos/datos.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

import 'app_prueba.dart';

/// Semana del martes 8 de diciembre de 2026 (empieza el lunes 7).
Future<void> ejemplos(Nucleo n) async {
  final e = n.eventos;
  final hoy = Tiempo.hoy();
  DateTime a(Fecha f, int h, [int m = 0]) => f.aLas(h, m);
  await e.crear(titulo: 'Reunión de equipo', todoElDia: false, inicio: a(hoy, 9, 30), fin: a(hoy, 10, 30),
      lugar: 'Sala 2', color: 0, repeticion: Repeticion.semanal, avisoMinutos: 10);
  await e.crear(titulo: 'Comida con Ana', todoElDia: false, inicio: a(hoy, 14), fin: a(hoy, 15, 30), color: 4,
      lugar: 'La Tasca');
  await e.crear(titulo: 'Llamada proveedor', todoElDia: false, inicio: a(hoy, 14, 30), fin: a(hoy, 15), color: 2);
  await e.crear(titulo: 'Gimnasio', todoElDia: false, inicio: a(hoy.sumarDias(1), 19), fin: a(hoy.sumarDias(1), 20),
      color: 6, repeticion: Repeticion.semanal);
  await e.crear(titulo: 'Puente de la Inmaculada', todoElDia: true, fechaInicio: hoy, fechaFin: hoy, color: 3);
  await e.crear(titulo: 'Viaje a Lisboa', todoElDia: true, fechaInicio: hoy.sumarDias(3), fechaFin: hoy.sumarDias(5),
      color: 5);
  await e.crear(titulo: 'Dentista', todoElDia: false, inicio: a(hoy.sumarDias(2), 11), fin: a(hoy.sumarDias(2), 12),
      color: 1);
  final r = n.recordatorios;
  final casa = await r.crearLista('Casa', 4);
  await r.crear(titulo: 'Comprar pan', lista: casa, fecha: hoy, hora: 18, minuto: 0);
  await r.crear(titulo: 'Regar las plantas', lista: casa, fecha: hoy);
}

Future<Nucleo> abrir(WidgetTester tester, {double ancho = 1440, double alto = 900, bool oscuro = false}) async {
  pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
  final n = await nucleoDePrueba(tester, tablasAgenda, datos: ejemplos);
  await tester.pumpWidget(envolver(n, const AppPrueba(InicioCalendario())));
  await asentar(tester);
  return n;
}

Future<Event> evento(WidgetTester tester, Nucleo n, String titulo) async =>
    (await real(tester, () => n.eventos.todos().first)).firstWhere((e) => e.title == titulo);

void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  test('eventos que coinciden: siempre uno encima de otro con sangría', () {
    final hoy = Tiempo.hoy();
    Event ev(String id, int h1, int m1, int h2, int m2) => Event(
        id: id, title: id, location: '', notes: '', color: 0, allDay: false, repeat: 'none', alarm: false, excludedDates: '',
        startAt: hoy.aLas(h1, m1), endAt: hoy.aLas(h2, m2),
        createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026), dirty: false, rev: 0);
    final ocs = RepoEventos.expandir(
        [ev('a', 14, 0, 15, 30), ev('d', 14, 10, 15, 0), ev('b', 14, 30, 15, 0), ev('c', 16, 0, 17, 0), ev('e', 9, 0, 11, 0),
         ev('f', 10, 0, 10, 30), ev('g', 19, 30, 20, 30), ev('h', 19, 30, 20, 0)],
        hoy,
        hoy);
    final r = {for (final x in colocar(ocs, hoy)) x.o.evento.id: x};
    // d empieza 10 min después que a: encima con sangría, sin columnas.
    expect((r['a']!.nivel, r['a']!.izquierda), (0, 0.0));
    expect((r['d']!.nivel, r['d']!.izquierda), (1, 0.14));
    // b tapa a a y a d: una sangría más que d.
    expect(r['b']!.nivel, 2);
    expect(r['b']!.izquierda, closeTo(0.28, 1e-9));
    // f empieza una hora después que e: encima con la sangría normal.
    expect((r['f']!.nivel, r['f']!.izquierda), (1, 0.14));
    // g y h empiezan a la vez: el largo debajo, el corto encima.
    expect((r['g']!.nivel, r['g']!.izquierda), (0, 0.0));
    expect((r['h']!.nivel, r['h']!.izquierda), (1, 0.14));
    expect((r['c']!.nivel, r['c']!.izquierda), (0, 0.0), reason: 'no se solapa: todo el ancho');
  });

  testWidgets('la semana empieza en lunes y muestra eventos y recordatorios con fecha', (tester) async {
    await abrir(tester);
    expect(find.text('Reunión de equipo'), findsWidgets);
    expect(find.textContaining('Comprar pan'), findsWidgets);
    final dias = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).whereType<String>().toList();
    expect(dias.indexOf('lun'), lessThan(dias.indexOf('dom')));
    sinErrores(tester);
  });

  testWidgets('completar un recordatorio desde el calendario', (tester) async {
    final n = await abrir(tester);
    final casilla = find.ancestor(of: find.text('18:00 Comprar pan'), matching: find.byType(ChipRecordatorio));
    await tester.tap(find.descendant(of: casilla.first, matching: find.byType(CasillaRecordatorio)));
    await asentar(tester);
    final r = (await real(tester, () => n.recordatorios.todos().first)).firstWhere((x) => x.title == 'Comprar pan');
    expect(r.completedAt, isNotNull);
  });

  testWidgets('arrastrar un evento lo mueve 1 hora y 1 día', (tester) async {
    final n = await abrir(tester);
    final antes = await evento(tester, n, 'Dentista');
    final rejilla = tester.getSize(find.byType(VistaRejilla));
    final anchoDia = (rejilla.width - 68) / 7;
    await tester.drag(find.descendant(of: find.byType(VistaRejilla), matching: find.text('Dentista')),
        Offset(anchoDia, 64), kind: PointerDeviceKind.mouse);
    await asentar(tester);
    final despues = await evento(tester, n, 'Dentista');
    expect(despues.startAt!.difference(antes.startAt!), const Duration(days: 1, hours: 1));
    expect(despues.endAt!.difference(despues.startAt!), const Duration(hours: 1), reason: 'conserva la duración');
  });

  testWidgets('estirar un evento por abajo cambia la hora de fin', (tester) async {
    final n = await abrir(tester);
    final antes = await evento(tester, n, 'Dentista');
    final bloque = tester.getRect(find.ancestor(of: find.text('Dentista'), matching: find.byType(BloqueEvento)));
    await tester.dragFrom(Offset(bloque.center.dx, bloque.bottom - 1), const Offset(0, 32), kind: PointerDeviceKind.mouse);
    await asentar(tester);
    final despues = await evento(tester, n, 'Dentista');
    expect(despues.startAt, antes.startAt);
    expect(despues.endAt!.difference(antes.endAt!), const Duration(minutes: 30));
  });

  testWidgets('crear un evento con el panel', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.byTooltip('Nuevo evento (Ctrl+N)'));
    await asentar(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Nuevo evento'), 'Cena');
    await tester.enterText(find.widgetWithText(TextField, 'Lugar'), 'Casa de Luis');
    final alarma = find.descendant(
        of: find.ancestor(of: find.text('Sonar como alarma'), matching: find.byType(Row)).first,
        matching: find.byType(Switch));
    await tester.ensureVisible(alarma);
    await tester.tap(alarma);
    await tester.pump();
    await tester.tap(find.text('Añadir'));
    await asentar(tester);
    final e = await evento(tester, n, 'Cena');
    expect(e.location, 'Casa de Luis');
    expect(e.alertMinutes, 10);
    expect(e.alarm, isTrue);
    expect(find.text('Cena'), findsWidgets);
  });

  testWidgets('en la vista de mes se arrastra un evento a otro día', (tester) async {
    final n = await abrir(tester);
    await tester.tap(find.text('Mes'));
    await asentar(tester);
    final antes = await evento(tester, n, 'Dentista');
    final origen = tester.getCenter(find.textContaining('Dentista').first);
    final destino = tester.getCenter(find.descendant(of: find.byType(VistaMes), matching: find.text('17')));
    final g = await tester.startGesture(origen);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveTo(origen + const Offset(10, 10));
    await tester.pump();
    await g.moveTo(destino);
    await tester.pump();
    await g.up();
    await asentar(tester);
    final despues = await evento(tester, n, 'Dentista');
    expect(Fecha.deInstante(despues.startAt!).diasHasta(Fecha.deInstante(antes.startAt!)), -7);
  });

  for (final oscuro in [false, true]) {
    final modo = oscuro ? 'oscuro' : 'claro';
    testWidgets('pantallas a 1440 px en $modo sin desbordes', (tester) async {
      await abrir(tester, ancho: 1440, alto: 900, oscuro: oscuro);
      final nombre = '1440_$modo';
      sinErrores(tester);
      if (conCapturas) await capturar('calendario_${nombre}_1_semana');
      for (final (vista, n) in [('Día', 2), ('Mes', 3), ('Año', 4), ('Lista', 5)]) {
        await tester.tap(find.text(vista));
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('calendario_${nombre}_${n}_${vista.toLowerCase()}');
      }
      await tester.tap(find.text('Año'));
      await asentar(tester);
      await tester.tap(find.byKey(const ValueKey('mes-mini-2026-12-01')));
      await asentar(tester);
      expect(find.byType(VistaMes), findsOneWidget, reason: 'tocar un mes en el año lo abre');
      await tester.tap(find.widgetWithText(TextButton, 'Hoy'));
      await asentar(tester);
      await tester.tap(find.text('Semana'));
      await asentar(tester);
      await tester.tap(find.text('Comida con Ana').last);
      await asentar(tester);
      sinErrores(tester);
      if (conCapturas) await capturar('calendario_${nombre}_6_evento');
    });

    testWidgets('iPhone en $modo: día, varios días, lista, mes y año sin desbordes', (tester) async {
      await abrir(tester, ancho: 390, alto: 844, oscuro: oscuro);
      final nombre = '390_$modo';
      Future<void> foto(String n) async {
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('calendario_${nombre}_$n');
      }

      expect(find.text('Comida con Ana'), findsWidgets, reason: 'se abre en el día de hoy');
      await foto('1_dia');
      Future<void> elegir(String menu, String opcion) async {
        await tester.tap(find.byKey(ValueKey(menu)));
        await asentar(tester);
        await tester.tap(find.text(opcion).last);
        await asentar(tester);
      }

      await elegir('vista-dia', 'Varios días');
      expect(find.text('Gimnasio'), findsWidgets, reason: 'mañana también se ve');
      await foto('2_varios');
      await elegir('vista-dia', 'Lista');
      expect(find.text('Viaje a Lisboa'), findsWidgets);
      await foto('3_lista');
      await elegir('vista-dia', 'Un día');

      await tester.tap(find.byTooltip('Volver'));
      await foto('4_mes');
      expect(find.text('Diciembre'), findsWidgets);
      await elegir('estilo-mes', 'Detalles');
      expect(find.text('Dentista'), findsWidgets);
      await foto('5_mes_detalles');
      await elegir('estilo-mes', 'Lista');
      await foto('6_mes_lista');
      await elegir('estilo-mes', 'Compacta');

      await tester.tap(find.byTooltip('Volver'));
      await foto('7_anio');
      await tester.tap(find.byKey(const ValueKey('mes-mini-2026-12-01')));
      await asentar(tester);
      await tester.tap(find.byKey(ValueKey('dia-${Tiempo.hoy().sumarDias(2).iso}')));
      await asentar(tester);
      expect(find.text('Dentista'), findsWidgets, reason: 'tocar un día abre ese día');
      await tester.tap(find.text('Dentista').last);
      await foto('8_evento');
    });
  }

  testWidgets('iPhone: deslizar desde el borde izquierdo vuelve al mes y luego al año', (tester) async {
    await abrir(tester, ancho: 390, alto: 844);
    expect(find.byType(VistaRejilla), findsOneWidget);
    await tester.timedDragFrom(const Offset(4, 500), const Offset(300, 0), const Duration(milliseconds: 200));
    await asentar(tester);
    expect(find.byType(VistaRejilla), findsNothing);
    expect(find.text('2026'), findsWidgets, reason: 'la barra del mes vuelve a "2026"');
    await tester.timedDragFrom(const Offset(4, 500), const Offset(300, 0), const Duration(milliseconds: 200));
    await asentar(tester);
    expect(find.byKey(const ValueKey('volver-nivel')), findsNothing, reason: 'el año es el primer nivel');
    sinErrores(tester);
  });

  testWidgets('iPhone: «Hoy» vuelve al mes actual aunque te hayas ido lejos', (tester) async {
    await abrir(tester, ancho: 390, alto: 844);
    await tester.tap(find.byTooltip('Volver'));
    await asentar(tester);
    final hoy = Tiempo.hoy();
    final mesActual = find.byKey(ValueKey('mes-${hoy.inicioMes.iso}'));
    expect(mesActual, findsOneWidget);
    // Bajar unos cuantos meses.
    for (var i = 0; i < 6; i++) {
      await tester.fling(
          find.descendant(of: find.byType(MesesContinuos), matching: find.byType(CustomScrollView)), const Offset(0, -900), 3000);
      await asentar(tester);
    }
    expect(mesActual, findsNothing, reason: 'el mes actual ya no se ve');
    await tester.tap(find.byKey(const ValueKey('boton-hoy')));
    await asentar(tester);
    expect(mesActual, findsOneWidget, reason: 'vuelve al mes de hoy');
    sinErrores(tester);
  });

  testWidgets('iPhone: deslizar el día a la izquierda pasa al día siguiente', (tester) async {
    await abrir(tester, ancho: 390, alto: 844);
    final hoy = Tiempo.hoy();
    expect(find.text(diaConAnio(hoy)), findsOneWidget);
    await tester.fling(find.byType(VistaRejilla), const Offset(-200, 0), 800);
    await asentar(tester);
    expect(find.text(diaConAnio(hoy.sumarDias(1))), findsOneWidget);
  });

  group('calendarios', () {
    testWidgets('crear un calendario y ocultarlo esconde sus eventos', (tester) async {
      final n = await abrir(tester);
      await tester.tap(find.byKey(const ValueKey('calendarios')));
      await asentar(tester);
      await tester.tap(find.byKey(const ValueKey('nuevo-calendario')));
      await asentar(tester);
      await tester.enterText(find.byType(TextField).last, 'Universidad');
      await tester.tap(find.text('Crear'));
      await asentar(tester);
      final cal = (await real(tester, () => n.eventos.calendarios().first)).single;
      expect(cal.name, 'Universidad');
      if (conCapturas) await capturar('calendario_1440_claro_calendarios');
      await tester.tap(find.byTooltip('Cerrar'));
      await asentar(tester);

      final hoy = Tiempo.hoy();
      await real(tester, () => n.eventos.crear(
          titulo: 'Clase de Cálculo', todoElDia: false, inicio: hoy.aLas(12, 0), fin: hoy.aLas(13, 0), calendario: cal.id));
      await asentar(tester);
      expect(find.text('Clase de Cálculo'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('calendarios')));
      await asentar(tester);
      await tester.tap(find.byKey(ValueKey('ver-${cal.id}')));
      await asentar(tester);
      await tester.tap(find.byTooltip('Cerrar'));
      await asentar(tester);
      expect(find.text('Clase de Cálculo'), findsNothing);
      expect(find.text('Reunión de equipo'), findsWidgets, reason: 'los eventos sin calendario siguen');
      sinErrores(tester);
    });

    testWidgets('el editor permite elegir calendario y toma su color', (tester) async {
      final n = await abrir(tester);
      final ent = await real(tester, () => n.eventos.crearCalendario('Entrenos', 4));
      await asentar(tester);
      await tester.tap(find.byTooltip('Nuevo evento (Ctrl+N)'));
      await asentar(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Nuevo evento'), 'Pádel');
      final selector = find.byKey(const ValueKey('elegir-calendario'));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await asentar(tester);
      await tester.tap(find.text('Entrenos').last);
      await asentar(tester);
      expect(find.text('Color'), findsNothing, reason: 'el color lo pone el calendario');
      if (conCapturas) await capturar('calendario_1440_claro_editor_calendario');
      await tester.tap(find.text('Añadir'));
      await asentar(tester);
      final e = await evento(tester, n, 'Pádel');
      expect([e.calendarId, e.color], [ent, 4]);
      expect(ProviderScope.containerOf(tester.element(find.byType(AppPrueba))).read(prefsCalendariosProvider).porDefecto, ent, reason: 'el siguiente evento lo usa');
      sinErrores(tester);
    });

    testWidgets('los eventos de un calendario suscrito se abren pero no se mueven ni se editan', (tester) async {
      final n = await abrir(tester);
      final hoy = Tiempo.hoy();
      final campus = await real(tester, () => n.eventos.crearCalendario('Campus', 5));
      await real(tester, () => n.eventos.crear(
          titulo: 'Entrega práctica',
          todoElDia: false,
          inicio: hoy.sumarDias(2).aLas(16, 0),
          fin: hoy.sumarDias(2).aLas(17, 0),
          calendario: campus,
          notas: 'Súbela al campus'));
      ProviderScope.containerOf(tester.element(find.byType(VistaRejilla)))
          .read(suscripcionesProvider.notifier)
          .usar({campus: Suscripcion(id: campus, url: 'https://campus.ejemplo.es/calendario.ics')});
      await asentar(tester);

      final antes = await evento(tester, n, 'Entrega práctica');
      final rejilla = tester.getSize(find.byType(VistaRejilla));
      final titulo = find.descendant(of: find.byType(VistaRejilla), matching: find.text('Entrega práctica'));
      await tester.drag(titulo, Offset((rejilla.width - 52) / 7, 52), kind: PointerDeviceKind.mouse);
      await asentar(tester);
      expect((await evento(tester, n, 'Entrega práctica')).startAt, antes.startAt, reason: 'no se puede mover');

      await tester.tap(titulo);
      await asentar(tester);
      expect(find.text('Súbela al campus'), findsOneWidget, reason: 'se ve la ficha con sus notas');
      expect(find.widgetWithText(TextField, 'Entrega práctica'), findsNothing, reason: 'no abre el editor');
      await tester.tap(find.text('Cerrar'));
      await asentar(tester);

      // En el editor de un evento nuevo no se ofrece el calendario suscrito.
      await tester.tap(find.byTooltip('Nuevo evento (Ctrl+N)'));
      await asentar(tester);
      final selector = find.byKey(const ValueKey('elegir-calendario'));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await asentar(tester);
      expect(find.text('Campus'), findsNothing);
      sinErrores(tester);
    });
  });
}
