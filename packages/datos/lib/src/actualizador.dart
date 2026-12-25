import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Lo que publica GitHub Actions junto a cada versión (`actualizacion.json`).
class VersionPublicada {
  const VersionPublicada(this.compilacion, this.archivo, this.sha256);

  final int compilacion;
  final String archivo;
  final String sha256;

  /// null si el JSON no es válido o no trae archivo para [plataforma].
  static VersionPublicada? leer(String texto, String plataforma) {
    try {
      final j = jsonDecode(texto) as Map<String, dynamic>;
      final a = (j['archivos'] as Map<String, dynamic>)[plataforma] as Map<String, dynamic>;
      final v = VersionPublicada(j['compilacion'] as int, a['nombre'] as String, a['sha256'] as String);
      final valido = RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(v.archivo) && RegExp(r'^[0-9a-f]{64}$').hasMatch(v.sha256);
      return valido ? v : null;
    } catch (_) {
      return null;
    }
  }
}

/// Actualización automática en Windows y Linux: baja la versión nueva de las Releases de GitHub
/// en segundo plano y la pone al volver a abrir la app (o al pulsar «Reiniciar y actualizar»).
/// En Android lo hace `Actualizador.kt`; en iPhone no es posible fuera de la App Store.
class Actualizador extends ChangeNotifier {
  Actualizador._();
  static final instancia = Actualizador._();

  /// Número de la compilación de GitHub Actions; 0 al compilar en local (no se actualiza).
  static const compilacion = int.fromEnvironment('COMPILACION');
  static const _cada = Duration(hours: 6);

  String _app = '';
  bool _ocupado = false;
  bool _lista = false;

  /// Hay una versión nueva descargada y comprobada, a falta de reiniciar.
  bool get lista => _lista;

  String get _base => 'https://github.com/danieldiaz06/$_app/releases/latest/download';
  static String? get _appImage => Platform.environment['APPIMAGE'];
  static bool get _disponible => compilacion > 0 && (Platform.isWindows || (Platform.isLinux && _appImage != null));

  Directory get _carpeta => Directory('${Platform.environment['LOCALAPPDATA']}\\MisApps\\$_app\\actualizacion');
  File get _instalador => File('${_carpeta.path}\\instalador.exe');
  File get _ficha => File('${_carpeta.path}\\version.json');

  /// Al arrancar, antes de abrir los datos. En Windows, si quedó una versión descargada, la
  /// instala y cierra esta copia: el instalador vuelve a abrir la app.
  Future<void> iniciar(String app, {bool segundoPlano = false}) async {
    _app = app;
    if (!_disponible) return;
    try {
      if (Platform.isWindows && await _pendiente()) await _instalarWindows(segundoPlano: segundoPlano);
    } catch (e) {
      debugPrint('No se pudo instalar la actualización: $e');
    }
    Timer(const Duration(seconds: 15), comprobar);
    Timer.periodic(_cada, (_) => comprobar());
  }

  Future<void> comprobar() async {
    if (!_disponible || _ocupado || _lista) return;
    _ocupado = true;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final texto = await _texto(http, '$_base/actualizacion.json');
      final v = VersionPublicada.leer(texto, Platform.isWindows ? 'windows' : 'linux');
      if (v == null || v.compilacion <= compilacion) return;
      if (Platform.isWindows) {
        await _carpeta.create(recursive: true);
        await _bajar(http, v, _instalador);
        await _ficha.writeAsString(jsonEncode({'compilacion': v.compilacion, 'sha256': v.sha256}));
      } else {
        // El AppImage en marcha se puede sustituir: la copia abierta sigue con el archivo antiguo.
        final nuevo = File('${_appImage!}.nuevo');
        await _bajar(http, v, nuevo);
        final r = await Process.run('chmod', ['755', nuevo.path]);
        if (r.exitCode != 0) throw FileSystemException('chmod', nuevo.path);
        await nuevo.rename(_appImage!);
      }
      _lista = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Actualización no disponible: $e');
    } finally {
      http.close(force: true);
      _ocupado = false;
    }
  }

  /// Botón «Reiniciar y actualizar».
  Future<void> reiniciar() async {
    if (!_lista) return;
    try {
      if (Platform.isWindows) {
        if (await _pendiente()) await _instalarWindows();
      } else {
        // Espera a que se cierre esta copia: solo puede haber una abierta.
        await Process.start('sh', ['-c', r'sleep 1; exec "$0"', _appImage!], mode: ProcessStartMode.detached);
        exit(0);
      }
    } catch (e) {
      debugPrint('No se pudo reiniciar: $e');
    }
  }

  Future<bool> _pendiente() async {
    if (!await _ficha.exists() || !await _instalador.exists()) return false;
    final j = jsonDecode(await _ficha.readAsString()) as Map<String, dynamic>;
    if ((j['compilacion'] as int) > compilacion && await _suma(_instalador) == j['sha256']) return true;
    // Ya instalada, o archivo incompleto: fuera.
    await _ficha.delete();
    await _instalador.delete();
    return false;
  }

  Future<void> _instalarWindows({bool segundoPlano = false}) async {
    // La ficha se quita antes: si el instalador fallara, no se repetiría en cada arranque.
    await _ficha.delete();
    await Process.start(
      _instalador.path,
      ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/reabrir=${segundoPlano ? '--segundo-plano' : '--actualizada'}'],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }

  static Future<String> _texto(HttpClient http, String url) async {
    final r = await (await http.getUrl(Uri.parse(url))).close();
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    return r.transform(utf8.decoder).join();
  }

  Future<void> _bajar(HttpClient http, VersionPublicada v, File destino) async {
    final r = await (await http.getUrl(Uri.parse('$_base/${v.archivo}'))).close();
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
    await r.pipe(destino.openWrite());
    if (await _suma(destino) != v.sha256) {
      await destino.delete();
      throw const FormatException('La descarga no coincide con su SHA-256');
    }
  }

  static Future<String> _suma(File f) async => (await sha256.bind(f.openRead()).first).toString();
}
