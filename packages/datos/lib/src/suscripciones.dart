import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'db/base_datos.dart';
import 'nucleo.dart';
import 'repos/repositorios.dart';

/// Un calendario suscrito por enlace .ics (Canvas, Google, Outlook…). Sus eventos los escribe
/// el servidor (función «suscripciones», cada hora) y en la app son de solo lectura.
class Suscripcion {
  const Suscripcion({required this.id, required this.url, this.actualizada, this.error});

  final String id;
  final String url;
  final DateTime? actualizada;
  final String? error;

  Map<String, dynamic> aJson() => {
        'id': id,
        'source_url': url,
        'source_synced_at': actualizada?.toIso8601String(),
        'source_error': error,
      };

  factory Suscripcion.deJson(Map<String, dynamic> j) => Suscripcion(
        id: j['id'] as String,
        url: (j['source_url'] as String?) ?? '',
        actualizada: DateTime.tryParse((j['source_synced_at'] as String?) ?? '')?.toUtc(),
        error: j['source_error'] as String?,
      );
}

/// Error al suscribirse o actualizar, con un mensaje para el usuario.
class ErrorSuscripcion implements Exception {
  const ErrorSuscripcion(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Calendarios suscritos (por id). Se leen del servidor (no viajan con la sincronización normal)
/// y se guardan en el dispositivo para saber, también sin conexión, qué eventos no se editan.
class Suscripciones extends Notifier<Map<String, Suscripcion>> {
  static const _clave = 'calendarios_suscritos';
  Set<String> _calendariosVistos = {};
  bool _pidiendo = false;

  @override
  Map<String, Suscripcion> build() {
    _leerGuardadas();
    // Un calendario nuevo (de otro dispositivo o recién creado) puede ser una suscripción.
    ref.listen<AsyncValue<List<Calendar>>>(calendariosProvider, (_, s) {
      final ids = {for (final c in s.value ?? const <Calendar>[]) c.id};
      if (ids.difference(_calendariosVistos).isNotEmpty) unawaited(refrescar());
      _calendariosVistos = ids;
    });
    return const {};
  }

  SupabaseClient? get _cliente {
    final n = ref.read(nucleoProvider);
    return n.usuario == null ? null : n.cliente;
  }

  Future<void> _leerGuardadas() async {
    try {
      final s = (await SharedPreferences.getInstance()).getString(_clave);
      if (s == null) return;
      final l = (jsonDecode(s) as List).cast<Map<String, dynamic>>();
      if (state.isEmpty) state = {for (final j in l) j['id'] as String: Suscripcion.deJson(j)};
    } catch (_) {}
  }

  Future<void> _guardar() async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_clave, jsonEncode([for (final s in state.values) s.aJson()]));
    } catch (_) {}
  }

  /// Pone la lista tal cual (pruebas y capturas, sin servidor).
  void usar(Map<String, Suscripcion> suscripciones) => state = suscripciones;

  /// Vuelve a pedir al servidor qué calendarios son suscripciones (y cuándo se actualizaron).
  Future<void> refrescar() async {
    final c = _cliente;
    if (c == null || _pidiendo) return;
    _pidiendo = true;
    try {
      final filas = await c
          .from('calendars')
          .select('id,source_url,source_synced_at,source_error')
          .not('source_url', 'is', null)
          .isFilter('deleted_at', null)
          .timeout(const Duration(seconds: 15));
      state = {for (final j in filas) j['id'] as String: Suscripcion.deJson(j)};
      await _guardar();
    } catch (_) {
      // Sin conexión: se queda lo que había.
    } finally {
      _pidiendo = false;
    }
  }

  Future<Map<String, dynamic>> _pedir(Map<String, dynamic> cuerpo) async {
    final c = _cliente;
    if (c == null) {
      throw const ErrorSuscripcion('Para suscribirte a un calendario, activa antes la sincronización con tu servidor');
    }
    try {
      final r = await c.functions.invoke('suscripciones', body: cuerpo).timeout(const Duration(seconds: 90));
      return (r.data as Map).cast<String, dynamic>();
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map && d['error'] is String ? d['error'] as String : null;
      throw ErrorSuscripcion(msg ??
          (e.status == 404
              ? 'Tu servidor no tiene instalada la función «suscripciones» (está en la guía)'
              : 'No se pudo (error ${e.status})'));
    } on TimeoutException {
      throw const ErrorSuscripcion('El calendario tarda demasiado en responder');
    } catch (e) {
      if (e is ErrorSuscripcion) rethrow;
      throw const ErrorSuscripcion('Sin conexión con el servidor');
    }
  }

  /// Se suscribe a [url] y devuelve el id del calendario nuevo. Sus eventos llegan con la sincronización.
  Future<String> suscribir(String url, {String nombre = '', int color = 0}) async {
    final r = await _pedir({'accion': 'crear', 'url': url.trim(), 'nombre': nombre.trim(), 'color': color});
    await refrescar();
    ref.read(nucleoProvider).sincronizarAhora();
    return r['id'] as String;
  }

  /// Lee ahora el enlace (de uno o de todos) en vez de esperar a la siguiente hora.
  Future<void> actualizar([String? id]) async {
    final r = await _pedir({'accion': 'actualizar', if (id != null) 'id': id});
    await refrescar();
    ref.read(nucleoProvider).sincronizarAhora();
    final errores = [
      for (final c in (r['calendarios'] as List? ?? const []))
        if ((c as Map)['error'] is String) c['error'] as String,
    ];
    if (errores.isNotEmpty) throw ErrorSuscripcion(errores.first);
  }
}

final suscripcionesProvider = NotifierProvider<Suscripciones, Map<String, Suscripcion>>(Suscripciones.new);

/// ¿Se puede editar este evento? No los festivos ni los de calendarios suscritos.
final soloLecturaProvider = Provider<bool Function(Event)>((ref) {
  final suscritos = ref.watch(suscripcionesProvider);
  return (e) => esDiaEspecial(e) || (e.calendarId != null && suscritos.containsKey(e.calendarId));
});
