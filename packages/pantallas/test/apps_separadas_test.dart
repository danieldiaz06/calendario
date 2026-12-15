import 'dart:convert';

import 'package:pantallas/apps_separadas.dart';
import 'package:pantallas/src/widget_ios.dart';
import 'package:datos/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

import 'calendario_test.dart' as calendario;
import 'notas_test.dart' as notas;
import 'recordatorios_test.dart' as recordatorios;

/// Datos de ejemplo de las tres apps.
Future<void> todos(Nucleo n) async {
  await calendario.ejemplos(n);
  await recordatorios.ejemplos(n);
  await notas.ejemplos(n);
}

/// Las apps separadas (Calendario, Recordatorios y Notas) usan las pantallas de este paquete.
void main() {
  setUpAll(() async {
    prepararTiempo();
    if (conCapturas) await cargarFuentes();
  });

  Future<void> abrir(WidgetTester tester, AppSeparada app, {double ancho = 390, double alto = 844, bool oscuro = false, Future<void> Function(Nucleo n) datos = todos}) async {
    pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
    final n = await nucleoDePrueba(tester, app.tablas, datos: datos);
    await tester.pumpWidget(envolver(n, AppSola(app: app)));
    await asentar(tester);
  }

  for (final ancho in [390.0, 1280.0]) {
    testWidgets('Calendario se abre solo, sin barra de secciones (ancho $ancho)', (tester) async {
      await abrir(tester, AppSeparada.calendario, ancho: ancho, alto: ancho > 600 ? 800 : 844);
      expect(find.text('Hoy'), findsWidgets);
      expect(find.text('Notas'), findsNothing, reason: 'no hay barra de secciones');
      sinErrores(tester);
    });

    testWidgets('Recordatorios se abre solo (ancho $ancho)', (tester) async {
      await abrir(tester, AppSeparada.recordatorios, ancho: ancho, alto: ancho > 600 ? 800 : 844);
      expect(find.text('Casa'), findsWidgets, reason: 'lista de ejemplo');
      expect(find.text('Calendario'), findsNothing);
      sinErrores(tester);
    });

    testWidgets('Notas se abre solo (ancho $ancho)', (tester) async {
      await abrir(tester, AppSeparada.notas, ancho: ancho, alto: ancho > 600 ? 800 : 844);
      expect(find.text('Personal'), findsWidgets, reason: 'carpeta de ejemplo');
      expect(find.text('Recordatorios'), findsNothing);
      sinErrores(tester);
    });
  }

  // Capturas de cada app tal como se abre (las del README salen de aquí).
  // Cada una solo con sus datos de ejemplo, para que no salgan repetidos.
  for (final (app, nombre, datos) in [
    (AppSeparada.calendario, 'calendario', calendario.ejemplos),
    (AppSeparada.recordatorios, 'recordatorios', recordatorios.ejemplos),
    (AppSeparada.notas, 'notas', notas.ejemplos),
  ]) {
    for (final (ancho, alto) in [(1440.0, 900.0), (390.0, 844.0)]) {
      testWidgets('$nombre a ${ancho.toInt()} px en oscuro sin desbordes', (tester) async {
        await abrir(tester, app, ancho: ancho, alto: alto, oscuro: true, datos: datos);
        sinErrores(tester);
        if (conCapturas) await capturar('app_${nombre}_${ancho.toInt()}_oscuro');
      });
    }
  }

  testWidgets('en el iPhone, Notas abre en «Todas las notas» y deslizando se vuelve a las carpetas', (tester) async {
    await abrir(tester, AppSeparada.notas);
    expect(find.text('Lista de la compra').hitTestable(), findsOneWidget);
    expect(find.text('Nueva carpeta').hitTestable(), findsNothing);
    await tester.dragFrom(const Offset(4, 400), const Offset(300, 0));
    await asentar(tester);
    expect(find.text('Nueva carpeta').hitTestable(), findsOneWidget);
    sinErrores(tester);
  });

  testWidgets('en el iPhone, Recordatorios abre en «Todos» y deslizando se vuelve a las listas', (tester) async {
    await abrir(tester, AppSeparada.recordatorios);
    expect(find.text('Todos').hitTestable(), findsOneWidget);
    expect(find.text('Nueva lista').hitTestable(), findsNothing);
    await tester.dragFrom(const Offset(4, 400), const Offset(300, 0));
    await asentar(tester);
    expect(find.text('Nueva lista').hitTestable(), findsOneWidget);
    sinErrores(tester);
  });

  test('cada app guarda y avisa solo lo suyo', () {
    expect(AppSeparada.calendario.conAvisos, [especEvents], reason: 'los recordatorios los avisa Recordatorios');
    expect(AppSeparada.recordatorios.conAvisos, [especReminders]);
    expect(AppSeparada.notas.conAvisos, isEmpty);
    expect(AppSeparada.notas.tablas, isNot(contains(especEvents)));
  });

  testWidgets('datos del widget de Recordatorios: pendientes, primero los que tienen fecha', (tester) async {
    final n = await nucleoDePrueba(tester, tablasAgenda);
    late Map<String, dynamic> d;
    await tester.runAsync(() async {
      final hoy = Fecha(2026, 12, 8);
      final casa = await n.recordatorios.crearLista('Casa', 2);
      await n.recordatorios.crear(titulo: 'Sin fecha', lista: casa);
      await n.recordatorios.crear(titulo: 'Mañana', lista: casa, fecha: hoy.sumarDias(1));
      await n.recordatorios.crear(titulo: 'Hoy 9:00', lista: casa, fecha: hoy, hora: 9, minuto: 0);
      final hecho = await n.recordatorios.crear(titulo: 'Hecho', lista: casa);
      await n.recordatorios.completar(hecho, true);
      final rs = await n.recordatorios.todos().first;
      final ls = await n.recordatorios.listas().first;
      d = jsonDecode(datosWidgetRecordatorios(recordatorios: rs, listas: ls)) as Map<String, dynamic>;
    });
    expect(d['n'], 3);
    final items = (d['items'] as List).cast<Map<String, dynamic>>();
    expect(items.map((i) => i['t']), ['Hoy 9:00', 'Mañana', 'Sin fecha']);
    expect(items.first['l'], 'Casa');
    expect(items.first['dia'], '2026-12-08');
    expect(items.last['dia'], isNull);
  });

  testWidgets('datos del widget de Notas: fijadas primero y texto sin formato', (tester) async {
    final n = await nucleoDePrueba(tester, tablasAgenda);
    late Map<String, dynamic> d;
    await tester.runAsync(() async {
      final uni = await n.notas.crearCarpeta('Uni');
      await n.notas.crearNota(carpeta: uni, titulo: 'Apuntes', contenido: '# Tema 1\n- **repasar**');
      final fija = await n.notas.crearNota(contenido: 'Compra\n- leche');
      await n.notas.fijar(fija, true);
      d = jsonDecode(datosWidgetNotas(
        notas: await n.notas.notas().first,
        carpetas: await n.notas.carpetas().first,
      )) as Map<String, dynamic>;
    });
    final items = (d['items'] as List).cast<Map<String, dynamic>>();
    expect(items.map((i) => i['t']), ['Compra', 'Apuntes']);
    expect(items.first['p'], 'leche');
    expect(items.first['fij'], true);
    expect(items.first['f'], 'Notas');
    expect(items.last['p'], 'Tema 1 repasar');
    expect(items.last['f'], 'Uni');
  });

  testWidgets('el icono de cada app es el suyo', (tester) async {
    expect(AppSeparada.values.map((a) => a.icono).toSet().length, 3);
    expect(AppSeparada.values.map((a) => a.nombre), ['calendario', 'recordatorios', 'notas']);
    expect(const AppSola(app: AppSeparada.notas), isA<Widget>());
  });
}
