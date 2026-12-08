import 'dart:io';

import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remoto_memoria.dart';

BaseDatos memoria() => BaseDatos(NativeDatabase.memory());

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(Tiempo.iniciar);

  group('Sincronización', () {
    test('sube cambios locales y los baja en otro dispositivo', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final a = MotorSync(dbA, servidor, tablasRecordatorios);
      final b = MotorSync(dbB, servidor.otroDispositivo(), tablasRecordatorios);
      final repoA = RepoRecordatorios(dbA);

      final lista = await repoA.crearLista('Casa', 2);
      final id = await repoA.crear(titulo: 'Comprar pan', lista: lista, fecha: Fecha(2026, 12, 8), hora: 18, minuto: 0);
      expect(await a.pendientes(), 2);

      await a.sincronizar();
      expect(a.estado, EstadoSync.alDia);
      expect(await a.pendientes(), 0);
      expect(servidor.datos['reminders']![id]!['title'], 'Comprar pan');
      expect(servidor.datos['reminders']![id]!['due_at'], '2026-12-08T17:00:00.000Z', reason: '18:00 Madrid = 17:00 UTC');

      await b.sincronizar();
      final enB = await RepoRecordatorios(dbB).obtener(id);
      expect(enB!.title, 'Comprar pan');
      expect(enB.dirty, isFalse);
      expect(enB.dueAt, DateTime.utc(2026, 12, 8, 17));
      await dbA.close();
      await dbB.close();
    });

    test('la marca de alarma se sincroniza en recordatorios y eventos', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final a = MotorSync(dbA, servidor, tablasCalendario);
      final b = MotorSync(dbB, servidor.otroDispositivo(), tablasCalendario);
      final r = await RepoRecordatorios(dbA).crear(titulo: 'Pastilla', fecha: Fecha(2026, 12, 9), hora: 8, alarma: true);
      final e = await RepoEventos(dbA).crear(
          titulo: 'Vuelo', todoElDia: false,
          inicio: DateTime.utc(2026, 12, 10, 9), fin: DateTime.utc(2026, 12, 10, 11), avisoMinutos: 60, alarma: true);
      await a.sincronizar();
      expect(servidor.datos['reminders']![r]!['alarm'], isTrue);
      expect(servidor.datos['events']![e]!['alarm'], isTrue);
      await b.sincronizar();
      expect((await RepoRecordatorios(dbB).obtener(r))!.alarm, isTrue);
      expect((await RepoEventos(dbB).obtener(e))!.alarm, isTrue);

      final ev = (await RepoEventos(dbB).obtener(e))!;
      await RepoEventos(dbB).editar(e,
          titulo: ev.title, todoElDia: false, inicio: ev.startAt, fin: ev.endAt, lugar: '', notas: '',
          color: ev.color, repeticion: Repeticion.ninguna, avisoMinutos: 60, alarma: false);
      await b.sincronizar();
      await a.sincronizar();
      expect((await RepoEventos(dbA).obtener(e))!.alarm, isFalse);
      await dbA.close();
      await dbB.close();
    });

    test('una base de datos de la versión 1 se actualiza sin perder datos', () async {
      final f = File('${Directory.systemTemp.createTempSync('v1').path}/v1.sqlite');
      final db1 = BaseDatos(NativeDatabase(f));
      final id = await RepoRecordatorios(db1).crear(titulo: 'Antiguo');
      // Simula el esquema anterior: sin la columna alarm y con user_version 1.
      await db1.customStatement('ALTER TABLE reminders DROP COLUMN alarm');
      await db1.customStatement('ALTER TABLE events DROP COLUMN alarm');
      await db1.customStatement('ALTER TABLE events DROP COLUMN calendar_id');
      await db1.customStatement('DROP TABLE calendars');
      for (final c in ['reminders.trashed_at', 'events.excluded_dates', 'events.repeat_until', 'events.trashed_at']) {
        final [t, col] = c.split('.');
        await db1.customStatement('ALTER TABLE $t DROP COLUMN $col');
      }
      await db1.customStatement('PRAGMA user_version = 1');
      await db1.close();
      final db2 = BaseDatos(NativeDatabase(f));
      final r = await RepoRecordatorios(db2).obtener(id);
      expect(r!.title, 'Antiguo');
      expect(r.alarm, isFalse);
      // La versión 3 añade los calendarios.
      final c = await RepoEventos(db2).crearCalendario('Nuevo', 1);
      final e = await RepoEventos(db2).crear(titulo: 'x', todoElDia: true, fechaInicio: Fecha(2026, 1, 1), calendario: c);
      expect((await RepoEventos(db2).obtener(e))!.calendarId, c);
      // La versión 4 añade la papelera y las excepciones de las series.
      await RepoEventos(db2).quitarOcurrencia(e, Fecha(2026, 1, 1));
      expect((await RepoEventos(db2).obtener(e))!.excludedDates, '2026-01-01');
      await db2.close();
    });

    test('updated_at lo asigna el servidor', () async {
      final servidor = RemotoMemoria();
      final db = memoria();
      final m = MotorSync(db, servidor, tablasNotas);
      final repo = RepoNotas(db);
      final id = await repo.crearNota(titulo: 'Hola');
      await m.sincronizar();
      final local = await (db.select(db.notes)..where((n) => n.id.equals(id))).getSingle();
      expect(local.serverUpdatedAt, servidor.datos['notes']![id]!['updated_at']);
      expect(local.updatedAt.isAtSameMomentAs(DateTime.parse(local.serverUpdatedAt!)), isTrue);
      await db.close();
    });

    test('un cambio sin conexión sobrevive al reinicio y se sube después', () async {
      final dir = await Directory.systemTemp.createTemp('sync_test');
      final archivo = File('${dir.path}/datos.sqlite');
      final servidor = RemotoMemoria()..enLinea = false;

      // 1. Sin conexión: se crea una nota y falla la subida.
      var db = BaseDatos(NativeDatabase(archivo));
      var motor = MotorSync(db, servidor, tablasNotas);
      final id = await RepoNotas(db).crearNota(titulo: 'Escrita en el metro', contenido: 'sin cobertura');
      await motor.sincronizar();
      expect(motor.estado, EstadoSync.sinConexion);
      expect(servidor.datos['notes'], isNull);
      await db.close(); // 2. La app se cierra.

      // 3. Se reabre la app con conexión.
      servidor.enLinea = true;
      db = BaseDatos(NativeDatabase(archivo));
      motor = MotorSync(db, servidor, tablasNotas);
      expect(await motor.pendientes(), 1, reason: 'el cambio sigue pendiente tras reiniciar');
      await motor.sincronizar();
      expect(motor.estado, EstadoSync.alDia);
      expect(servidor.datos['notes']![id]!['title'], 'Escrita en el metro');
      expect(servidor.datos['notes']![id]!['content'], 'sin cobertura');
      expect(await motor.pendientes(), 0);
      await db.close();
      await dir.delete(recursive: true);
    });

    test('una edición durante la subida no se pierde', () async {
      final servidor = RemotoMemoria();
      final db = memoria();
      final repo = RepoNotas(db);
      final id = await repo.crearNota(titulo: 'v1');
      final motor = MotorSync(db, _RemotoQueEdita(servidor, () => repo.guardar(id, titulo: 'v2', contenido: '')),
          tablasNotas);
      await motor.sincronizar();
      expect(await motor.pendientes(), 1, reason: 'v2 sigue pendiente');
      await motor.sincronizar();
      expect(servidor.datos['notes']![id]!['title'], 'v2');
      await db.close();
    });

    test('papelera y borrado definitivo se propagan y la fila deja de verse', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final a = MotorSync(dbA, servidor, tablasCalendario);
      final b = MotorSync(dbB, servidor.otroDispositivo(), tablasCalendario);
      final repoA = RepoEventos(dbA);
      final id = await repoA.crear(titulo: 'Dentista', todoElDia: true, fechaInicio: Fecha(2026, 12, 10));
      await a.sincronizar();
      await b.sincronizar();
      expect(await RepoEventos(dbB).todos().first, hasLength(1));
      await repoA.borrar(id);
      await a.sincronizar();
      expect(servidor.datos['events']![id]!['trashed_at'], isNotNull);
      await b.sincronizar();
      expect(await RepoEventos(dbB).todos().first, isEmpty);
      expect(await RepoEventos(dbB).papelera().first, hasLength(1));
      await repoA.borrarDefinitivo(id);
      await a.sincronizar();
      expect(servidor.datos['events']![id]!['deleted_at'], isNotNull);
      await b.sincronizar();
      expect(await RepoEventos(dbB).papelera().first, isEmpty);
      await dbA.close();
      await dbB.close();
    });

    test('conflicto en recordatorios: gana el último cambio recibido por el servidor', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final a = MotorSync(dbA, servidor, tablasRecordatorios);
      final b = MotorSync(dbB, servidor.otroDispositivo(), tablasRecordatorios);
      final id = await RepoRecordatorios(dbA).crear(titulo: 'original');
      await a.sincronizar();
      await b.sincronizar();

      await RepoRecordatorios(dbA).renombrar(id, 'cambio A');
      await RepoRecordatorios(dbB).renombrar(id, 'cambio B');
      await a.sincronizar(); // A llega primero
      await b.sincronizar(); // B llega después: gana B
      await a.sincronizar();
      expect(servidor.datos['reminders']![id]!['title'], 'cambio B');
      expect((await RepoRecordatorios(dbA).obtener(id))!.title, 'cambio B');
      expect((await RepoRecordatorios(dbB).obtener(id))!.title, 'cambio B');
      expect(servidor.datos['reminders'], hasLength(1), reason: 'en recordatorios no hay copias');
      await dbA.close();
      await dbB.close();
    });

    test('conflicto en notas: gana la última y la perdedora se guarda como copia', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final a = MotorSync(dbA, servidor, tablasNotas);
      final b = MotorSync(dbB, servidor.otroDispositivo(), tablasNotas);
      final id = await RepoNotas(dbA).crearNota(titulo: 'Lista', contenido: 'base');
      await a.sincronizar();
      await b.sincronizar();

      await RepoNotas(dbA).guardar(id, titulo: 'Lista', contenido: 'texto de A');
      await RepoNotas(dbB).guardar(id, titulo: 'Lista', contenido: 'texto de B');
      await a.sincronizar();
      await b.sincronizar(); // B llega después: gana; la versión de A se copia
      await a.sincronizar();

      final notasServidor = servidor.datos['notes']!.values.toList();
      expect(notasServidor, hasLength(2));
      expect(servidor.datos['notes']![id]!['content'], 'texto de B');
      final copia = notasServidor.firstWhere((n) => n['id'] != id);
      expect(copia['content'], 'texto de A');
      expect(copia['title'], 'Lista (copia en conflicto)');

      final enA = await RepoNotas(dbA).notas().first;
      expect(enA.map((n) => n.content), containsAll(['texto de B', 'texto de A']));
      final enB = await RepoNotas(dbB).notas().first;
      expect(enB, hasLength(2));
      await dbA.close();
      await dbB.close();
    });

    test('sin conflicto si el servidor no cambió desde la última descarga', () async {
      final servidor = RemotoMemoria();
      final db = memoria();
      final m = MotorSync(db, servidor, tablasNotas);
      final repo = RepoNotas(db);
      final id = await repo.crearNota(titulo: 'A');
      await m.sincronizar();
      await repo.guardar(id, titulo: 'A', contenido: 'editada');
      await m.sincronizar();
      expect(servidor.datos['notes'], hasLength(1));
      await db.close();
    });

    test('Realtime: un aviso de cambio dispara la descarga', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final remotoB = servidor.otroDispositivo();
      final a = MotorSync(dbA, servidor, tablasRecordatorios);
      final b = MotorSync(dbB, remotoB, tablasRecordatorios)..iniciar(periodo: const Duration(hours: 1));
      await b.sincronizar();
      await RepoRecordatorios(dbA).crear(titulo: 'Llamar');
      await a.sincronizar();
      remotoB.avisar('reminders');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await b.sincronizar();
      expect((await RepoRecordatorios(dbB).todos().first).single.title, 'Llamar');
      await b.detener();
      await dbA.close();
      await dbB.close();
    });

    test('paginación: descarga más filas que el tamaño de página', () async {
      final servidor = RemotoMemoria();
      final dbA = memoria(), dbB = memoria();
      final repo = RepoRecordatorios(dbA);
      for (var i = 0; i < 25; i++) {
        await repo.crear(titulo: 'r$i');
      }
      await MotorSync(dbA, servidor, tablasRecordatorios).sincronizar();
      await MotorSync(dbB, servidor.otroDispositivo(), tablasRecordatorios, tamPagina: 10).sincronizar();
      expect(await RepoRecordatorios(dbB).todos().first, hasLength(25));
      await dbA.close();
      await dbB.close();
    });

    test('un usuario no recibe filas de otro', () async {
      final servidor = RemotoMemoria(usuario: 'ana');
      final dbAna = memoria(), dbLuis = memoria();
      await RepoNotas(dbAna).crearNota(titulo: 'privada');
      await MotorSync(dbAna, servidor, tablasNotas).sincronizar();
      final luis = RemotoMemoria(usuario: 'luis', datos: servidor.datos);
      await MotorSync(dbLuis, luis, tablasNotas).sincronizar();
      expect(await RepoNotas(dbLuis).notas().first, isEmpty);
      await dbAna.close();
      await dbLuis.close();
    });
  });
}

/// Remoto que ejecuta una edición local justo mientras sube (simula carrera).
class _RemotoQueEdita extends RemotoMemoria {
  _RemotoQueEdita(RemotoMemoria base, this.editar) : super(usuario: base.usuario, datos: base.datos);
  final Future<void> Function() editar;
  bool _hecho = false;

  @override
  Future<Map<String, dynamic>> subir(String tabla, Map<String, dynamic> fila) async {
    if (!_hecho) {
      _hecho = true;
      await editar();
    }
    return super.subir(tabla, fila);
  }
}
