/// Descripción de las tablas sincronizadas: nombre y tipo de cada columna
/// tal como existen en Supabase (y con el mismo nombre en SQLite).
enum TipoCol { texto, entero, booleano, instante, fecha }

class EspecTabla {
  const EspecTabla(this.nombre, this.columnas, {this.copiaEnConflicto = false});

  final String nombre;
  final Map<String, TipoCol> columnas;

  /// En notas, la versión perdedora de un conflicto se guarda como copia.
  final bool copiaEnConflicto;
}

const _comunes = {
  'id': TipoCol.texto,
  'created_at': TipoCol.instante,
  'updated_at': TipoCol.instante,
  'deleted_at': TipoCol.instante,
};

const especFolders = EspecTabla('folders', {..._comunes, 'name': TipoCol.texto});

const especNotes = EspecTabla(
  'notes',
  {
    ..._comunes,
    'folder_id': TipoCol.texto,
    'title': TipoCol.texto,
    'content': TipoCol.texto,
    'pinned': TipoCol.booleano,
    'trashed_at': TipoCol.instante,
  },
  copiaEnConflicto: true,
);

const especReminderLists = EspecTabla('reminder_lists', {
  ..._comunes,
  'name': TipoCol.texto,
  'color': TipoCol.entero,
  'sort_order': TipoCol.entero,
});

const especReminders = EspecTabla('reminders', {
  ..._comunes,
  'list_id': TipoCol.texto,
  'parent_id': TipoCol.texto,
  'title': TipoCol.texto,
  'notes': TipoCol.texto,
  'priority': TipoCol.entero,
  'due_date': TipoCol.fecha,
  'due_at': TipoCol.instante,
  'repeat': TipoCol.texto,
  'completed_at': TipoCol.instante,
  'sort_order': TipoCol.entero,
  'alarm': TipoCol.booleano,
  'trashed_at': TipoCol.instante,
});

const especCalendars = EspecTabla('calendars', {
  ..._comunes,
  'name': TipoCol.texto,
  'color': TipoCol.entero,
  'sort_order': TipoCol.entero,
});

const especEvents = EspecTabla('events', {
  ..._comunes,
  'calendar_id': TipoCol.texto,
  'title': TipoCol.texto,
  'location': TipoCol.texto,
  'notes': TipoCol.texto,
  'color': TipoCol.entero,
  'all_day': TipoCol.booleano,
  'start_at': TipoCol.instante,
  'end_at': TipoCol.instante,
  'start_date': TipoCol.fecha,
  'end_date': TipoCol.fecha,
  'repeat': TipoCol.texto,
  'alert_minutes': TipoCol.entero,
  'alarm': TipoCol.booleano,
  'excluded_dates': TipoCol.texto,
  'repeat_until': TipoCol.fecha,
  'trashed_at': TipoCol.instante,
});

/// Tablas que usa cada app.
const tablasNotas = [especFolders, especNotes];
const tablasRecordatorios = [especReminderLists, especReminders];
const tablasCalendario = [especCalendars, especEvents, especReminderLists, especReminders];

/// La app única (Agenda) usa todas.
const tablasAgenda = [especFolders, especNotes, especReminderLists, especReminders, especCalendars, especEvents];
