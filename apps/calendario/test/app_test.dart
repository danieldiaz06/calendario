import 'package:calendario/main.dart';
import 'package:calendario/src/comun.dart';
import 'package:calendario/src/mes.dart';
import 'package:calendario/src/rejilla.dart';
import 'package:datos/datos.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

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
  final n = await nucleoDePrueba(tester, tablasCalendario, datos: ejemplos);
  await tester.pumpWidget(envolver(n, const AppCalendario()));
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

  test('reparto de eventos solapados en columnas', () {
    final hoy = Tiempo.hoy();
    Event ev(String id, int h1, int m1, int h2, int m2) => Event(
        id: id, title: id, location: '', notes: '', color: 0, allDay: false, repeat: 'none', alarm: false,
        startAt: hoy.aLas(h1, m1), endAt: hoy.aLas(h2, m2),
        createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026), dirty: false, rev: 0);
    final ocs = RepoEventos.expandir([ev('a', 14, 0, 15, 30), ev('b', 14, 30, 15, 0), ev('c', 16, 0, 17, 0)], hoy, hoy);
    final r = {for (final x in repartir(ocs, hoy)) x.$1.evento.id: (x.$4, x.$5)};
    expect(r['a'], (0, 2));
    expect(r['b'], (1, 2));
    expect(r['c'], (0, 1), reason: 'no se solapa: ocupa todo el ancho');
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
    final anchoDia = (rejilla.width - 52) / 7;
    await tester.drag(find.descendant(of: find.byType(VistaRejilla), matching: find.text('Dentista')),
        Offset(anchoDia, 52), kind: PointerDeviceKind.mouse);
    await asentar(tester);
    final despues = await evento(tester, n, 'Dentista');
    expect(despues.startAt!.difference(antes.startAt!), const Duration(days: 1, hours: 1));
    expect(despues.endAt!.difference(despues.startAt!), const Duration(hours: 1), reason: 'conserva la duración');
  });

  testWidgets('estirar un evento por abajo cambia la hora de fin', (tester) async {
    final n = await abrir(tester);
    final antes = await evento(tester, n, 'Dentista');
    final bloque = tester.getRect(find.ancestor(of: find.text('Dentista'), matching: find.byType(BloqueEvento)));
    await tester.dragFrom(Offset(bloque.center.dx, bloque.bottom - 1), const Offset(0, 26), kind: PointerDeviceKind.mouse);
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
    for (final (ancho, alto) in [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('pantallas a ${ancho.toInt()} px en $modo sin desbordes', (tester) async {
        await abrir(tester, ancho: ancho, alto: alto, oscuro: oscuro);
        final nombre = '${ancho.toInt()}_$modo';
        sinErrores(tester);
        if (conCapturas) await capturar('${nombre}_1_${ancho < 600 ? 'dia' : 'semana'}');
        await tester.tap(find.text(ancho < 600 ? 'Semana' : 'Día'));
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('${nombre}_2_${ancho < 600 ? 'semana' : 'dia'}');
        await tester.tap(find.text('Mes'));
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('${nombre}_3_mes');
        await tester.tap(find.text('Semana'));
        await asentar(tester);
        await tester.tap(find.text('Comida con Ana').last);
        await asentar(tester);
        sinErrores(tester);
        if (conCapturas) await capturar('${nombre}_4_evento');
        if (ancho < 600) {
          await tester.tapAt(const Offset(10, 10));
          await asentar(tester);
          await tester.tap(find.byTooltip('Volver'));
          await asentar(tester);
          sinErrores(tester);
          if (conCapturas) await capturar('${nombre}_5_lateral');
        }
      });
    }
  }
}
