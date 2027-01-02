import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';

/// Averigua si un enlace lleva a una imagen, para ponerla a la vista en la nota.
abstract final class ImagenesWeb {
  /// Si [url] es una imagen (los tests ponen otra).
  static Future<bool> Function(String url) esImagen = _esImagen;

  /// La imagen de [url]: ella misma o, si es una página, la que enseña al compartirla.
  static Future<String> Function(String url) imagenDe = _imagenDe;
}

const _espera = Duration(seconds: 6);
const _extensiones = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

/// La dirección, si el texto es solo una dirección web.
String? soloDireccion(String texto) {
  final t = texto.trim();
  if (!RegExp(r'^https?://[^\s()<>]+$', caseSensitive: false).hasMatch(t)) return null;
  final u = Uri.tryParse(t);
  return u == null || u.host.isEmpty ? null : t;
}

bool acabaComoImagen(String url) {
  final ruta = Uri.tryParse(url)?.path.toLowerCase() ?? '';
  return ruta.contains('.') && _extensiones.contains(ruta.split('.').last);
}

/// Flutter no dibuja SVG.
bool _tipoImagen(ContentType? t) => t?.primaryType == 'image' && t?.subType != 'svg+xml';

Future<bool> _esImagen(String url) async {
  final cliente = HttpClient()..connectionTimeout = _espera;
  try {
    // HEAD: solo pregunta qué es; no descarga ni gasta los enlaces de un solo uso.
    final r = await (await cliente.headUrl(Uri.parse(url))).close().timeout(_espera);
    if (r.statusCode == HttpStatus.ok && r.headers.contentType != null) return _tipoImagen(r.headers.contentType);
  } catch (e) {
    debugPrint('Enlace: $e');
  } finally {
    cliente.close(force: true);
  }
  return acabaComoImagen(url); // sin conexión, o no admite HEAD
}

Future<String> _imagenDe(String url) async {
  final cliente = HttpClient()..connectionTimeout = _espera;
  try {
    final r = await (await cliente.getUrl(Uri.parse(url))).close().timeout(_espera);
    if (r.headers.contentType?.mimeType != 'text/html') return url;
    final b = BytesBuilder(copy: false);
    await for (final trozo in r.timeout(_espera)) {
      b.add(trozo);
      if (b.length > 512 * 1024) break; // la cabecera de la página va al principio
    }
    final base = r.redirects.isEmpty ? Uri.parse(url) : Uri.parse(url).resolveUri(r.redirects.last.location);
    return imagenDePagina(utf8.decode(b.takeBytes(), allowMalformed: true), base) ?? url;
  } catch (e) {
    debugPrint('Enlace: $e');
    return url;
  } finally {
    cliente.close(force: true);
  }
}

/// La imagen que una página da para las vistas previas (og:image o twitter:image).
String? imagenDePagina(String html, Uri base) {
  String? atributo(String etiqueta, String nombre) {
    final m = RegExp('\\b$nombre\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')', caseSensitive: false).firstMatch(etiqueta);
    return m?.group(1) ?? m?.group(2);
  }

  for (final m in RegExp(r'<meta\b[^>]*>', caseSensitive: false).allMatches(html)) {
    final clave = (atributo(m[0]!, 'property') ?? atributo(m[0]!, 'name'))?.toLowerCase();
    if (!const {'og:image', 'og:image:url', 'og:image:secure_url', 'twitter:image'}.contains(clave)) continue;
    final valor = atributo(m[0]!, 'content')?.replaceAll('&amp;', '&').trim();
    if (valor == null || valor.isEmpty) continue;
    final u = Uri.tryParse(valor);
    if (u == null) continue;
    final entera = base.resolveUri(u);
    // En Markdown un paréntesis cerraría la dirección antes de tiempo.
    if (entera.isScheme('http') || entera.isScheme('https')) return direccionMarkdown('$entera');
  }
  return null;
}

String direccionMarkdown(String url) =>
    url.replaceAll(' ', '%20').replaceAll('(', '%28').replaceAll(')', '%29');
