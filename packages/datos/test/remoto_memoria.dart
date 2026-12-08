import 'dart:async';

import 'package:datos/datos.dart';

/// Servidor en memoria que imita a Supabase: asigna updated_at y filtra por usuario.
class RemotoMemoria implements Remoto {
  RemotoMemoria({this.usuario = 'u1', Map<String, Map<String, Map<String, dynamic>>>? datos})
      : datos = datos ?? {};

  /// tabla -> id -> fila (compartido entre "dispositivos").
  final Map<String, Map<String, Map<String, dynamic>>> datos;
  String usuario;
  bool enLinea = true;
  int subidas = 0;
  final _cambios = StreamController<String>.broadcast();

  static int _tic = 0;

  /// Reloj del servidor estrictamente creciente.
  static String ahora() {
    _tic++;
    return DateTime.utc(2026, 12, 7, 10).add(Duration(microseconds: _tic * 1000)).toIso8601String();
  }

  void _red() {
    if (!enLinea) throw const SinConexion('modo avión');
  }

  RemotoMemoria otroDispositivo() => RemotoMemoria(usuario: usuario, datos: datos);

  @override
  Stream<String> get cambios => _cambios.stream;

  void avisar(String tabla) => _cambios.add(tabla);

  @override
  Future<List<Map<String, dynamic>>> descargar(String tabla, String? desde, int limite) async {
    _red();
    final l = (datos[tabla]?.values ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == usuario)
        .where((r) => desde == null || DateTime.parse(r['updated_at'] as String).isAfter(DateTime.parse(desde)))
        .toList()
      ..sort((a, b) => (a['updated_at'] as String).compareTo(b['updated_at'] as String));
    return l.take(limite).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Future<Map<String, dynamic>?> obtener(String tabla, String id) async {
    _red();
    final r = datos[tabla]?[id];
    if (r == null || r['user_id'] != usuario) return null;
    return Map<String, dynamic>.from(r);
  }

  @override
  Future<Map<String, dynamic>> subir(String tabla, Map<String, dynamic> fila) async {
    _red();
    final t = datos.putIfAbsent(tabla, () => {});
    final id = fila['id'] as String;
    final previa = t[id];
    if (previa != null && previa['user_id'] != usuario) throw StateError('RLS: fila de otro usuario');
    final nueva = {...?previa, ...fila, 'user_id': usuario, 'updated_at': ahora()};
    if (previa != null) nueva['created_at'] = previa['created_at'];
    t[id] = nueva;
    subidas++;
    return Map<String, dynamic>.from(nueva);
  }
}
