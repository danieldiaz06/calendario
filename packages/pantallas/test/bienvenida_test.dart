import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/src/recordatorios/inicio.dart';
import 'package:pruebas/pruebas.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_prueba.dart';

void main() {
  setUpAll(() async {
    await cargarFuentes();
    prepararTiempo();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Nucleo> abrir(WidgetTester tester, Eleccion e, {double ancho = 390, double alto = 844, bool oscuro = false}) async {
    pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
    late Nucleo n;
    await tester.runAsync(() async => n = Nucleo.local(
        BaseDatos(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)), tablasRecordatorios,
        eleccion: e));
    await tester.pumpWidget(envolver(n, const AppPrueba(InicioRecordatorios(empezarEnTodos: true))));
    await asentar(tester);
    return n;
  }

  testWidgets('la primera vez se puede usar sin cuenta y después pasar a un servidor', (tester) async {
    final n = await abrir(tester, const Eleccion.pendiente());
    expect(find.text('Continuar con Google'), findsNothing);
    if (conCapturas) await capturar('bienvenida_390_claro');
    await tester.tap(find.byKey(const ValueKey('usar-local')));
    await asentar(tester);
    expect(n.listo, isTrue);
    expect(find.byType(PantallaBienvenida), findsNothing);
    sinErrores(tester);
  });

  testWidgets('en el ordenador, el pie abre la sincronización', (tester) async {
    await abrir(tester, const Eleccion.local(), ancho: 1280, alto: 800);
    expect(find.text('Solo en este dispositivo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conectar-sincronizacion')));
    await asentar(tester);
    expect(find.byType(FormularioServidor), findsOneWidget);
    if (conCapturas) await capturar('sincronizacion_1280_claro');
    sinErrores(tester);
  });

  testWidgets('el formulario pega, explica los fallos y deja volver', (tester) async {
    addTearDown(() => FormularioServidor.comprobar = (s, t) => s.comprobar(t));
    List<String>? pedidas;
    FormularioServidor.comprobar = (s, t) async {
      pedidas = t;
      throw const ErrorServidor('Al servidor le faltan las tablas');
    };
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async =>
        call.method == 'Clipboard.getData' ? {'text': 'sb_publishable_prueba'} : null);
    final n = await abrir(tester, const Eleccion.pendiente(), oscuro: true);
    await tester.tap(find.byKey(const ValueKey('usar-servidor')));
    await asentar(tester);
    if (conCapturas) await capturar('servidor_390_oscuro');
    await tester.tap(find.byKey(const ValueKey('conectar-servidor')));
    await asentar(tester);
    expect(find.textContaining('Escribe la dirección'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('servidor-url')), 'abcd.supabase.co');
    await tester.tap(find.text('Pegar'));
    await asentar(tester);
    await tester.tap(find.byKey(const ValueKey('conectar-servidor')));
    await asentar(tester);
    expect(pedidas, ['reminder_lists', 'reminders']);
    expect(find.textContaining('faltan las tablas'), findsOneWidget);
    // Seleccionar texto necesita un Overlay, aunque esta pantalla va fuera del navegador.
    await tester.longPress(find.byKey(const ValueKey('servidor-url')));
    await asentar(tester);
    sinErrores(tester);

    await tester.tap(find.byKey(const ValueKey('volver')));
    await asentar(tester);
    expect(find.byKey(const ValueKey('usar-local')), findsOneWidget);
    expect(n.sinElegir, isTrue);
  });

  testWidgets('con servidor y sin sesión pide entrar, y se puede cambiar o dejar', (tester) async {
    final n = await abrir(tester, const Eleccion.con(Servidor('https://abcd.supabase.co', 'sb_publishable_x')));
    expect(find.text('Servidor: abcd.supabase.co'), findsOneWidget);
    if (conCapturas) await capturar('acceso_servidor_390_claro');
    await tester.tap(find.byKey(const ValueKey('cambiar-servidor')));
    await asentar(tester);
    expect(find.byType(FormularioServidor), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('volver')));
    await asentar(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('sin-cuenta')));
    await tester.tap(find.byKey(const ValueKey('sin-cuenta')));
    await asentar(tester);
    expect((n.modoLocal, n.listo), (true, true));
    sinErrores(tester);
  });

  testWidgets('si el servidor no admite cuentas nuevas, no ofrece crearlas', (tester) async {
    pantalla(tester, ancho: 390, alto: 844);
    await tester.pumpWidget(MaterialApp(
      theme: temaApp(brillo: Brightness.light),
      home: PantallaAcceso(nombreApp: 'Notas', icono: LucideIcons.notebookPen, onEntrar: (_, _) async => null, onCrearCuenta: null),
    ));
    expect(find.text('Crear una cuenta'), findsNothing);
    expect(find.text('Entrar'), findsOneWidget);
  });
}
