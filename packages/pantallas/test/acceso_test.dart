import 'package:diseno/diseno.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

void main() {
  setUpAll(cargarFuentes);

  Future<void> abrir(WidgetTester tester, {required Future<String?> Function()? google, bool oscuro = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: temaApp(brillo: oscuro ? Brightness.dark : Brightness.light),
      home: PantallaAcceso(
        nombreApp: 'Agenda',
        icono: LucideIcons.calendarCheck,
        onEntrar: (_, _) async => null,
        onCrearCuenta: (_, _) async => null,
        onGoogle: google,
      ),
    ));
    await tester.pump();
  }

  testWidgets('el botón de Google entra y muestra el error si falla', (tester) async {
    var llamadas = 0;
    await abrir(tester, google: () async {
      llamadas++;
      return 'El acceso con Google aún no está activado en el servidor.';
    });
    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.text('o con email'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('google')));
    await tester.pumpAndSettle();
    expect(llamadas, 1);
    expect(find.textContaining('aún no está activado'), findsOneWidget);
    sinErrores(tester);
  });

  testWidgets('sin servidor no aparece Google', (tester) async {
    await abrir(tester, google: null);
    expect(find.text('Continuar con Google'), findsNothing);
  });

  for (final oscuro in [false, true]) {
    testWidgets('pantalla de acceso en ${oscuro ? 'oscuro' : 'claro'}', (tester) async {
      await abrir(tester, google: () async => null, oscuro: oscuro);
      sinErrores(tester);
      if (conCapturas) await capturar('acceso_390_${oscuro ? 'oscuro' : 'claro'}');
    });
  }
}
