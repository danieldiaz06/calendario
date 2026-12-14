import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

/// Servicio en memoria: como Supabase, pero sin red.
class _Memoria {
  final enlaces = <EnlaceIa>[];
  var creados = 0;

  late final servicio = ServicioAsistente(
    listar: () async => List.of(enlaces),
    crear: (nombre) async {
      creados++;
      enlaces.add(EnlaceIa(id: 'id$creados', nombre: nombre, creado: DateTime.utc(2026, 12, 8, 9)));
      return 'https://ejemplo.supabase.co/functions/v1/asistente/token-de-prueba-$creados';
    },
    quitar: (id) async => enlaces.removeWhere((e) => e.id == id),
  );
}

void main() {
  setUpAll(cargarFuentes);

  Future<_Memoria> abrir(WidgetTester tester, {double ancho = 390, double alto = 844, bool oscuro = false}) async {
    pantalla(tester, ancho: ancho, alto: alto, oscuro: oscuro);
    final m = _Memoria();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: temaApp(brillo: Brightness.light),
      darkTheme: temaApp(brillo: Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(onPressed: () => abrirAsistente(context, m.servicio), child: const Text('abrir')),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return m;
  }

  testWidgets('crear un enlace lo muestra una vez para copiarlo y aparece en la lista', (tester) async {
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copiado = (call.arguments as Map)['text'] as String;
      return null;
    });
    final m = await abrir(tester);
    expect(find.text('Ninguno todavía.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('crear-enlace')));
    await tester.pumpAndSettle();
    expect(find.text('Claude'), findsOneWidget, reason: 'nombre propuesto');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();

    expect(m.creados, 1);
    expect(find.byKey(const ValueKey('enlace-nuevo')), findsOneWidget);
    expect(find.textContaining('token-de-prueba-1'), findsOneWidget);
    expect(find.text('Claude'), findsOneWidget, reason: 'en la lista de activos');
    expect(find.textContaining('sin usar'), findsOneWidget);
    if (conCapturas) await capturar('asistente_390_claro');

    await tester.tap(find.text('Copiar enlace'));
    await tester.pumpAndSettle();
    expect(copiado, endsWith('token-de-prueba-1'));
    sinErrores(tester);
  });

  testWidgets('desactivar pide confirmación y lo quita', (tester) async {
    final m = await abrir(tester, ancho: 1280, alto: 800, oscuro: true);
    m.enlaces.add(EnlaceIa(
        id: 'x', nombre: 'ChatGPT', creado: DateTime.utc(2026, 12, 1, 9), usado: DateTime.utc(2026, 12, 7, 18, 5)));
    await tester.tap(find.byKey(const ValueKey('crear-enlace')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    // Cancelar no crea nada; recargamos con el enlace añadido a mano.
    expect(m.creados, 0);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('ChatGPT'), findsOneWidget);
    expect(find.textContaining('usado el 7/12/2026 19:05'), findsOneWidget, reason: 'en hora de Madrid');
    if (conCapturas) await capturar('asistente_1280_oscuro');

    await tester.tap(find.byTooltip('Desactivar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
    await tester.pumpAndSettle();
    expect(m.enlaces, isEmpty);
    expect(find.text('Ninguno todavía.'), findsOneWidget);
    sinErrores(tester);
  });
}
