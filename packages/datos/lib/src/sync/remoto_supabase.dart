import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'esquema.dart';
import 'remoto.dart';

/// Remoto real: Supabase (PostgREST + Realtime). Usa solo la clave publicable;
/// el acceso a las filas lo limita RLS a las del usuario.
class RemotoSupabase implements Remoto {
  RemotoSupabase(this.cliente, List<EspecTabla> tablas) {
    _canal = cliente.channel('cambios-${DateTime.now().microsecondsSinceEpoch}');
    for (final t in tablas) {
      _canal!.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t.nombre,
        callback: (_) => _cambios.add(t.nombre),
      );
    }
    _canal!.subscribe();
  }

  final SupabaseClient cliente;
  final _cambios = StreamController<String>.broadcast();
  RealtimeChannel? _canal;

  @override
  Stream<String> get cambios => _cambios.stream;

  Future<void> cerrar() async {
    if (_canal != null) await cliente.removeChannel(_canal!);
    await _cambios.close();
  }

  String get _usuario {
    final u = cliente.auth.currentUser;
    if (u == null) throw const SinConexion('sin sesión');
    return u.id;
  }

  Future<T> _red<T>(Future<T> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 20));
    } on SocketException catch (e) {
      throw SinConexion(e.message);
    } on TimeoutException {
      throw const SinConexion('tiempo agotado');
    } on HttpException catch (e) {
      throw SinConexion(e.message);
    } on AuthRetryableFetchException catch (e) {
      throw SinConexion(e.message);
    } on PostgrestException catch (e) {
      // Errores de red envueltos por el cliente HTTP.
      if (e.message.contains('SocketException') || e.message.contains('ClientException')) {
        throw SinConexion(e.message);
      }
      rethrow;
    } on Exception catch (e) {
      final s = '$e';
      if (s.contains('ClientException') || s.contains('SocketException') || s.contains('Failed host lookup')) {
        throw SinConexion(s);
      }
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> descargar(String tabla, String? desde, int limite) {
    _usuario;
    return _red(() async {
      var q = cliente.from(tabla).select();
      if (desde != null) q = q.gt('updated_at', desde);
      final r = await q.order('updated_at', ascending: true).limit(limite);
      return List<Map<String, dynamic>>.from(r);
    });
  }

  @override
  Future<Map<String, dynamic>?> obtener(String tabla, String id) {
    _usuario;
    return _red(() => cliente.from(tabla).select().eq('id', id).maybeSingle());
  }

  @override
  Future<Map<String, dynamic>> subir(String tabla, Map<String, dynamic> fila) {
    final u = _usuario;
    return _red(() => cliente
        .from(tabla)
        .upsert({...fila, 'user_id': u}, onConflict: 'id')
        .select()
        .single());
  }
}
