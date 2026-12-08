/// Utilidades para tests de widgets y capturas de pantalla.
library;

import 'dart:convert';
import 'dart:io';

import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Martes 8 de diciembre de 2026, 10:00 en Madrid.
final ahoraPrueba = DateTime.utc(2026, 12, 8, 9);

/// Las capturas solo se generan con CAPTURAS=1 (dependen de la fuente del sistema).
bool get conCapturas => Platform.environment['CAPTURAS'] == '1';

/// Llamar en setUpAll (fuera del reloj falso de testWidgets).
Future<void> cargarFuentes() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final f in manifest) {
    final loader = FontLoader(f['family'] as String);
    for (final a in f['fonts'] as List<dynamic>) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
}

void prepararTiempo() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  Tiempo.iniciar();
  Tiempo.reloj = () => ahoraPrueba;
}

/// Núcleo sin servidor con base de datos en memoria. [datos] rellena ejemplos.
Future<Nucleo> nucleoDePrueba(WidgetTester tester, List<EspecTabla> tablas,
    {Future<void> Function(Nucleo n)? datos}) async {
  late Nucleo n;
  await tester.runAsync(() async {
    n = Nucleo.local(BaseDatos(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)), tablas);
    if (datos != null) await datos(n);
  });
  return n;
}

Widget envolver(Nucleo n, Widget app) => ProviderScope(
      overrides: [
        nucleoProvider.overrideWith((ref) => n),
        relojProvider.overrideWith((ref) => Stream.value(ahoraPrueba)),
      ],
      child: app,
    );

/// Deja que Drift (asíncrono real) entregue sus datos y la interfaz se dibuje.
Future<void> asentar(WidgetTester tester, {int vueltas = 4}) async {
  for (var i = 0; i < vueltas; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Ejecuta una operación de datos fuera del reloj falso de los tests.
Future<T> real<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

/// Tamaño de pantalla y modo claro/oscuro.
void pantalla(WidgetTester tester, {required double ancho, required double alto, bool oscuro = false}) {
  tester.view.devicePixelRatio = ancho < 600 ? 2 : 1;
  tester.view.physicalSize = Size(ancho * tester.view.devicePixelRatio, alto * tester.view.devicePixelRatio);
  tester.platformDispatcher.platformBrightnessTestValue = oscuro ? Brightness.dark : Brightness.light;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

/// Guarda una captura PNG en test/capturas/[nombre].png.
Future<void> capturar(String nombre) =>
    expectLater(find.byType(MaterialApp).first, matchesGoldenFile('capturas/$nombre.png'));

/// Comprueba que no hubo desbordes (overflow) ni otras excepciones al dibujar.
void sinErrores(WidgetTester tester) {
  final e = tester.takeException();
  expect(e, isNull, reason: 'Error al dibujar: $e');
}
