import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/base_datos.dart';
import '../logica/festivos.dart';
import '../logica/repeticion.dart';
import '../logica/tiempo.dart';

const _uuid = Uuid();
String nuevoId() => _uuid.v4();

/// Base de los repositorios: toda escritura marca la fila como pendiente de subir.
abstract class RepoBase {
  RepoBase(this.db, {this.alCambiar});
  final BaseDatos db;

  /// Se llama tras cada escritura (para programar la sincronización).
  final void Function()? alCambiar;

  DateTime get _ahora => Tiempo.ahoraUtc();

  Future<void> _tocar(TableInfo<Table, dynamic> t, String id, Map<String, Object?> cambios) async {
    final asignaciones = cambios.keys.map((c) => '$c = ?').join(', ');
    await db.customUpdate(
      'UPDATE ${t.actualTableName} SET $asignaciones, updated_at = ?, dirty = 1, rev = rev + 1 WHERE id = ?',
      variables: [for (final v in cambios.values) _variable(v), Variable<DateTime>(_ahora), Variable<String>(id)],
      updates: {t},
      updateKind: UpdateKind.update,
    );
    alCambiar?.call();
  }

  static Variable _variable(Object? v) => switch (v) {
        null => const Variable<Object>(null),
        final bool b => Variable<bool>(b),
        final int i => Variable<int>(i),
        final String s => Variable<String>(s),
        final DateTime d => Variable<DateTime>(d),
        _ => throw ArgumentError('Tipo no soportado: $v'),
      };
}

// =================== NOTAS ===================

class RepoNotas extends RepoBase {
  RepoNotas(super.db, {super.alCambiar});

  static const diasPapelera = 30;

  Stream<List<Folder>> carpetas() => (db.select(db.folders)
        ..where((f) => f.deletedAt.isNull())
        ..orderBy([(f) => OrderingTerm.asc(f.name.collate(Collate.noCase))]))
      .watch();

  /// [carpeta] null = todas. [papelera] = solo las de la papelera.
  Stream<List<Note>> notas({String? carpeta, bool papelera = false, String busqueda = ''}) {
    final q = db.select(db.notes)..where((n) => n.deletedAt.isNull());
    if (papelera) {
      q.where((n) => n.trashedAt.isNotNull());
    } else {
      q.where((n) => n.trashedAt.isNull());
      if (carpeta != null) q.where((n) => n.folderId.equals(carpeta));
    }
    final b = busqueda.trim();
    if (b.isNotEmpty) {
      final patron = '%${b.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      q.where((n) => n.title.like(patron) | n.content.like(patron));
    }
    q.orderBy([
      (n) => OrderingTerm.desc(n.pinned),
      (n) => OrderingTerm.desc(n.updatedAt),
    ]);
    if (b.isEmpty) return q.watch();
    // Las imágenes pegadas van dentro del texto en base64: lo que solo aparece ahí no cuenta.
    final buscado = b.toLowerCase();
    return q.watch().map((l) => l
        .where((n) =>
            !n.content.contains('(data:image/') ||
            n.title.toLowerCase().contains(buscado) ||
            n.content.replaceAll(_reDatosImagen, '').toLowerCase().contains(buscado))
        .toList());
  }

  static final _reDatosImagen = RegExp(r'\(data:image/[^)]*\)');

  Stream<Note?> nota(String id) =>
      (db.select(db.notes)..where((n) => n.id.equals(id))).watchSingleOrNull();

  Future<Note?> notaPorTitulo(String titulo) => (db.select(db.notes)
        ..where((n) => n.deletedAt.isNull() & n.trashedAt.isNull() & n.title.lower().equals(titulo.toLowerCase()))
        ..limit(1))
      .getSingleOrNull();

  Future<List<Note>> buscarTitulos(String texto, {int limite = 8}) => (db.select(db.notes)
        ..where((n) => n.deletedAt.isNull() & n.trashedAt.isNull() & n.title.like('%$texto%'))
        ..orderBy([(n) => OrderingTerm.desc(n.updatedAt)])
        ..limit(limite))
      .get();

  Stream<Map<String?, int>> contadores() {
    final q = db.select(db.notes)..where((n) => n.deletedAt.isNull());
    return q.watch().map((l) {
      final m = <String?, int>{'__todas': 0, '__papelera': 0};
      for (final n in l) {
        if (n.trashedAt != null) {
          m['__papelera'] = m['__papelera']! + 1;
        } else {
          m['__todas'] = m['__todas']! + 1;
          if (n.folderId != null) m[n.folderId] = (m[n.folderId] ?? 0) + 1;
        }
      }
      return m;
    });
  }

  Future<String> crearCarpeta(String nombre) async {
    final id = nuevoId();
    await db.into(db.folders).insert(FoldersCompanion.insert(
        id: id, name: Value(nombre), createdAt: _ahora, updatedAt: _ahora, dirty: const Value(true)));
    alCambiar?.call();
    return id;
  }

  Future<void> renombrarCarpeta(String id, String nombre) =>
      _tocar(db.folders, id, {'name': nombre});

  /// Borra la carpeta y manda sus notas a la papelera.
  Future<void> borrarCarpeta(String id) async {
    final notas = await (db.select(db.notes)..where((n) => n.folderId.equals(id) & n.deletedAt.isNull())).get();
    await db.transaction(() async {
      for (final n in notas) {
        if (n.trashedAt == null) await _tocar(db.notes, n.id, {'trashed_at': _ahora});
      }
      await _tocar(db.folders, id, {'deleted_at': _ahora});
    });
  }

  Future<String> crearNota({String? carpeta, String titulo = '', String contenido = ''}) async {
    final id = nuevoId();
    await db.into(db.notes).insert(NotesCompanion.insert(
          id: id,
          folderId: Value(carpeta),
          title: Value(titulo),
          content: Value(contenido),
          createdAt: _ahora,
          updatedAt: _ahora,
          dirty: const Value(true),
        ));
    alCambiar?.call();
    return id;
  }

  Future<void> guardar(String id, {required String titulo, required String contenido}) => _tocar(db.notes, id, {'title': titulo, 'content': contenido});

  Future<void> fijar(String id, bool fijada) => _tocar(db.notes, id, {'pinned': fijada});

  Future<void> mover(String id, String? carpeta) => _tocar(db.notes, id, {'folder_id': carpeta});

  Future<void> aPapelera(String id) => _tocar(db.notes, id, {'trashed_at': _ahora});

  Future<void> restaurar(String id) => _tocar(db.notes, id, {'trashed_at': null});

  Future<void> borrarDefinitivo(String id) => _tocar(db.notes, id, {'deleted_at': _ahora});

  Future<void> vaciarPapelera() async {
    final l = await (db.select(db.notes)..where((n) => n.deletedAt.isNull() & n.trashedAt.isNotNull())).get();
    for (final n in l) {
      await borrarDefinitivo(n.id);
    }
  }

  /// Borra definitivamente lo que lleva más de 30 días en la papelera.
  Future<int> purgarPapelera() async {
    final limite = _ahora.subtract(const Duration(days: diasPapelera));
    final l = await (db.select(db.notes)
          ..where((n) => n.deletedAt.isNull() & n.trashedAt.isSmallerThanValue(limite)))
        .get();
    for (final n in l) {
      await borrarDefinitivo(n.id);
    }
    return l.length;
  }
}

// =================== RECORDATORIOS ===================

/// Recordatorio con fecha normalizada para las vistas.
extension RecordatorioX on Reminder {
  Fecha? get fecha => dueAt != null ? Fecha.deInstante(dueAt!) : Fecha.parse(dueDate);
  bool get tieneHora => dueAt != null;
  bool get completado => completedAt != null;
  Repeticion get repeticion => Repeticion.de(repeat);

  bool vencido(DateTime ahoraUtc) {
    if (completado) return false;
    if (dueAt != null) return dueAt!.isBefore(ahoraUtc);
    final f = fecha;
    return f != null && f < Fecha.deInstante(ahoraUtc);
  }
}

enum VistaRecordatorios { hoy, programados, todos, completados }

class RepoRecordatorios extends RepoBase {
  RepoRecordatorios(super.db, {super.alCambiar, this.avisos});

  /// Programador de notificaciones (null en tests).
  final AvisosRecordatorios? avisos;

  Stream<List<ReminderList>> listas() => (db.select(db.reminderLists)
        ..where((l) => l.deletedAt.isNull())
        ..orderBy([(l) => OrderingTerm.asc(l.sortOrder), (l) => OrderingTerm.asc(l.createdAt)]))
      .watch();

  Stream<List<Reminder>> todos() => (db.select(db.reminders)
        ..where((r) => r.deletedAt.isNull() & r.trashedAt.isNull())
        ..orderBy([(r) => OrderingTerm.asc(r.sortOrder), (r) => OrderingTerm.asc(r.createdAt)]))
      .watch();

  Future<Reminder?> obtener(String id) =>
      (db.select(db.reminders)..where((r) => r.id.equals(id))).getSingleOrNull();

  Future<String> crearLista(String nombre, int color) async {
    final id = nuevoId();
    final n = await db.reminderLists.count().getSingle();
    await db.into(db.reminderLists).insert(ReminderListsCompanion.insert(
          id: id,
          name: Value(nombre),
          color: Value(color),
          sortOrder: Value(n),
          createdAt: _ahora,
          updatedAt: _ahora,
          dirty: const Value(true),
        ));
    alCambiar?.call();
    return id;
  }

  Future<void> editarLista(String id, String nombre, int color) =>
      _tocar(db.reminderLists, id, {'name': (nombre), 'color': (color)});

  Future<void> borrarLista(String id) async {
    final rs = await (db.select(db.reminders)..where((r) => r.listId.equals(id) & r.deletedAt.isNull())).get();
    for (final r in rs) {
      await borrar(r.id);
    }
    await _tocar(db.reminderLists, id, {'deleted_at': (_ahora)});
  }

  Future<String> crear({
    required String titulo,
    String? lista,
    String? padre,
    Fecha? fecha,
    int? hora,
    int? minuto,
    Repeticion repeticion = Repeticion.ninguna,
    int prioridad = 0,
    String notas = '',
    bool alarma = false,
  }) async {
    final id = nuevoId();
    final n = await db.reminders.count().getSingle();
    await db.into(db.reminders).insert(RemindersCompanion.insert(
          id: id,
          title: Value(titulo),
          listId: Value(lista),
          parentId: Value(padre),
          notes: Value(notas),
          priority: Value(prioridad),
          alarm: Value(alarma),
          dueDate: Value(fecha != null && hora == null ? fecha.iso : null),
          dueAt: Value(fecha != null && hora != null ? fecha.aLas(hora, minuto ?? 0) : null),
          repeat: Value(repeticion.codigo),
          sortOrder: Value(n),
          createdAt: _ahora,
          updatedAt: _ahora,
          dirty: const Value(true),
        ));
    alCambiar?.call();
    await _reprogramar(id);
    return id;
  }

  Future<void> editar(
    String id, {
    required String titulo,
    required String notas,
    required String? lista,
    required Fecha? fecha,
    required int? hora,
    required int? minuto,
    required Repeticion repeticion,
    required int prioridad,
    bool? alarma,
  }) async {
    await _tocar(db.reminders, id, {
      if (alarma != null) 'alarm': (alarma),
      'title': (titulo),
      'notes': (notas),
      'list_id': (lista),
      'due_date': (fecha != null && hora == null ? fecha.iso : null),
      'due_at': (fecha != null && hora != null ? fecha.aLas(hora, minuto ?? 0) : null),
      'repeat': (repeticion.codigo),
      'priority': (prioridad),
    });
    await _reprogramar(id);
  }

  Future<void> renombrar(String id, String titulo) => _tocar(db.reminders, id, {'title': (titulo)});

  /// Mueve la fecha conservando la hora (arrastrar en el calendario).
  Future<void> moverAFecha(String id, Fecha nueva) async {
    final r = await obtener(id);
    if (r == null) return;
    if (r.dueAt != null) {
      final m = Tiempo.aMadrid(r.dueAt!);
      await _tocar(db.reminders, id, {'due_at': (nueva.aLas(m.hour, m.minute))});
    } else {
      await _tocar(db.reminders, id, {'due_date': (nueva.iso)});
    }
    await _reprogramar(id);
  }

  /// Completa. Si se repite, pasa a la siguiente fecha en lugar de completarse.
  Future<void> completar(String id, bool hecho) async {
    final r = await obtener(id);
    if (r == null) return;
    if (hecho && r.repeticion != Repeticion.ninguna && r.fecha != null) {
      final f = r.fecha!;
      final sig = siguiente(f, r.repeticion, f)!;
      if (r.dueAt != null) {
        final m = Tiempo.aMadrid(r.dueAt!);
        await _tocar(db.reminders, id, {'due_at': (sig.aLas(m.hour, m.minute))});
      } else {
        await _tocar(db.reminders, id, {'due_date': (sig.iso)});
      }
    } else {
      await _tocar(db.reminders, id, {'completed_at': (hecho ? _ahora : null)});
      if (hecho) {
        final hijos = await (db.select(db.reminders)
              ..where((x) => x.parentId.equals(id) & x.completedAt.isNull() & x.deletedAt.isNull()))
            .get();
        for (final h in hijos) {
          await _tocar(db.reminders, h.id, {'completed_at': (_ahora)});
          await avisos?.cancelar(h.id);
        }
      }
    }
    await _reprogramar(id);
  }

  /// Manda el recordatorio y sus subtareas a la papelera (se recuperan durante 30 días).
  Future<void> borrar(String id) async {
    final hijos = await (db.select(db.reminders)
          ..where((x) => x.parentId.equals(id) & x.deletedAt.isNull() & x.trashedAt.isNull()))
        .get();
    final t = _ahora;
    for (final h in hijos) {
      await _tocar(db.reminders, h.id, {'trashed_at': t});
      await avisos?.cancelar(h.id);
    }
    await _tocar(db.reminders, id, {'trashed_at': t});
    await avisos?.cancelar(id);
  }

  /// Saca de la papelera el recordatorio y las subtareas que se borraron con él.
  /// Si su lista ya no existe, queda sin lista.
  Future<void> restaurar(String id) async {
    final r = await obtener(id);
    final cuando = r?.trashedAt;
    if (r == null || cuando == null) return;
    final hijos = await (db.select(db.reminders)
          ..where((x) =>
              x.parentId.equals(id) &
              x.deletedAt.isNull() &
              x.trashedAt.isBiggerOrEqualValue(cuando.subtract(const Duration(seconds: 5)))))
        .get();
    final lista = r.listId == null
        ? null
        : await (db.select(db.reminderLists)..where((l) => l.id.equals(r.listId!) & l.deletedAt.isNull())).getSingleOrNull();
    final sinLista = r.listId != null && lista == null;
    for (final h in hijos) {
      await _tocar(db.reminders, h.id, {'trashed_at': null, if (sinLista) 'list_id': null});
      await _reprogramar(h.id);
    }
    await _tocar(db.reminders, id, {'trashed_at': null, if (sinLista) 'list_id': null});
    await _reprogramar(id);
  }

  /// Recordatorios en la papelera (sin las subtareas), los más recientes primero.
  Stream<List<Reminder>> papelera() => (db.select(db.reminders)
        ..where((r) => r.deletedAt.isNull() & r.trashedAt.isNotNull() & r.parentId.isNull())
        ..orderBy([(r) => OrderingTerm.desc(r.trashedAt)]))
      .watch();

  Future<void> borrarDefinitivo(String id) async {
    final hijos = await (db.select(db.reminders)..where((x) => x.parentId.equals(id) & x.deletedAt.isNull())).get();
    for (final h in hijos) {
      await _tocar(db.reminders, h.id, {'deleted_at': _ahora});
    }
    await _tocar(db.reminders, id, {'deleted_at': _ahora});
  }

  /// Borra definitivamente lo que lleva más de 30 días en la papelera.
  Future<int> purgarPapelera() async {
    final limite = _ahora.subtract(const Duration(days: RepoNotas.diasPapelera));
    final l = await (db.select(db.reminders)
          ..where((r) => r.deletedAt.isNull() & r.trashedAt.isSmallerThanValue(limite)))
        .get();
    for (final r in l) {
      await _tocar(db.reminders, r.id, {'deleted_at': _ahora});
    }
    return l.length;
  }

  Future<void> _reprogramar(String id) async {
    final a = avisos;
    if (a == null) return;
    final r = await obtener(id);
    if (r == null || r.deletedAt != null || r.trashedAt != null || r.completedAt != null || r.dueAt == null) {
      await a.cancelar(id);
    } else {
      await a.programar(r);
    }
  }

  /// Recordatorios que pueden tener aviso (para reprogramarlos todos de una vez).
  Future<List<Reminder>> conAviso() => (db.select(db.reminders)
        ..where((r) => r.deletedAt.isNull() & r.trashedAt.isNull() & r.completedAt.isNull() & r.dueAt.isNotNull()))
      .get();

  static List<Reminder> filtrar(List<Reminder> todos, VistaRecordatorios v, {String? lista, DateTime? ahora}) {
    final hoy = Fecha.deInstante(ahora ?? Tiempo.ahoraUtc());
    Iterable<Reminder> l = todos.where((r) => r.parentId == null);
    if (lista != null) {
      l = l.where((r) => r.listId == lista && !r.completado);
    } else {
      switch (v) {
        case VistaRecordatorios.hoy:
          l = l.where((r) => !r.completado && r.fecha != null && r.fecha! <= hoy);
        case VistaRecordatorios.programados:
          l = l.where((r) => !r.completado && r.fecha != null);
        case VistaRecordatorios.todos:
          l = l.where((r) => !r.completado);
        case VistaRecordatorios.completados:
          l = l.where((r) => r.completado);
      }
    }
    final res = l.toList();
    if (v == VistaRecordatorios.completados && lista == null) {
      res.sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    } else {
      res.sort(porFecha);
    }
    return res;
  }

  /// Primero lo que vence antes; lo que no tiene fecha, al final.
  static int porFecha(Reminder a, Reminder b) {
    final fa = a.fecha, fb = b.fecha;
    if (fa != fb) {
      if (fa == null) return 1;
      if (fb == null) return -1;
      return fa.compareTo(fb);
    }
    final ha = a.dueAt, hb = b.dueAt;
    if (ha == null && hb != null) return -1;
    if (hb == null && ha != null) return 1;
    if (ha != null && hb != null && ha != hb) return ha.compareTo(hb);
    if (a.priority != b.priority) return b.priority.compareTo(a.priority);
    if (a.sortOrder != b.sortOrder) return a.sortOrder.compareTo(b.sortOrder);
    return a.createdAt.compareTo(b.createdAt);
  }
}

/// Interfaz para las notificaciones locales (implementada en avisos.dart).
abstract class AvisosRecordatorios {
  Future<void> programar(Reminder r);
  Future<void> cancelar(String id);
}

// =================== EVENTOS ===================

/// Una aparición concreta de un evento (los repetidos generan varias).
class Ocurrencia {
  Ocurrencia(this.evento, this.dia, this.inicio, this.fin);
  final Event evento;

  /// Día de inicio de esta ocurrencia.
  final Fecha dia;

  /// Para eventos con hora: instantes UTC. Para todo el día: null.
  final DateTime? inicio;
  final DateTime? fin;

  /// Último día (inclusive) que ocupa.
  Fecha get ultimoDia {
    if (evento.allDay) {
      final a = Fecha.parse(evento.startDate)!, b = Fecha.parse(evento.endDate)!;
      return dia.sumarDias(a.diasHasta(b));
    }
    return Fecha.deInstante(fin!.subtract(const Duration(microseconds: 1)));
  }
}

class RepoEventos extends RepoBase {
  RepoEventos(super.db, {super.alCambiar, this.avisos});

  final AvisosEventos? avisos;

  Stream<List<Event>> todos() =>
      (db.select(db.events)..where((e) => e.deletedAt.isNull() & e.trashedAt.isNull())).watch();

  // ----- Calendarios -----

  Stream<List<Calendar>> calendarios() => (db.select(db.calendars)
        ..where((c) => c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.createdAt)]))
      .watch();

  Future<Calendar?> calendario(String? id) => id == null
      ? Future.value()
      : (db.select(db.calendars)..where((c) => c.id.equals(id) & c.deletedAt.isNull())).getSingleOrNull();

  Future<String> crearCalendario(String nombre, int color) async {
    final id = nuevoId();
    final n = await db.calendars.count().getSingle();
    await db.into(db.calendars).insert(CalendarsCompanion.insert(
          id: id,
          name: Value(nombre),
          color: Value(color),
          sortOrder: Value(n),
          createdAt: _ahora,
          updatedAt: _ahora,
          dirty: const Value(true),
        ));
    alCambiar?.call();
    return id;
  }

  /// Cambia nombre y color; el color nuevo se aplica a todos sus eventos.
  Future<void> editarCalendario(String id, String nombre, int color) async {
    final antes = await calendario(id);
    await _tocar(db.calendars, id, {'name': (nombre), 'color': (color)});
    if (antes != null && antes.color != color) {
      final es = await (db.select(db.events)..where((e) => e.calendarId.equals(id) & e.deletedAt.isNull())).get();
      for (final e in es) {
        await _tocar(db.events, e.id, {'color': (color)});
      }
    }
  }

  Future<int> eventosDeCalendario(String id) =>
      (db.select(db.events)..where((e) => e.calendarId.equals(id) & e.deletedAt.isNull() & e.trashedAt.isNull()))
          .get()
          .then((l) => l.length);

  /// Borra el calendario y manda sus eventos a la papelera.
  /// [sinPapelera]: los borra del todo (calendarios suscritos: sus eventos están en el enlace).
  Future<void> borrarCalendario(String id, {bool sinPapelera = false}) async {
    final es = await (db.select(db.events)
          ..where((e) => e.calendarId.equals(id) & e.deletedAt.isNull() & e.trashedAt.isNull()))
        .get();
    for (final e in es) {
      if (sinPapelera) {
        await avisos?.cancelar(e.id);
        await _tocar(db.events, e.id, {'deleted_at': (_ahora)});
      } else {
        await borrar(e.id);
      }
    }
    await _tocar(db.calendars, id, {'deleted_at': (_ahora)});
  }

  Future<Event?> obtener(String id) => (db.select(db.events)..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<String> crear({
    required String titulo,
    required bool todoElDia,
    DateTime? inicio,
    DateTime? fin,
    Fecha? fechaInicio,
    Fecha? fechaFin,
    String lugar = '',
    String notas = '',
    int color = 1,
    Repeticion repeticion = Repeticion.ninguna,
    int? avisoMinutos,
    bool alarma = false,
    String? calendario,
    Fecha? repetirHasta,
  }) async {
    final id = nuevoId();
    final cal = await this.calendario(calendario);
    await db.into(db.events).insert(EventsCompanion.insert(
          id: id,
          calendarId: Value(cal?.id),
          title: Value(titulo),
          location: Value(lugar),
          notes: Value(notas),
          color: Value(cal?.color ?? color),
          allDay: Value(todoElDia),
          startAt: Value(todoElDia ? null : inicio),
          endAt: Value(todoElDia ? null : fin),
          startDate: Value(todoElDia ? fechaInicio!.iso : null),
          endDate: Value(todoElDia ? (fechaFin ?? fechaInicio)!.iso : null),
          repeat: Value(repeticion.codigo),
          repeatUntil: Value(repeticion == Repeticion.ninguna ? null : repetirHasta?.iso),
          alertMinutes: Value(avisoMinutos),
          alarm: Value(alarma),
          createdAt: _ahora,
          updatedAt: _ahora,
          dirty: const Value(true),
        ));
    alCambiar?.call();
    await _reprogramar(id);
    return id;
  }

  Future<void> editar(
    String id, {
    required String titulo,
    required bool todoElDia,
    DateTime? inicio,
    DateTime? fin,
    Fecha? fechaInicio,
    Fecha? fechaFin,
    required String lugar,
    required String notas,
    required int color,
    required Repeticion repeticion,
    required int? avisoMinutos,
    bool? alarma,
    String? calendario,
    Fecha? repetirHasta,
  }) async {
    final cal = await this.calendario(calendario);
    await _tocar(db.events, id, {
      'repeat_until': repeticion == Repeticion.ninguna ? null : repetirHasta?.iso,
      if (alarma != null) 'alarm': (alarma),
      'calendar_id': (cal?.id),
      'title': (titulo),
      'location': (lugar),
      'notes': (notas),
      'color': (cal?.color ?? color),
      'all_day': (todoElDia),
      'start_at': (todoElDia ? null : inicio),
      'end_at': (todoElDia ? null : fin),
      'start_date': (todoElDia ? fechaInicio!.iso : null),
      'end_date': (todoElDia ? (fechaFin ?? fechaInicio)!.iso : null),
      'repeat': (repeticion.codigo),
      'alert_minutes': (avisoMinutos),
    });
    await _reprogramar(id);
  }

  /// Desplaza el evento (y toda la serie si se repite) [delta]; [deltaFin] cambia solo el final.
  Future<void> desplazar(String id, {Duration delta = Duration.zero, Duration deltaFin = Duration.zero}) async {
    final e = await obtener(id);
    if (e == null || e.allDay) return;
    final ini = e.startAt!.add(delta);
    var fin = e.endAt!.add(delta + deltaFin);
    if (!fin.isAfter(ini)) fin = ini.add(const Duration(minutes: 15));
    await _tocar(db.events, id, {'start_at': (ini), 'end_at': (fin)});
    await _reprogramar(id);
  }

  /// Mueve un evento de día completo [dias] días.
  Future<void> desplazarDias(String id, int dias) async {
    final e = await obtener(id);
    if (e == null) return;
    if (e.allDay) {
      await _tocar(db.events, id, {
        'start_date': (Fecha.parse(e.startDate)!.sumarDias(dias).iso),
        'end_date': (Fecha.parse(e.endDate)!.sumarDias(dias).iso),
      });
    } else {
      await desplazar(id, delta: Duration(days: dias));
    }
    await _reprogramar(id);
  }

  /// Manda el evento (toda la serie) a la papelera; se recupera durante 30 días.
  Future<void> borrar(String id) async {
    await _tocar(db.events, id, {'trashed_at': _ahora});
    await avisos?.cancelar(id);
  }

  /// «Eliminar solo este»: quita de la serie la repetición que empieza el día [dia].
  Future<void> quitarOcurrencia(String id, Fecha dia) async {
    final e = await obtener(id);
    if (e == null) return;
    final x = excluidasDe(e.excludedDates)..add(dia.iso);
    await _tocar(db.events, id, {'excluded_dates': (x.toList()..sort()).join(',')});
    await _reprogramar(id);
  }

  /// «Eliminar este y los siguientes»: la serie termina el día anterior a [dia].
  /// Si [dia] es el primero, va entera a la papelera.
  Future<void> terminarAntesDe(String id, Fecha dia) async {
    final e = await obtener(id);
    if (e == null) return;
    if (dia <= anclaDe(e)) return borrar(id);
    await _tocar(db.events, id, {'repeat_until': dia.sumarDias(-1).iso});
    await _reprogramar(id);
  }

  /// Día de la primera aparición (en Madrid).
  static Fecha anclaDe(Event e) => e.allDay ? Fecha.parse(e.startDate)! : Fecha.deInstante(e.startAt!);

  /// Saca un evento de la papelera. Si su calendario ya no existe, queda sin calendario.
  Future<void> restaurar(String id) async {
    final e = await obtener(id);
    if (e == null || e.trashedAt == null) return;
    final sinCal = e.calendarId != null && await calendario(e.calendarId) == null;
    await _tocar(db.events, id, {'trashed_at': null, if (sinCal) 'calendar_id': null});
    await _reprogramar(id);
  }

  Stream<List<Event>> papelera() => (db.select(db.events)
        ..where((e) => e.deletedAt.isNull() & e.trashedAt.isNotNull())
        ..orderBy([(e) => OrderingTerm.desc(e.trashedAt)]))
      .watch();

  Future<void> borrarDefinitivo(String id) => _tocar(db.events, id, {'deleted_at': _ahora});

  /// Borra definitivamente lo que lleva más de 30 días en la papelera.
  Future<int> purgarPapelera() async {
    final limite = _ahora.subtract(const Duration(days: RepoNotas.diasPapelera));
    final l = await (db.select(db.events)..where((e) => e.deletedAt.isNull() & e.trashedAt.isSmallerThanValue(limite)))
        .get();
    for (final e in l) {
      await borrarDefinitivo(e.id);
    }
    return l.length;
  }

  Future<void> _reprogramar(String id) async {
    final a = avisos;
    if (a == null) return;
    final e = await obtener(id);
    if (e == null || e.deletedAt != null || e.trashedAt != null || e.alertMinutes == null) {
      await a.cancelar(id);
    } else {
      await a.programar(e);
    }
  }

  /// Eventos con aviso (para reprogramarlos todos de una vez).
  Future<List<Event>> conAviso() =>
      (db.select(db.events)..where((e) => e.deletedAt.isNull() & e.trashedAt.isNull() & e.alertMinutes.isNotNull()))
          .get();

  /// Ocurrencias que se ven entre [desde] y [hasta] (inclusive).
  static List<Ocurrencia> expandir(List<Event> eventos, Fecha desde, Fecha hasta) {
    final res = <Ocurrencia>[];
    for (final e in eventos) {
      final r = Repeticion.de(e.repeat);
      final limite = Fecha.parse(e.repeatUntil);
      final excluidas = excluidasDe(e.excludedDates);
      if (e.allDay) {
        final a = Fecha.parse(e.startDate);
        final b = Fecha.parse(e.endDate);
        if (a == null || b == null) continue;
        for (final f in ocurrenciasEnRango(a, r, desde, hasta,
            duracionDias: a.diasHasta(b), limite: limite, excluidas: excluidas)) {
          res.add(Ocurrencia(e, f, null, null));
        }
      } else {
        if (e.startAt == null || e.endAt == null) continue;
        final m = Tiempo.aMadrid(e.startAt!);
        final ancla = Fecha(m.year, m.month, m.day);
        final dur = e.endAt!.difference(e.startAt!);
        final diasDur = Fecha.deInstante(e.endAt!.subtract(const Duration(microseconds: 1))).diasHasta(ancla) * -1;
        for (final f in ocurrenciasEnRango(ancla, r, desde, hasta,
            duracionDias: diasDur < 0 ? 0 : diasDur, limite: limite, excluidas: excluidas)) {
          final ini = f.aLas(m.hour, m.minute);
          res.add(Ocurrencia(e, f, ini, ini.add(dur)));
        }
      }
    }
    res.sort((a, b) {
      final c = a.dia.compareTo(b.dia);
      if (c != 0) return c;
      if (a.inicio == null) return -1;
      if (b.inicio == null) return 1;
      return a.inicio!.compareTo(b.inicio!);
    });
    return res;
  }
}

abstract class AvisosEventos {
  Future<void> programar(Event e);
  Future<void> cancelar(String id);
}

// =================== FESTIVOS ===================

/// ¿Es un evento fijo de los calendarios «Festivos» o «Días importantes»? (no se edita).
bool esDiaEspecial(Event e) => e.calendarId == idFestivos || e.calendarId == idDiasImportantes;

/// Festivos y días importantes como eventos de todo el día (no se guardan ni se sincronizan).
List<Event> eventosEspeciales(Fecha desde, Fecha hasta) {
  final t = DateTime.utc(2026);
  return [
    for (final d in diasEspeciales(desde, hasta))
      Event(
        id: '${d.calendario}-${d.fecha.iso}-${d.nombre.hashCode}',
        createdAt: t,
        updatedAt: t,
        dirty: false,
        rev: 0,
        calendarId: d.calendario,
        title: d.nombre,
        location: '',
        notes: '',
        color: d.festivo ? colorFestivos : colorDiasImportantes,
        allDay: true,
        startDate: d.fecha.iso,
        endDate: d.fecha.iso,
        repeat: 'none',
        alarm: false,
        excludedDates: '',
      ),
  ];
}
