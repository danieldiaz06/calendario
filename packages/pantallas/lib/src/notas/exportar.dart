import 'dart:io';

import 'package:datos/datos.dart';
import 'package:file_selector/file_selector.dart' as fs;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Nombre de archivo válido en Windows e iOS a partir del título.
String nombreArchivo(String titulo) {
  var s = titulo.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'[. ]+$'), '');
  if (s.length > 80) s = s.substring(0, 80).trim();
  return '${s.isEmpty ? 'Nota' : s}.md';
}

/// El archivo .md lleva el título como encabezado y después el contenido tal cual (ya es Markdown).
String contenidoMarkdown(Note n) {
  final t = n.title.trim();
  final c = n.content.trimRight();
  if (t.isEmpty) return '$c\n';
  return c.isEmpty ? '# $t\n' : '# $t\n\n$c\n';
}

/// Exporta la nota a .md: en Windows con "Guardar como"; en iPhone con el menú Compartir
/// (desde ahí se puede "Guardar en Archivos"). Devuelve un mensaje para el usuario o null si se cancela.
Future<String?> exportarNota(Note n, {Rect? origen}) async {
  final nombre = nombreArchivo(n.title);
  final datos = contenidoMarkdown(n);
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final destino = await fs.getSaveLocation(
      suggestedName: nombre,
      acceptedTypeGroups: const [fs.XTypeGroup(label: 'Markdown', extensions: ['md'])],
    );
    if (destino == null) return null;
    var ruta = destino.path;
    if (!ruta.toLowerCase().endsWith('.md')) ruta = '$ruta.md';
    await File(ruta).writeAsString(datos);
    return 'Exportada a $ruta';
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}${Platform.pathSeparator}$nombre');
  await f.writeAsString(datos);
  final r = await SharePlus.instance.share(ShareParams(
    files: [XFile(f.path, mimeType: 'text/markdown')],
    sharePositionOrigin: origen,
  ));
  return r.status == ShareResultStatus.success ? 'Nota exportada' : null;
}
