import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

part 'base_datos.g.dart';

/// Columnas comunes de sincronización.
mixin Sincronizable on Table {
  TextColumn get id => text()();
  DateTimeColumn get createdAt => dateTime()();

  /// Hora del servidor (o local mientras está pendiente de subir).
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  // --- Solo locales ---
  /// Hay cambios sin subir.
  BoolColumn get dirty => boolean().withDefault(const Constant(false))();

  /// Revisión local: sube con cada cambio; evita perder ediciones hechas durante una subida.
  IntColumn get rev => integer().withDefault(const Constant(0))();

  /// updated_at del servidor que conocíamos al editar (para detectar conflictos).
  TextColumn get serverUpdatedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Folders extends Table with Sincronizable {
  TextColumn get name => text().withDefault(const Constant(''))();
}

class Notes extends Table with Sincronizable {
  TextColumn get folderId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get content => text().withDefault(const Constant(''))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  DateTimeColumn get trashedAt => dateTime().nullable()();
}

class ReminderLists extends Table with Sincronizable {
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get color => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class Reminders extends Table with Sincronizable {
  TextColumn get listId => text().nullable()();
  TextColumn get parentId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get priority => integer().withDefault(const Constant(0))();

  /// 'yyyy-MM-dd' si no tiene hora.
  TextColumn get dueDate => text().nullable()();

  /// Instante UTC si tiene hora.
  DateTimeColumn get dueAt => dateTime().nullable()();
  TextColumn get repeat => text().withDefault(const Constant('none'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Suena como alarma (iPhone: AlarmKit; Windows: notificación de alarma).
  BoolColumn get alarm => boolean().withDefault(const Constant(false))();

  /// En la papelera desde (se puede recuperar 30 días).
  DateTimeColumn get trashedAt => dateTime().nullable()();
}

class Calendars extends Table with Sincronizable {
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get color => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class Events extends Table with Sincronizable {
  /// Calendario al que pertenece (null = sin calendario). Su color se copia en [color].
  TextColumn get calendarId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get color => integer().withDefault(const Constant(0))();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  DateTimeColumn get startAt => dateTime().nullable()();
  DateTimeColumn get endAt => dateTime().nullable()();
  TextColumn get startDate => text().nullable()();
  TextColumn get endDate => text().nullable()();
  TextColumn get repeat => text().withDefault(const Constant('none'))();
  IntColumn get alertMinutes => integer().nullable()();
  BoolColumn get alarm => boolean().withDefault(const Constant(false))();

  /// Días quitados de la serie ('yyyy-MM-dd' separados por comas): «eliminar solo este».
  TextColumn get excludedDates => text().withDefault(const Constant(''))();

  /// Último día en que empieza una repetición ('yyyy-MM-dd'); null = sin fin.
  TextColumn get repeatUntil => text().nullable()();

  /// En la papelera desde (se puede recuperar 30 días).
  DateTimeColumn get trashedAt => dateTime().nullable()();
}

/// Cursor de descarga por tabla.
class SyncState extends Table {
  TextColumn get tabla => text()();
  TextColumn get cursor => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {tabla};
}

@DriftDatabase(tables: [Folders, Notes, ReminderLists, Reminders, Calendars, Events, SyncState])
class BaseDatos extends _$BaseDatos {
  BaseDatos(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX IF NOT EXISTS notes_dirty ON notes (dirty)');
          await customStatement('CREATE INDEX IF NOT EXISTS reminders_dirty ON reminders (dirty)');
          await customStatement('CREATE INDEX IF NOT EXISTS events_dirty ON events (dirty)');
          await customStatement('CREATE INDEX IF NOT EXISTS reminders_due ON reminders (due_date, due_at)');
        },
        onUpgrade: (m, desde, hasta) async {
          if (desde < 2) {
            await m.addColumn(reminders, reminders.alarm);
            await m.addColumn(events, events.alarm);
          }
          if (desde < 3) {
            await m.createTable(calendars);
            await m.addColumn(events, events.calendarId);
          }
          if (desde < 4) {
            await m.addColumn(reminders, reminders.trashedAt);
            await m.addColumn(events, events.excludedDates);
            await m.addColumn(events, events.repeatUntil);
            await m.addColumn(events, events.trashedAt);
          }
        },
      );

  /// Borra todo (al cerrar sesión).
  Future<void> vaciar() => transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });

  Future<String?> _marca(String nombre) async =>
      (await customSelect('SELECT cursor FROM sync_state WHERE tabla = ?', variables: [Variable(nombre)])
              .getSingleOrNull())
          ?.read<String?>('cursor');

  Future<void> _marcar(String nombre, String valor) => customStatement(
        'INSERT INTO sync_state (tabla, cursor) VALUES (?, ?) '
        'ON CONFLICT(tabla) DO UPDATE SET cursor = excluded.cursor',
        [nombre, valor],
      );

  /// Lo que hay en el dispositivo ya no es solo una copia del servidor: la próxima cuenta lo recibe.
  Future<void> conservarAlCambiarDeCuenta() => _marcar('__conservar', '1');

  /// Deja los datos listos para sincronizar con la cuenta [id]:
  ///  * la misma de antes, o la primera: no cambia nada (lo pendiente se sube);
  ///  * otra, tras usar la app sin servidor o cambiar de servidor: se le sube una copia de todo;
  ///  * otra cuenta del mismo servidor: se vacía lo de la anterior.
  Future<void> prepararCuenta(String id) => transaction(() async {
        final previa = await _marca('__usuario');
        if (previa != null && previa != id) {
          await _marca('__conservar') != null ? await _pasarACuenta(id) : await vaciar();
        }
        await customStatement("DELETE FROM sync_state WHERE tabla = '__conservar'");
        await _marcar('__usuario', id);
      });

  /// Cada fila lleva un identificador nuevo (el viejo puede seguir en la otra cuenta), calculado a partir
  /// del anterior: Calendario y Recordatorios guardan las mismas filas y así no se duplican.
  Future<void> _pasarACuenta(String cuenta) async {
    String nuevo(String id) => const Uuid().v5(Namespace.url.value, '$cuenta/$id');
    const enlaces = {
      'folders': <String>[],
      'notes': ['folder_id'],
      'reminder_lists': <String>[],
      'reminders': ['list_id', 'parent_id'],
      'calendars': <String>[],
      'events': ['calendar_id'],
    };
    for (final MapEntry(key: tabla, value: columnas) in enlaces.entries) {
      await customStatement('DELETE FROM $tabla WHERE deleted_at IS NOT NULL');
      for (final f in await customSelect('SELECT * FROM $tabla').get()) {
        final id = f.read<String>('id');
        await customStatement(
          'UPDATE $tabla SET id = ?, ${[for (final c in columnas) '$c = ?, '].join()}'
          'dirty = 1, rev = rev + 1, server_updated_at = NULL WHERE id = ?',
          [
            nuevo(id),
            for (final c in columnas) f.read<String?>(c) == null ? null : nuevo(f.read<String>(c)),
            id,
          ],
        );
      }
    }
    await customStatement('DELETE FROM sync_state');
    notifyUpdates({for (final t in allTables) TableUpdate.onTable(t)});
  }
}
