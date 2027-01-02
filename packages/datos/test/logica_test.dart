import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(Tiempo.iniciar);

  group('Fechas y zona horaria (Europe/Madrid)', () {
    test('invierno: UTC+1', () {
      expect(Fecha(2026, 12, 8).aLas(18, 0), DateTime.utc(2026, 12, 8, 17));
      expect(horaTexto(DateTime.utc(2026, 12, 8, 17)), '18:00');
    });
    test('verano: UTC+2', () {
      expect(Fecha(2026, 7, 1).aLas(9, 30), DateTime.utc(2026, 7, 1, 7, 30));
    });
    test('cambio de hora de marzo (29/03/2026, 2:00 -> 3:00)', () {
      expect(Fecha(2026, 3, 29).aLas(1, 0), DateTime.utc(2026, 3, 29, 0));
      expect(Fecha(2026, 3, 29).aLas(12, 0), DateTime.utc(2026, 3, 29, 10));
    });
    test('cambio de hora de octubre (25/10/2026)', () {
      expect(Fecha(2026, 10, 25).aLas(12, 0), DateTime.utc(2026, 10, 25, 11));
    });
    test('el día civil se calcula en Madrid, no en UTC', () {
      // 23:30 UTC del 31/12 ya es 1 de enero en Madrid.
      expect(Fecha.deInstante(DateTime.utc(2026, 12, 31, 23, 30)), Fecha(2027, 1, 1));
    });
    test('la semana empieza en lunes', () {
      expect(Fecha(2026, 12, 7).diaSemana, 1);
      expect(Fecha(2026, 12, 13).lunes, Fecha(2026, 12, 7));
      expect(Fecha(2026, 12, 7).lunes, Fecha(2026, 12, 7));
    });
    test('formato y parseo de fecha sin hora', () {
      expect(Fecha(2026, 3, 5).iso, '2026-03-05');
      expect(Fecha.parse('2026-03-05'), Fecha(2026, 3, 5));
      expect(Fecha.parse(null), isNull);
    });
    test('sumar meses ajusta al último día', () {
      expect(Fecha(2026, 1, 31).sumarMeses(1), Fecha(2026, 2, 28));
      expect(Fecha(2028, 1, 31).sumarMeses(1), Fecha(2028, 2, 29));
      expect(Fecha(2026, 12, 15).sumarMeses(1), Fecha(2027, 1, 15));
    });
    test('textos', () {
      expect(fechaLarga(Fecha(2026, 12, 7)), 'Lunes, 7 de diciembre de 2026');
      expect(mesAnio(Fecha(2026, 12, 7)), 'Diciembre 2026');
    });
  });

  group('Repeticiones', () {
    test('diaria, semanal y mensual', () {
      final f = Fecha(2026, 12, 7);
      expect(siguiente(f, Repeticion.diaria, f), Fecha(2026, 12, 8));
      expect(siguiente(f, Repeticion.semanal, f), Fecha(2026, 12, 14));
      expect(siguiente(f, Repeticion.mensual, f), Fecha(2027, 1, 7));
      expect(siguiente(f, Repeticion.ninguna, f), isNull);
    });
    test('mensual el día 31 conserva el día cuando existe', () {
      final ancla = Fecha(2026, 1, 31);
      expect(siguiente(ancla, Repeticion.mensual, ancla), Fecha(2026, 2, 28));
      expect(siguiente(ancla, Repeticion.mensual, Fecha(2026, 2, 28)), Fecha(2026, 3, 31));
      expect(ocurrencia(ancla, Repeticion.mensual, 3), Fecha(2026, 4, 30));
    });
    test('ocurrencias en un rango', () {
      final l = ocurrenciasEnRango(Fecha(2026, 11, 2), Repeticion.semanal, Fecha(2026, 12, 1), Fecha(2026, 12, 31));
      expect(l, [Fecha(2026, 12, 7), Fecha(2026, 12, 14), Fecha(2026, 12, 21), Fecha(2026, 12, 28)]);
      expect(ocurrenciasEnRango(Fecha(2027, 1, 1), Repeticion.diaria, Fecha(2026, 12, 1), Fecha(2026, 12, 31)),
          isEmpty);
      expect(ocurrenciasEnRango(Fecha(2026, 12, 30), Repeticion.diaria, Fecha(2026, 12, 1), Fecha(2026, 12, 31)),
          [Fecha(2026, 12, 30), Fecha(2026, 12, 31)]);
    });
    test('un evento de varios días que empieza antes del rango aparece', () {
      final l = ocurrenciasEnRango(Fecha(2026, 11, 29), Repeticion.ninguna, Fecha(2026, 12, 1), Fecha(2026, 12, 7),
          duracionDias: 3);
      expect(l, [Fecha(2026, 11, 29)]);
    });

    test('completar un recordatorio repetido lo pasa a la siguiente fecha', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoRecordatorios(db);
      final id = await repo.crear(
          titulo: 'Regar', fecha: Fecha(2026, 1, 31), hora: 9, minuto: 0, repeticion: Repeticion.mensual);
      await repo.completar(id, true);
      var r = (await repo.obtener(id))!;
      expect(r.completedAt, isNull);
      expect(r.dueAt, Fecha(2026, 2, 28).aLas(9, 0));
      await repo.completar(id, true);
      r = (await repo.obtener(id))!;
      expect(r.fecha, Fecha(2026, 3, 28), reason: 'sin ancla original, sigue desde la fecha actual');
      await db.close();
    });

    test('completar un recordatorio normal y sus subtareas', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoRecordatorios(db);
      final padre = await repo.crear(titulo: 'Mudanza');
      final hijo = await repo.crear(titulo: 'Cajas', padre: padre);
      await repo.completar(padre, true);
      expect((await repo.obtener(padre))!.completado, isTrue);
      expect((await repo.obtener(hijo))!.completado, isTrue);
      await db.close();
    });

    test('vistas Hoy, Programados, Todos y Completados', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoRecordatorios(db);
      final ahora = Fecha(2026, 12, 7).aLas(12, 0);
      final lista = await repo.crearLista('Casa', 0);
      // Creados en desorden: se ven por fecha y, al final, los que no tienen.
      await repo.crear(titulo: 'sin fecha', lista: lista);
      await repo.crear(titulo: 'futuro', lista: lista, fecha: Fecha(2026, 12, 20));
      await repo.crear(titulo: 'hoy', lista: lista, fecha: Fecha(2026, 12, 7), hora: 20);
      await repo.crear(titulo: 'vencido', lista: lista, fecha: Fecha(2026, 12, 5));
      final hecho = await repo.crear(titulo: 'hecho');
      await repo.completar(hecho, true);
      final todos = await repo.todos().first;
      List<String> v(VistaRecordatorios x) =>
          RepoRecordatorios.filtrar(todos, x, ahora: ahora).map((r) => r.title).toList();
      expect(v(VistaRecordatorios.hoy), ['vencido', 'hoy']);
      expect(v(VistaRecordatorios.programados), ['vencido', 'hoy', 'futuro']);
      expect(v(VistaRecordatorios.todos), ['vencido', 'hoy', 'futuro', 'sin fecha']);
      for (final x in VistaRecordatorios.values) {
        expect(RepoRecordatorios.filtrar(todos, x, lista: lista, ahora: ahora).map((r) => r.title),
            ['vencido', 'hoy', 'futuro', 'sin fecha']);
      }
      expect(v(VistaRecordatorios.todos), isNot(contains('hecho')));
      expect(v(VistaRecordatorios.completados), ['hecho']);
      await db.close();
    });

    test('eventos repetidos se expanden con su hora en Madrid', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoEventos(db);
      await repo.crear(
        titulo: 'Gimnasio',
        todoElDia: false,
        inicio: Fecha(2026, 10, 19).aLas(19, 0), // lunes, horario de verano
        fin: Fecha(2026, 10, 19).aLas(20, 0),
        repeticion: Repeticion.semanal,
      );
      final ocs = RepoEventos.expandir(await repo.todos().first, Fecha(2026, 10, 26), Fecha(2026, 11, 1));
      expect(ocs, hasLength(1));
      // Tras el cambio de hora sigue siendo a las 19:00 en Madrid.
      expect(horaTexto(ocs.single.inicio!), '19:00');
      expect(ocs.single.inicio, DateTime.utc(2026, 10, 26, 18));
      await db.close();
    });

    test('mover y estirar un evento', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoEventos(db);
      final id = await repo.crear(
          titulo: 'Reunión', todoElDia: false, inicio: DateTime.utc(2026, 12, 7, 9), fin: DateTime.utc(2026, 12, 7, 10));
      await repo.desplazar(id, delta: const Duration(minutes: 90));
      var e = (await repo.obtener(id))!;
      expect(e.startAt, DateTime.utc(2026, 12, 7, 10, 30));
      expect(e.endAt, DateTime.utc(2026, 12, 7, 11, 30));
      await repo.desplazar(id, deltaFin: const Duration(minutes: 45));
      e = (await repo.obtener(id))!;
      expect(e.endAt, DateTime.utc(2026, 12, 7, 12, 15));
      await repo.desplazar(id, deltaFin: const Duration(hours: -5));
      e = (await repo.obtener(id))!;
      expect(e.endAt, DateTime.utc(2026, 12, 7, 10, 45), reason: 'duración mínima de 15 min');
      await db.close();
    });

    test('próximo aviso de un evento', () {
      final e = Event(
        id: 'x', createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026), dirty: false, rev: 0,
        title: 'Café', location: '', notes: '', color: 0, allDay: false,
        startAt: DateTime.utc(2026, 12, 7, 9), endAt: DateTime.utc(2026, 12, 7, 10),
        repeat: 'daily', alertMinutes: 15, alarm: false, excludedDates: '',
      );
      expect(proximoAvisoEvento(e, DateTime.utc(2026, 12, 7, 12)), DateTime.utc(2026, 12, 8, 8, 45));
      expect(proximoAvisoEvento(e.copyWith(repeat: 'none'), DateTime.utc(2026, 12, 7, 12)), isNull);
      expect(proximosAvisosEvento(e, DateTime.utc(2026, 12, 7, 12), 3),
          [for (final d in [8, 9, 10]) DateTime.utc(2026, 12, d, 8, 45)]);
      expect(proximosAvisosEvento(e.copyWith(repeat: 'none'), DateTime.utc(2026, 12, 7, 8), 3),
          [DateTime.utc(2026, 12, 7, 8, 45)]);
    });
  });

  group('Alta rápida', () {
    final hoy = Fecha(2026, 12, 7); // lunes
    AltaRapida p(String s) => interpretarAltaRapida(s, hoy: hoy);

    test('comprar pan mañana 18:00', () {
      final r = p('comprar pan mañana 18:00');
      expect(r.titulo, 'comprar pan');
      expect(r.fecha, Fecha(2026, 12, 8));
      expect(r.hora, 18);
      expect(r.minuto, 0);
      expect(r.instante, DateTime.utc(2026, 12, 8, 17));
    });
    test('hoy, pasado mañana y "a las"', () {
      expect(p('llamar a mamá hoy a las 9').fecha, hoy);
      expect(p('llamar a mamá hoy a las 9').hora, 9);
      expect(p('llamar a mamá hoy a las 9').titulo, 'llamar a mamá');
      expect(p('revisión pasado mañana').fecha, Fecha(2026, 12, 9));
      expect(p('revisión pasado mañana').hora, isNull);
    });
    test('de la tarde / noche / mañana', () {
      expect(p('cena el viernes a las 9 de la noche').hora, 21);
      expect(p('cena el viernes a las 9 de la noche').fecha, Fecha(2026, 12, 11));
      expect(p('cena el viernes a las 9 de la noche').titulo, 'cena');
      expect(p('café mañana a las 8 de la mañana').fecha, Fecha(2026, 12, 8));
      expect(p('café mañana a las 8 de la mañana').hora, 8);
      expect(p('recoger paquete a las 5 de la tarde mañana').hora, 17);
    });
    test('días de la semana', () {
      expect(p('reunión lunes 10:30').fecha, Fecha(2026, 12, 14), reason: 'lunes = el próximo, no hoy');
      expect(p('reunión el jueves').fecha, Fecha(2026, 12, 10));
      expect(p('reunión el próximo miércoles').fecha, Fecha(2026, 12, 9));
    });
    test('fechas absolutas', () {
      expect(p('cena de navidad 24/12 21:00').fecha, Fecha(2026, 12, 24));
      expect(p('cena de navidad 24/12 21:00').titulo, 'cena de navidad');
      expect(p('reyes 6 de enero').fecha, Fecha(2027, 1, 6), reason: 'si ya pasó, el año siguiente');
      expect(p('pagar seguro el 15 de marzo de 2027').fecha, Fecha(2027, 3, 15));
      expect(p('cumple 3 dic').fecha, Fecha(2027, 12, 3));
    });
    test('repetición y prioridad', () {
      final r = p('tomar vitamina cada día 9:00 !!');
      expect(r.titulo, 'tomar vitamina');
      expect(r.repeticion, Repeticion.diaria);
      expect(r.prioridad, 2);
      expect(r.hora, 9);
      expect(p('sacar basura cada martes').repeticion, Repeticion.semanal);
      expect(p('sacar basura cada martes').fecha, Fecha(2026, 12, 8));
      expect(p('pagar alquiler cada mes').repeticion, Repeticion.mensual);
      expect(p('pagar alquiler cada mes').fecha, hoy);
    });
    test('en N días / semanas', () {
      expect(p('renovar DNI en 3 días').fecha, Fecha(2026, 12, 10));
      expect(p('renovar DNI dentro de 2 semanas').fecha, Fecha(2026, 12, 21));
    });
    test('sin fecha ni hora: solo título; números normales no son horas', () {
      final r = p('comprar 2 kilos de naranjas');
      expect(r.titulo, 'comprar 2 kilos de naranjas');
      expect(r.fecha, isNull);
      expect(r.hora, isNull);
    });
    test('18h y 9.30', () {
      expect(p('gimnasio 18h').hora, 18);
      expect(p('médico mañana 9.30').minuto, 30);
    });
  });

  group('Notas: papelera de 30 días y búsqueda', () {
    test('purga lo que lleva más de 30 días', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoNotas(db);
      final vieja = await repo.crearNota(titulo: 'vieja');
      final reciente = await repo.crearNota(titulo: 'reciente');
      Tiempo.reloj = () => DateTime.utc(2026, 11, 1);
      await repo.aPapelera(vieja);
      Tiempo.reloj = () => DateTime.utc(2026, 12, 6);
      await repo.aPapelera(reciente);
      Tiempo.reloj = () => DateTime.utc(2026, 12, 7);
      expect(await repo.purgarPapelera(), 1);
      final papelera = await repo.notas(papelera: true).first;
      expect(papelera.map((n) => n.title), ['reciente']);
      Tiempo.reloj = DateTime.now;
      await db.close();
    });
    test('busca en título y texto; fijadas primero', () async {
      final db = BaseDatos(NativeDatabase.memory());
      final repo = RepoNotas(db);
      await repo.crearNota(titulo: 'Recetas', contenido: 'tortilla de patatas');
      final b = await repo.crearNota(titulo: 'Viaje', contenido: 'billetes');
      await repo.crearNota(titulo: 'Patatas bravas', contenido: '');
      await repo.fijar(b, true);
      expect((await repo.notas(busqueda: 'patata').first).map((n) => n.title).toSet(), {'Recetas', 'Patatas bravas'});
      expect((await repo.notas().first).first.title, 'Viaje');
      await db.close();
    });
  });
}
