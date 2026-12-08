import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(Tiempo.iniciar);

  group('Repeticiones nuevas', () {
    test('códigos y textos', () {
      expect(Repeticion.de('weekly:1,3').texto, 'Cada lunes y miércoles');
      expect(Repeticion.de('weekly:3,1').codigo, 'weekly:1,3');
      expect(Repeticion.enDias([1, 2, 3, 4, 5]).texto, 'Entre semana');
      expect(Repeticion.enDias([2]), Repeticion.semanal, reason: 'un solo día = semanal');
      expect(Repeticion.de('yearly'), Repeticion.anual);
      expect(Repeticion.de('rara'), Repeticion.ninguna);
    });
    test('lunes y miércoles', () {
      final r = Repeticion.enDias([1, 3]);
      // Empieza el martes 1/12/2026: el primero es el miércoles 2.
      final l = ocurrenciasEnRango(Fecha(2026, 12, 1), r, Fecha(2026, 11, 1), Fecha(2026, 12, 13));
      expect(l, [Fecha(2026, 12, 2), Fecha(2026, 12, 7), Fecha(2026, 12, 9)]);
      expect(siguiente(Fecha(2026, 12, 1), r, Fecha(2026, 12, 2)), Fecha(2026, 12, 7));
      expect(ocurrencia(Fecha(2026, 12, 1), r, 0), Fecha(2026, 12, 2));
      expect(ocurrencia(Fecha(2026, 12, 1), r, 2), Fecha(2026, 12, 9));
    });
    test('anual, también el 29 de febrero', () {
      expect(siguiente(Fecha(2026, 6, 10), Repeticion.anual, Fecha(2026, 6, 10)), Fecha(2027, 6, 10));
      final l = ocurrenciasEnRango(Fecha(2028, 2, 29), Repeticion.anual, Fecha(2029, 1, 1), Fecha(2032, 12, 31));
      expect(l, [Fecha(2029, 2, 28), Fecha(2030, 2, 28), Fecha(2031, 2, 28), Fecha(2032, 2, 29)]);
    });
    test('días excluidos y fin de la serie', () {
      final l = ocurrenciasEnRango(Fecha(2026, 12, 1), Repeticion.diaria, Fecha(2026, 12, 1), Fecha(2026, 12, 10),
          excluidas: {'2026-12-03'}, limite: Fecha(2026, 12, 5));
      expect(l.map((f) => f.dia), [1, 2, 4, 5]);
    });
  });

  group('Series de eventos y papelera', () {
    test('eliminar solo este, y este y los siguientes', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoEventos(db);
      final id = await repo.crear(
          titulo: 'Clase',
          todoElDia: false,
          inicio: Fecha(2026, 12, 7).aLas(10, 0),
          fin: Fecha(2026, 12, 7).aLas(11, 0),
          repeticion: Repeticion.enDias([1, 3]));
      List<int> dias() =>
          [for (final o in RepoEventos.expandir(ultimos, Fecha(2026, 12, 1), Fecha(2026, 12, 31))) o.dia.dia];
      ultimos = await repo.todos().first;
      expect(dias(), [7, 9, 14, 16, 21, 23, 28, 30]);
      await repo.quitarOcurrencia(id, Fecha(2026, 12, 9));
      ultimos = await repo.todos().first;
      expect(dias(), [7, 14, 16, 21, 23, 28, 30]);
      await repo.terminarAntesDe(id, Fecha(2026, 12, 21));
      ultimos = await repo.todos().first;
      expect(dias(), [7, 14, 16]);
      await repo.terminarAntesDe(id, Fecha(2026, 12, 7));
      expect(await repo.todos().first, isEmpty, reason: 'desde el primero = toda la serie a la papelera');
      expect((await repo.papelera().first).single.id, id);
      await repo.restaurar(id);
      expect(await repo.todos().first, hasLength(1));
      await db.close();
    });

    test('borrar manda a la papelera; restaurar sin calendario si se borró', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoEventos(db);
      final cal = await repo.crearCalendario('Uni', 2);
      final id = await repo.crear(
          titulo: 'Examen', todoElDia: true, fechaInicio: Fecha(2026, 12, 15), calendario: cal);
      await repo.borrarCalendario(cal);
      expect(await repo.todos().first, isEmpty);
      await repo.restaurar(id);
      final e = (await repo.todos().first).single;
      expect(e.calendarId, isNull);
      await repo.borrar(id);
      Tiempo.reloj = () => DateTime.now().add(const Duration(days: 31));
      expect(await repo.purgarPapelera(), 1);
      Tiempo.reloj = DateTime.now;
      expect(await repo.papelera().first, isEmpty);
      await db.close();
    });

    test('recordatorios: papelera con subtareas', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoRecordatorios(db);
      final lista = await repo.crearLista('Casa', 0);
      final id = await repo.crear(titulo: 'Mudanza', lista: lista);
      await repo.crear(titulo: 'Cajas', padre: id, lista: lista);
      await repo.borrarLista(lista);
      expect(await repo.todos().first, isEmpty);
      expect((await repo.papelera().first).map((r) => r.title), ['Mudanza']);
      await repo.restaurar(id);
      final todos = await repo.todos().first;
      expect(todos.map((r) => r.title).toSet(), {'Mudanza', 'Cajas'});
      expect(todos.every((r) => r.listId == null), isTrue, reason: 'su lista ya no existe');
      await repo.borrar(id);
      await repo.borrarDefinitivo(id);
      expect(await repo.papelera().first, isEmpty);
      await db.close();
    });
  });

  group('Alta rápida con repeticiones nuevas', () {
    final hoy = Fecha(2026, 12, 8); // martes
    test('cada lunes y miércoles', () {
      final a = interpretarAltaRapida('inglés cada lunes y miércoles a las 18', hoy: hoy);
      expect(a.repeticion, Repeticion.enDias([1, 3]));
      expect(a.fecha, Fecha(2026, 12, 9));
      expect(a.titulo, 'inglés');
    });
    test('cada año', () {
      expect(interpretarAltaRapida('cumple de Ana el 3 de marzo cada año', hoy: hoy).repeticion, Repeticion.anual);
    });
  });

  group('Festivos y días importantes', () {
    test('Pascua', () {
      expect(domingoDePascua(2026), Fecha(2026, 4, 5));
      expect(domingoDePascua(2027), Fecha(2027, 3, 28));
      expect(domingoDePascua(2030), Fecha(2030, 4, 21));
    });
    test('2026 oficial y días importantes', () {
      final f = festivosDe(2026).map((d) => d.fecha.iso).toSet();
      expect(f, containsAll(['2026-04-02', '2026-04-03', '2026-05-02', '2026-11-02', '2026-12-07', '2026-12-25']));
      final i = {for (final d in diasImportantesDe(2026)) d.nombre: d.fecha.iso};
      expect(i['Día de la Madre'], '2026-05-03');
      expect(i['Cambio de hora: se adelanta 1 hora'], '2026-03-29');
      expect(i['Cambio de hora: se retrasa 1 hora'], '2026-10-25');
      expect(i['Black Friday'], '2026-11-27');
    });
    test('años sin calendario oficial usan las reglas', () {
      final f = {for (final d in festivosDe(2030)) d.nombre: d.fecha.iso};
      expect(f['Viernes Santo'], '2030-04-19');
      expect(f['Navidad'], '2030-12-25');
    });
    test('como eventos de todo el día en sus calendarios', () {
      final l = eventosEspeciales(Fecha(2026, 12, 20), Fecha(2026, 12, 31));
      expect(l.map((e) => e.title), ['Nochebuena', 'Navidad', 'Día de los Inocentes', 'Nochevieja']);
      expect(l[1].calendarId, idFestivos);
      expect(l.every(esDiaEspecial), isTrue);
      expect(RepoEventos.expandir(l, Fecha(2026, 12, 25), Fecha(2026, 12, 25)).single.evento.title, 'Navidad');
    });
  });
}

List<Event> ultimos = const [];
