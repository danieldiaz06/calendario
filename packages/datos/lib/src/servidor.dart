import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Dirección y clave pública de un servidor Supabase (en su web o propio, con Docker).
class Servidor {
  const Servidor(this.url, this.clave);

  final String url;
  final String clave;

  static const _prefijo = 'misapps1:';
  static const _claveUrl = 'servidor_url', _claveClave = 'servidor_clave', _claveModo = 'modo_datos';

  /// Lo que se copia en un dispositivo y se pega en otro para no escribir los dos datos.
  /// Solo lleva la clave pública: sin entrar con la cuenta no da acceso a nada.
  String get codigo => _prefijo + base64Url.encode(utf8.encode(jsonEncode({'u': url, 'k': clave})));

  /// Entiende la dirección y la clave, o un código copiado de otro dispositivo en cualquiera de los dos.
  /// Lanza [ErrorServidor] si algo no vale.
  static Servidor leer(String direccion, String clave) {
    for (final t in [direccion.trim(), clave.trim()]) {
      if (!t.startsWith(_prefijo)) continue;
      try {
        final j = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(t.substring(_prefijo.length)))));
        return leer((j as Map)['u'] as String, j['k'] as String);
      } on ErrorServidor {
        rethrow;
      } catch (_) {
        throw const ErrorServidor('El código está incompleto. Cópialo otra vez.');
      }
    }
    return Servidor(_url(direccion.trim()), _clavePublica(clave.trim()));
  }

  static String _url(String t) {
    if (t.isEmpty) throw const ErrorServidor('Escribe la dirección de tu servidor.');
    final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
    if (u == null || u.host.isEmpty || !(u.isScheme('https') || u.isScheme('http'))) {
      throw const ErrorServidor('La dirección no es válida. Se parece a https://abcd.supabase.co');
    }
    // La dirección del panel también vale: lleva dentro el identificador del proyecto.
    final panel = RegExp(r'^/dashboard/project/([a-z0-9]+)').firstMatch(u.path);
    if (u.host == 'supabase.com' && panel != null) return 'https://${panel[1]}.supabase.co';
    if (u.isScheme('http') && !_redLocal(u.host)) {
      throw const ErrorServidor('La dirección tiene que empezar por https://');
    }
    return u.hasPort ? '${u.scheme}://${u.host}:${u.port}' : '${u.scheme}://${u.host}';
  }

  /// Sin cifrar solo se admite dentro de casa (Supabase con Docker en la red local).
  static bool _redLocal(String host) {
    if (host == 'localhost' || host.endsWith('.local')) return true;
    final ip = InternetAddress.tryParse(host);
    if (ip == null || ip.type != InternetAddressType.IPv4) return false;
    final b = ip.rawAddress;
    return b[0] == 127 || b[0] == 10 || (b[0] == 192 && b[1] == 168) || (b[0] == 172 && b[1] >= 16 && b[1] < 32);
  }

  static String _clavePublica(String t) {
    if (t.isEmpty) throw const ErrorServidor('Escribe la clave pública (publishable).');
    const secreta = ErrorServidor('Esa es la clave secreta: no la pongas en ninguna app. Usa la pública (publishable).');
    if (t.startsWith('sb_secret_')) throw secreta;
    if (t.startsWith('sb_publishable_')) return t;
    final partes = t.split('.');
    if (partes.length == 3) {
      try {
        final j = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1])))) as Map;
        if (j['role'] == 'anon') return t;
        if (j['role'] == 'service_role') throw secreta;
      } on ErrorServidor {
        rethrow;
      } catch (_) {}
    }
    throw const ErrorServidor('La clave no es válida. Empieza por sb_publishable_ (o es la «anon», más larga).');
  }

  /// Pregunta al servidor si la clave vale, si tiene las [tablas] y qué accesos admite.
  Future<AccesosServidor> comprobar(Iterable<String> tablas) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    Future<(int, String)> pedir(String ruta) async {
      final p = await http.getUrl(Uri.parse('$url$ruta'));
      p.headers.set('apikey', clave);
      final r = await p.close();
      return (r.statusCode, await r.transform(utf8.decoder).join());
    }

    try {
      return await () async {
        final (estado, texto) = await pedir('/auth/v1/settings');
        if (estado == 401 || estado == 403) throw const ErrorServidor('El servidor no acepta esa clave.');
        if (estado != 200) throw ErrorServidor('Ahí no responde un servidor Supabase (error $estado).');
        final j = jsonDecode(texto) as Map<String, dynamic>;
        for (final t in tablas) {
          // Sin sesión no deja leer (401), pero si la tabla no existe responde 404.
          if ((await pedir('/rest/v1/$t?select=id&limit=1')).$1 == 404) {
            throw const ErrorServidor('Al servidor le faltan las tablas: ejecuta instalar.sql (paso 2 de la guía).');
          }
        }
        return AccesosServidor(
          google: (j['external'] as Map?)?['google'] == true,
          registro: j['disable_signup'] != true,
        );
      }()
          .timeout(const Duration(seconds: 25));
    } on ErrorServidor {
      rethrow;
    } on FormatException {
      throw const ErrorServidor('Ahí no responde un servidor Supabase.');
    } catch (_) {
      throw const ErrorServidor('No se pudo conectar. Revisa la dirección y la conexión.');
    } finally {
      http.close(force: true);
    }
  }

  // ---------------- Lo elegido en este dispositivo ----------------

  Future<void> guardar() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_claveUrl, url);
    await p.setString(_claveClave, clave);
    await p.setString(_claveModo, 'servidor');
  }

  static Future<void> guardarLocal() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_claveModo, 'local');
    await p.remove(_claveUrl);
    await p.remove(_claveClave);
  }

  /// Qué se eligió en este dispositivo. [anterior] es el servidor que llevaban dentro las versiones
  /// que no dejaban elegir: solo lo conserva quien ya lo usaba ([usadaAntes], o con su sesión guardada).
  /// En una instalación nueva no se usa nunca.
  static Future<Eleccion> elegida({Servidor? anterior, bool usadaAntes = false}) async {
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
    } catch (_) {}
    final url = p?.getString(_claveUrl), clave = p?.getString(_claveClave);
    if (url != null && clave != null) {
      // Si es el de siempre, manda la clave de esta versión (por si se ha cambiado).
      return Eleccion.con(url == anterior?.url ? anterior! : Servidor(url, clave));
    }
    if (p?.getString(_claveModo) == 'local') return const Eleccion.local();
    if (anterior != null) {
      final sesion = 'sb-${Uri.parse(anterior.url).host.split('.').first}-auth-token';
      if (usadaAntes || (p?.containsKey(sesion) ?? false)) {
        try {
          await anterior.guardar();
        } catch (_) {}
        return Eleccion.con(anterior);
      }
    }
    return const Eleccion.pendiente();
  }
}

/// Lo elegido al abrir la app por primera vez.
class Eleccion {
  const Eleccion.pendiente() : hecha = false, servidor = null;
  const Eleccion.local() : hecha = true, servidor = null;
  const Eleccion.con(Servidor this.servidor) : hecha = true;

  final bool hecha;
  final Servidor? servidor;
}

/// Formas de entrar que tiene activadas un servidor.
class AccesosServidor {
  const AccesosServidor({this.google = true, this.registro = true});

  final bool google;
  final bool registro;
}

/// Un problema con el servidor, con un mensaje para el usuario.
class ErrorServidor implements Exception {
  const ErrorServidor(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}
