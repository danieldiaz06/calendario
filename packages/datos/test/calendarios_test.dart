import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remoto_memoria.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(Tiempo.iniciar);

  test('un evento en un calendario toma su color, y cambiarlo cambia el de sus eventos', () async {
    final db = BaseDatos(NativeDatabase.memory());
    final r = RepoEventos(db);
    final uni = await r.crearCalendario('Universidad', 6);
    final id = await r.crear(
        titulo: 'Examen', todoElDia: true, fechaInicio: Fecha(2026, 12, 15), color: 1, calendario: uni);
    final suelto = await r.crear(titulo: 'Cumple', todoElDia: true, fechaInicio: Fecha(2026, 12, 16), color: 2);
    var e = await r.obtener(id);
    expect([e!.calendarId, e.color], [uni, 6]);

    await r.editarCalendario(uni, 'Uni', 4);
    e = await r.obtener(id);
    expect(e!.color, 4);
    expect((await r.obtener(suelto))!.color, 2, reason: 'los demás no cambian');
    expect((await r.calendarios().first).single.name, 'Uni');

    // Sacarlo del calendario deja el color elegido.
    await r.editar(id,
        titulo: 'Examen', todoElDia: true, fechaInicio: Fecha(2026, 12, 15), lugar: '', notas: '', color: 7,
        repeticion: Repeticion.ninguna, avisoMinutos: null);
    e = await r.obtener(id);
    expect([e!.calendarId, e.color], [null, 7]);
    await db.close();
  });

  test('eliminar un calendario elimina sus eventos', () async {
    final db = BaseDatos(NativeDatabase.memory());
    final r = RepoEventos(db);
    final c = await r.crearCalendario('Entrenos', 4);
    await r.crear(titulo: 'Pádel', todoElDia: true, fechaInicio: Fecha(2026, 12, 9), calendario: c);
    await r.crear(titulo: 'Gimnasio', todoElDia: true, fechaInicio: Fecha(2026, 12, 10), calendario: c);
    final otro = await r.crear(titulo: 'Cena', todoElDia: true, fechaInicio: Fecha(2026, 12, 11));
    expect(await r.eventosDeCalendario(c), 2);
    await r.borrarCalendario(c);
    final vivos = await r.todos().first;
    expect(vivos.map((e) => e.id), [otro]);
    expect(await r.calendarios().first, isEmpty);
    await db.close();
  });

  test('los calendarios y el calendario de cada evento se sincronizan', () async {
    final servidor = RemotoMemoria();
    final dbA = BaseDatos(NativeDatabase.memory()), dbB = BaseDatos(NativeDatabase.memory());
    final a = MotorSync(dbA, servidor, tablasAgenda);
    final b = MotorSync(dbB, servidor.otroDispositivo(), tablasAgenda);
    final rA = RepoEventos(dbA);
    final c = await rA.crearCalendario('OJE', 1);
    final id = await rA.crear(titulo: 'Reunión', todoElDia: true, fechaInicio: Fecha(2026, 12, 12), calendario: c);
    await a.sincronizar();
    expect(servidor.datos['calendars']![c]!['name'], 'OJE');
    expect(servidor.datos['events']![id]!['calendar_id'], c);
    await b.sincronizar();
    final rB = RepoEventos(dbB);
    expect((await rB.calendarios().first).single.name, 'OJE');
    expect((await rB.obtener(id))!.calendarId, c);
    await dbA.close();
    await dbB.close();
  });
}
