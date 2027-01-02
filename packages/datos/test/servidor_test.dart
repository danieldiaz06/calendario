import 'dart:convert';
import 'dart:io';

import 'package:datos/datos.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'remoto_memoria.dart';

const _publica = 'sb_publishable_prueba';
const _anterior = Servidor('https://abcd.supabase.co', _publica);

String _jwt(String rol) => 'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode('{"role":"$rol"}'))}.firma';

Matcher _error(String texto) => throwsA(isA<ErrorServidor>().having((e) => e.mensaje, 'mensaje', contains(texto)));

/// Lo justo de Supabase para entrar y sincronizar: cuenta, tablas y filas por usuario.
class SupabaseFalso {
  SupabaseFalso._(this._http) {
    _http.listen(_atender);
  }

  static Future<SupabaseFalso> abrir() async => SupabaseFalso._(await HttpServer.bind('127.0.0.1', 0));

  final HttpServer _http;
  final filas = <String, Map<String, Map<String, dynamic>>>{};
  Set<String> faltan = {};
  bool google = false, registro = true;
  String usuario = '11111111-1111-4111-8111-111111111111';
  var _reloj = DateTime.utc(2026, 12, 8);

  Servidor get servidor => Servidor('http://127.0.0.1:${_http.port}', _publica);
  Future<void> cerrar() => _http.close(force: true);

  Future<void> _atender(HttpRequest p) async {
    final cuerpo = await utf8.decoder.bind(p).join();
    var estado = 200;
    Object? r;
    final ruta = p.uri.path;
    if (p.headers.value('apikey') != _publica) {
      estado = 401;
    } else if (ruta == '/auth/v1/settings') {
      r = {
        'external': {'google': google, 'email': true},
        'disable_signup': !registro,
      };
    } else if (ruta == '/auth/v1/token') {
      final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final datos = base64Url.encode(utf8.encode(jsonEncode({'sub': usuario, 'exp': exp, 'role': 'authenticated'})));
      r = {
        'access_token': 'eyJhbGciOiJIUzI1NiJ9.${datos.replaceAll('=', '')}.ZmlybWE',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': exp,
        'refresh_token': 'r',
        'user': {
          'id': usuario,
          'aud': 'authenticated',
          'email': 'prueba@ejemplo.com',
          'app_metadata': <String, Object>{},
          'user_metadata': <String, Object>{},
          'created_at': '2026-12-08T00:00:00Z',
        },
      };
    } else if (ruta == '/auth/v1/logout') {
      estado = 204;
    } else if (ruta.startsWith('/rest/v1/')) {
      final tabla = ruta.split('/').last;
      final t = filas.putIfAbsent(tabla, () => {});
      if (faltan.contains(tabla)) {
        estado = 404;
      } else if (p.method == 'POST') {
        final j = jsonDecode(cuerpo);
        final f = ((j is List ? j.first : j) as Map).cast<String, dynamic>();
        _reloj = _reloj.add(const Duration(seconds: 1));
        t[f['id'] as String] = {...f, 'updated_at': _reloj.toIso8601String()};
        r = t[f['id']];
      } else {
        r = t.values.toList();
      }
    } else {
      estado = 404;
    }
    p.response
      ..statusCode = estado
      ..headers.contentType = ContentType.json;
    if (r != null) p.response.write(jsonEncode(r));
    await p.response.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() {
    HttpOverrides.global = null; // estas pruebas hablan de verdad con un servidor en este equipo
    Tiempo.iniciar();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Dirección y clave', () {
    test('acepta la dirección de la API, la del panel y la de casa', () {
      expect(Servidor.leer(' abcd.supabase.co/ ', _publica).url, 'https://abcd.supabase.co');
      expect(Servidor.leer('https://abcd.supabase.co/rest/v1/', _publica).url, 'https://abcd.supabase.co');
      expect(Servidor.leer('https://supabase.com/dashboard/project/abcd/settings', _publica).url, 'https://abcd.supabase.co');
      expect(Servidor.leer('http://192.168.1.20:8000', _jwt('anon')).url, 'http://192.168.1.20:8000');
    });

    test('rechaza http fuera de casa y cualquier clave secreta', () {
      expect(() => Servidor.leer('http://ejemplo.com', _publica), _error('https://'));
      expect(() => Servidor.leer('', _publica), _error('dirección'));
      expect(() => Servidor.leer('abcd.supabase.co', 'sb_secret_x'), _error('secreta'));
      expect(() => Servidor.leer('abcd.supabase.co', _jwt('service_role')), _error('secreta'));
      expect(() => Servidor.leer('abcd.supabase.co', 'hola'), _error('no es válida'));
    });

    test('el código lleva los dos datos a otro dispositivo', () {
      final s = Servidor.leer(_anterior.codigo, '');
      expect((s.url, s.clave), (_anterior.url, _anterior.clave));
      expect(() => Servidor.leer(_anterior.codigo.substring(0, 20), ''), _error('incompleto'));
    });
  });

  group('Qué servidor usa cada dispositivo', () {
    test('instalación nueva: pregunta, y no usa el servidor de las versiones anteriores', () async {
      final e = await Servidor.elegida(anterior: _anterior);
      expect(e.hecha, isFalse);
      expect(e.servidor, isNull);
    });

    test('dispositivo que ya sincronizaba: sigue igual, sin preguntar', () async {
      SharedPreferences.setMockInitialValues({'sb-abcd-auth-token': '{}'});
      expect((await Servidor.elegida(anterior: _anterior)).servidor?.url, _anterior.url);
      // Queda guardado: ya no depende de que la sesión siga abierta.
      await (await SharedPreferences.getInstance()).remove('sb-abcd-auth-token');
      expect((await Servidor.elegida(anterior: _anterior)).servidor?.url, _anterior.url);
      expect((await Servidor.elegida()).servidor?.url, _anterior.url);
    });

    test('dispositivo que sincronizaba con la sesión cerrada: conserva el servidor', () async {
      expect((await Servidor.elegida(anterior: _anterior, usadaAntes: true)).servidor?.url, _anterior.url);
    });

    test('quien elige no sincronizar no vuelve al servidor anterior', () async {
      SharedPreferences.setMockInitialValues({'sb-abcd-auth-token': '{}'});
      await Servidor.guardarLocal();
      final e = await Servidor.elegida(anterior: _anterior, usadaAntes: true);
      expect((e.hecha, e.servidor), (true, null));
    });
  });

  group('Comprobar el servidor', () {
    late SupabaseFalso f;
    setUp(() async => f = await SupabaseFalso.abrir());
    tearDown(() => f.cerrar());

    test('dice qué accesos tiene', () async {
      f
        ..google = true
        ..registro = false;
      final a = await f.servidor.comprobar(['notes']);
      expect((a.google, a.registro), (true, false));
    });

    test('explica qué falla', () async {
      f.faltan = {'notes'};
      await expectLater(f.servidor.comprobar(['folders', 'notes']), _error('instalar.sql'));
      await expectLater(Servidor(f.servidor.url, 'otra').comprobar([]), _error('no acepta'));
      final s = f.servidor;
      await f.cerrar();
      await expectLater(s.comprobar([]), _error('No se pudo conectar'));
    });
  });

  test('de local a servidor, a otro servidor y de vuelta a local, sin perder ni duplicar nada', () async {
    final uno = await SupabaseFalso.abrir(), dos = await SupabaseFalso.abrir();
    dos.usuario = '22222222-2222-4222-8222-222222222222';
    final n = Nucleo.local(BaseDatos(NativeDatabase.memory()), tablasRecordatorios, eleccion: const Eleccion.pendiente());
    expect((n.sinElegir, n.listo), (true, false));
    Future<List<String>> titulos() async => [for (final r in await n.recordatorios.todos().first) r.title]..sort();
    Future<void> alDia() async {
      for (var i = 0; i < 100 && (n.motor == null || n.motor!.estado != EstadoSync.alDia); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(n.motor?.estado, EstadoSync.alDia, reason: n.motor?.ultimoError);
    }

    await n.usarLocal();
    expect((n.modoLocal, n.listo), (true, true));
    final lista = await n.recordatorios.crearLista('Casa', 2);
    await n.recordatorios.crear(titulo: 'Pan', lista: lista);

    await n.conectar(uno.servidor, const AccesosServidor());
    expect((n.modoLocal, n.listo), (false, false), reason: 'falta entrar');
    expect(await n.entrar('prueba@ejemplo.com', 'secreto1'), isNull);
    await alDia();
    expect(n.listo, isTrue);
    expect(uno.filas['reminders']!.values.single['title'], 'Pan');
    expect(uno.filas['reminders']!.values.single['list_id'], lista);

    await n.conectar(dos.servidor, const AccesosServidor());
    expect(await n.entrar('prueba@ejemplo.com', 'secreto1'), isNull);
    await alDia();
    expect(await titulos(), ['Pan']);
    final r = dos.filas['reminders']!.values.single, l = dos.filas['reminder_lists']!.values.single;
    expect(r['list_id'], l['id'], reason: 'sigue en su lista');
    expect(l['id'], isNot(lista));
    expect(uno.filas['reminders'], hasLength(1), reason: 'el primero no se toca');

    await n.usarLocal();
    expect((n.modoLocal, n.listo, n.motor), (true, true, null));
    await n.recordatorios.crear(titulo: 'Leche', lista: l['id'] as String);
    expect(await titulos(), ['Leche', 'Pan']);

    // La misma cuenta otra vez: solo sube lo nuevo.
    await n.conectar(dos.servidor, const AccesosServidor());
    expect(await n.entrar('prueba@ejemplo.com', 'secreto1'), isNull);
    await alDia();
    expect(dos.filas['reminders'], hasLength(2));
    expect(await titulos(), ['Leche', 'Pan']);
    await n.usarLocal();
    await n.db.close();
    await uno.cerrar();
    await dos.cerrar();
  });

  test('actualizar un dispositivo con cuenta no toca sus datos', () async {
    final db = BaseDatos(NativeDatabase.memory());
    await db.prepararCuenta('yo');
    final servidor = RemotoMemoria();
    final m = MotorSync(db, servidor, tablasNotas);
    final repo = RepoNotas(db);
    final id = await repo.crearNota(titulo: 'Hola');
    await m.sincronizar();
    final antes = (await db.customSelect('SELECT * FROM notes').get()).map((f) => f.data).toList();
    final marcas = (await db.customSelect('SELECT * FROM sync_state').get()).map((f) => f.data).toList();
    await db.prepararCuenta('yo');
    expect((await db.customSelect('SELECT * FROM notes').get()).map((f) => f.data).toList(), antes);
    expect((await db.customSelect('SELECT * FROM sync_state').get()).map((f) => f.data).toList(), unorderedEquals(marcas));
    expect(antes.single['id'], id);
    // Otra cuenta del mismo servidor no ve lo de la anterior.
    await db.prepararCuenta('otra');
    expect(await db.customSelect('SELECT * FROM notes').get(), isEmpty);
    await db.close();
  });
}
