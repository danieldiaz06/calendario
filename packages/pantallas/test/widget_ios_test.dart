import 'dart:convert';

import 'package:pantallas/src/widget_ios.dart';
import 'package:datos/datos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pruebas/pruebas.dart';

void main() {
  setUpAll(prepararTiempo);

  testWidgets('los datos del widget llevan eventos de 14 días y recordatorios pendientes (vencidos incluidos)',
      (tester) async {
    final n = await nucleoDePrueba(tester, tablasAgenda);
    late String json;
    await tester.runAsync(() async {
      final hoy = Fecha(2026, 12, 8);
      final lista = await n.recordatorios.crearLista('Casa', 3);
      await n.eventos.crear(titulo: 'Reunión', todoElDia: false, inicio: hoy.aLas(9, 30), fin: hoy.aLas(10, 30));
      await n.eventos.crear(titulo: 'Muy lejos', todoElDia: false, inicio: hoy.sumarDias(30).aLas(9, 0), fin: hoy.sumarDias(30).aLas(10, 0));
      await n.recordatorios.crear(titulo: 'Vencido', lista: lista, fecha: hoy.sumarDias(-1), hora: 9, minuto: 0);
      final hecho = await n.recordatorios.crear(titulo: 'Hecho', lista: lista, fecha: hoy);
      await n.recordatorios.completar(hecho, true);
      await n.recordatorios.crear(titulo: 'Sin fecha', lista: lista);
      json = datosWidget(
        eventos: await n.eventos.todos().first,
        recordatorios: await n.recordatorios.todos().first,
        listas: await n.recordatorios.listas().first,
        ahora: ahoraPrueba,
      );
    });
    final items = (jsonDecode(json)['items'] as List).cast<Map<String, dynamic>>();
    final titulos = items.map((e) => e['t']).toSet();
    expect(titulos, {'Reunión', 'Vencido'});
    final reunion = items.firstWhere((e) => e['t'] == 'Reunión');
    expect(reunion['dia'], '2026-12-08');
    expect(reunion['ini'], Fecha(2026, 12, 8).aLas(9, 30).millisecondsSinceEpoch);
    expect(reunion['col'], matches(RegExp(r'^#[0-9A-F]{6}$')));
    expect(items.firstWhere((e) => e['t'] == 'Vencido')['k'], 'r');
  });
}
