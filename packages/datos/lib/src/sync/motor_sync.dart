import 'dart:async';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/base_datos.dart';
import 'esquema.dart';
import 'remoto.dart';

enum EstadoSync { sinCuenta, sincronizando, alDia, pendiente, sinConexion, error }

/// Sincronización offline-first:
///  * la interfaz solo lee y escribe en SQLite (Drift);
///  * las filas con `dirty = 1` se suben (sobreviven a reinicios porque están en disco);
///  * se descargan las filas con updated_at posterior al cursor;
///  * conflicto: gana el último cambio que recibe el servidor. Una fila local pendiente
///    se sube después y por tanto gana; en notas, la versión del servidor que pierde
///    se guarda como copia.
class MotorSync {
  MotorSync(this.db, this.remoto, this.tablas, {this.tamPagina = 500});

  final BaseDatos db;
  final Remoto remoto;
  final List<EspecTabla> tablas;
  final int tamPagina;

  final _estado = StreamController<EstadoSync>.broadcast();
  EstadoSync _ultimo = EstadoSync.pendiente;
  Stream<EstadoSync> get estados => _estado.stream;
  EstadoSync get estado => _ultimo;
  String? ultimoError;

  Future<void>? _enCurso;
  bool _repetir = false;
  StreamSubscription<String>? _subCambios;
  Timer? _temporizador;
  Timer? _retardo;

  void _poner(EstadoSync e) {
    _ultimo = e;
    if (!_estado.isClosed) _estado.add(e);
  }

  /// Arranca escucha de Realtime y sincronización periódica.
  void iniciar({Duration periodo = const Duration(minutes: 1)}) {
    _subCambios ??= remoto.cambios.listen((t) {
      if (tablas.any((e) => e.nombre == t)) programar(const Duration(milliseconds: 300));
    });
    _temporizador ??= Timer.periodic(periodo, (_) => sincronizar());
    sincronizar();
  }

  /// Sincroniza tras un breve retardo (agrupa ediciones seguidas).
  void programar([Duration retardo = const Duration(seconds: 1)]) {
    _retardo?.cancel();
    _retardo = Timer(retardo, sincronizar);
  }

  Future<void> detener() async {
    _retardo?.cancel();
    _temporizador?.cancel();
    _temporizador = null;
    await _subCambios?.cancel();
    _subCambios = null;
    await _enCurso;
    await _estado.close();
  }

  /// Sube lo pendiente y baja lo nuevo. Nunca lanza: deja el estado en [estado].
  Future<void> sincronizar() {
    if (_enCurso != null) {
      _repetir = true;
      return _enCurso!;
    }
    final f = _ejecutar().whenComplete(() {
      _enCurso = null;
      if (_repetir) {
        _repetir = false;
        sincronizar();
      }
    });
    _enCurso = f;
    return f;
  }

  Future<void> _ejecutar() async {
    _poner(EstadoSync.sincronizando);
    try {
      for (final t in tablas) {
        await _subir(t);
      }
      for (final t in tablas) {
        await _bajar(t);
      }
      ultimoError = null;
      _poner(await pendientes() > 0 ? EstadoSync.pendiente : EstadoSync.alDia);
    } on SinConexion catch (e) {
      ultimoError = e.detalle;
      _poner(EstadoSync.sinConexion);
    } catch (e) {
      ultimoError = '$e';
      _poner(EstadoSync.error);
    }
  }

  /// Número de filas locales sin subir.
  Future<int> pendientes() async {
    var n = 0;
    for (final t in tablas) {
      final r = await db.customSelect('SELECT COUNT(*) AS n FROM ${t.nombre} WHERE dirty = 1').getSingle();
      n += r.read<int>('n');
    }
    return n;
  }

  TableInfo<Table, dynamic> _tabla(String nombre) =>
      db.allTables.firstWhere((t) => t.actualTableName == nombre);

  // ---------------- Subida ----------------

  Future<void> _subir(EspecTabla t) async {
    final filas = await db.customSelect('SELECT * FROM ${t.nombre} WHERE dirty = 1').get();
    for (final f in filas) {
      final datos = f.data;
      final id = datos['id'] as String;
      final rev = datos['rev'] as int;
      final base = datos['server_updated_at'] as String?;
      final json = aRemoto(t, datos)..remove('updated_at');

      if (t.copiaEnConflicto) {
        final actual = await remoto.obtener(t.nombre, id);
        if (actual != null && !_mismoInstante(actual['updated_at'] as String?, base) && _difiere(t, actual, json)) {
          await _guardarCopia(t, actual);
        }
      }

      final servidor = await remoto.subir(t.nombre, json);
      final su = servidor['updated_at'] as String;
      final tabla = _tabla(t.nombre);
      // Solo se limpia si nadie editó la fila mientras subía.
      final n = await db.customUpdate(
        'UPDATE ${t.nombre} SET dirty = 0, server_updated_at = ?, updated_at = ? WHERE id = ? AND rev = ?',
        variables: [Variable(su), Variable(_instanteLocal(su)), Variable(id), Variable(rev)],
        updates: {tabla},
      );
      if (n == 0) {
        await db.customUpdate(
          'UPDATE ${t.nombre} SET server_updated_at = ? WHERE id = ?',
          variables: [Variable(su), Variable(id)],
          updates: {tabla},
        );
      }
    }
  }

  bool _difiere(EspecTabla t, Map<String, dynamic> servidor, Map<String, dynamic> local) {
    for (final c in ['title', 'content', 'deleted_at', 'trashed_at', 'folder_id']) {
      if (!t.columnas.containsKey(c)) continue;
      final a = servidor[c];
      final b = local[c];
      if (t.columnas[c] == TipoCol.instante) {
        if ((a == null) != (b == null)) return true;
        continue;
      }
      if ('${a ?? ''}' != '${b ?? ''}') return true;
    }
    return false;
  }

  Future<void> _guardarCopia(EspecTabla t, Map<String, dynamic> perdedora) async {
    if (perdedora['deleted_at'] != null) return;
    final copia = Map<String, dynamic>.from(perdedora)
      ..remove('user_id')
      ..remove('updated_at')
      ..['id'] = const Uuid().v4()
      ..['pinned'] = false
      ..['created_at'] = DateTime.now().toUtc().toIso8601String();
    final titulo = (perdedora['title'] as String?)?.trim() ?? '';
    copia['title'] = '${titulo.isEmpty ? 'Sin título' : titulo} (copia en conflicto)';
    final guardada = await remoto.subir(t.nombre, copia);
    await _escribirLocal(t, guardada);
  }

  // ---------------- Bajada ----------------

  Future<void> _bajar(EspecTabla t) async {
    final cur = await db
        .customSelect('SELECT cursor FROM sync_state WHERE tabla = ?', variables: [Variable(t.nombre)])
        .getSingleOrNull();
    String? cursor = cur?.read<String?>('cursor');
    while (true) {
      final filas = await remoto.descargar(t.nombre, cursor, tamPagina);
      if (filas.isEmpty) break;
      await db.transaction(() async {
        for (final r in filas) {
          await _aplicarRemota(t, r);
        }
      });
      cursor = filas.last['updated_at'] as String;
      await db.customStatement(
        'INSERT INTO sync_state (tabla, cursor) VALUES (?, ?) '
        'ON CONFLICT(tabla) DO UPDATE SET cursor = excluded.cursor',
        [t.nombre, cursor],
      );
      if (filas.length < tamPagina) break;
    }
  }

  Future<void> _aplicarRemota(EspecTabla t, Map<String, dynamic> r) async {
    final local = await db.customSelect(
      'SELECT dirty, server_updated_at FROM ${t.nombre} WHERE id = ?',
      variables: [Variable(r['id'] as String)],
    ).getSingleOrNull();
    if (local != null) {
      // Cambio local pendiente: se subirá después y ganará (último en llegar al servidor).
      if (local.read<bool>('dirty')) return;
      if (_mismoInstante(local.read<String?>('server_updated_at'), r['updated_at'] as String?)) return;
    }
    await _escribirLocal(t, r);
  }

  Future<void> _escribirLocal(EspecTabla t, Map<String, dynamic> r) async {
    final cols = t.columnas.keys.toList();
    final valores = <Object?>[for (final c in cols) _aLocal(t.columnas[c]!, r[c])];
    final todas = [...cols, 'dirty', 'rev', 'server_updated_at'];
    final marcas = List.filled(todas.length, '?').join(', ');
    final set = [for (final c in todas.where((c) => c != 'id' && c != 'rev')) '$c = excluded.$c'].join(', ');
    await db.customUpdate(
      'INSERT INTO ${t.nombre} (${todas.join(', ')}) VALUES ($marcas) '
      'ON CONFLICT(id) DO UPDATE SET $set',
      variables: [
        for (final Object? v in [...valores, false, 0, r['updated_at']]) _variable(v),
      ],
      updates: {_tabla(t.nombre)},
    );
  }

  // ---------------- Conversión ----------------

  /// Fila SQLite -> JSON del servidor.
  static Map<String, dynamic> aRemoto(EspecTabla t, Map<String, dynamic> fila) {
    final m = <String, dynamic>{};
    t.columnas.forEach((c, tipo) {
      final v = fila[c];
      m[c] = switch (tipo) {
        TipoCol.booleano => v == null ? false : (v is bool ? v : v == 1),
        TipoCol.instante => v == null ? null : _leerInstante(v as Object).toUtc().toIso8601String(),
        _ => v,
      };
    });
    return m;
  }

  static Object? _aLocal(TipoCol tipo, Object? v) {
    if (v == null) return null;
    return switch (tipo) {
      TipoCol.booleano => v == true || v == 1,
      TipoCol.instante => _instanteLocal(v as String),
      TipoCol.fecha => (v as String).substring(0, 10),
      TipoCol.entero => (v as num).toInt(),
      TipoCol.texto => v as String,
    };
  }

  static String _instanteLocal(String iso) => DateTime.parse(iso).toUtc().toIso8601String();

  static DateTime _leerInstante(Object v) {
    if (v is DateTime) return v;
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true);
    return DateTime.parse(v as String);
  }

  static Variable _variable(Object? v) => switch (v) {
        null => const Variable(null),
        final bool b => Variable<bool>(b),
        final int i => Variable<int>(i),
        final String s => Variable<String>(s),
        _ => Variable<String>('$v'),
      };

  static bool _mismoInstante(String? a, String? b) {
    if (a == null || b == null) return a == b;
    return DateTime.parse(a).isAtSameMomentAs(DateTime.parse(b));
  }
}
