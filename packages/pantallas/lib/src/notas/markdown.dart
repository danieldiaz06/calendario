import 'package:diseno/diseno.dart';
import 'package:material_ui/material_ui.dart';

import 'documento.dart';

final _reEnlaceNota = RegExp(r'\[\[([^\[\]\n]+)\]\]');
final _reUrl = RegExp(r'https?://[^\s)\]]+');
final _reImagen = RegExp(r'!\[([^\]\n]*)\]\((https?://[^\s)]+)\)');

int inicioLinea(String t, int offset) => offset <= 0 ? 0 : t.lastIndexOf('\n', offset - 1) + 1;

/// Títulos de notas enlazadas con [[...]].
List<String> enlacesANotas(String md) =>
    {for (final m in _reEnlaceNota.allMatches(md)) m.group(1)!.trim()}.where((s) => s.isNotEmpty).toList();

/// Direcciones web del texto (incluidas las de [texto](url)), sin las de las imágenes.
List<String> direccionesWeb(String md) {
  final imgs = {for (final m in _reImagen.allMatches(md)) m.group(2)!};
  return {for (final m in _reUrl.allMatches(md)) m.group(0)!}.where((u) => !imgs.contains(u)).toList();
}

/// Texto plano para la vista previa en la lista.
String vistaPrevia(String md, {int max = 140}) {
  final d = Documento.desdeMarkdown(md);
  final partes = <String>[];
  for (var i = 0; i < d.lineas.length; i++) {
    final t = d.contenidoDe(i).trim();
    if (t.isNotEmpty) partes.add(t);
    if (partes.join(' ').length > max) break;
  }
  final s = partes.join(' ');
  return s.length > max ? '${s.substring(0, max)}…' : s;
}

/// Opciones del menú "/" (en el ordenador, para no tener que ir al panel de formato).
class OpcionBloque {
  const OpcionBloque(this.nombre, this.icono, {this.tipo, this.separador = false, this.nota = false, this.imagen = false});
  final String nombre;
  final IconData icono;

  /// Tipo de línea que se pone.
  final TipoLinea? tipo;
  final bool separador;

  /// Empieza un enlace a otra nota ("[[").
  final bool nota;

  /// Elige imágenes del equipo.
  final bool imagen;
}

const opcionesBloque = <OpcionBloque>[
  OpcionBloque('Texto', LucideIcons.type, tipo: TipoLinea.cuerpo),
  OpcionBloque('Título', LucideIcons.heading1, tipo: TipoLinea.titulo),
  OpcionBloque('Encabezado', LucideIcons.heading2, tipo: TipoLinea.encabezado),
  OpcionBloque('Subtítulo', LucideIcons.heading3, tipo: TipoLinea.subtitulo),
  OpcionBloque('Lista', LucideIcons.list, tipo: TipoLinea.vineta),
  OpcionBloque('Lista numerada', LucideIcons.listOrdered, tipo: TipoLinea.numerada),
  OpcionBloque('Lista de tareas', LucideIcons.listTodo, tipo: TipoLinea.tarea),
  OpcionBloque('Cita', LucideIcons.textQuote, tipo: TipoLinea.cita),
  OpcionBloque('Monoespaciado', LucideIcons.code, tipo: TipoLinea.mono),
  OpcionBloque('Imagen', LucideIcons.image, imagen: true),
  OpcionBloque('Separador', LucideIcons.minus, separador: true),
  OpcionBloque('Enlace a nota', LucideIcons.link2, nota: true),
];

/// Si el cursor está tras "/" al inicio de una línea de texto, devuelve (inicio del "/", consulta).
(int, String)? consultaBarra(TextEditingValue v) {
  if (!v.selection.isValid || !v.selection.isCollapsed) return null;
  final c = v.selection.baseOffset;
  final ini = inicioLinea(v.text, c);
  final antes = v.text.substring(ini, c);
  final m = RegExp(r'^(\s*)/([^\s/]{0,20})$').firstMatch(antes);
  if (m == null) return null;
  return (ini + m.group(1)!.length, m.group(2)!);
}

/// Si el cursor está tras "[[" sin cerrar, devuelve (inicio del "[[", consulta).
(int, String)? consultaEnlace(TextEditingValue v) {
  if (!v.selection.isValid || !v.selection.isCollapsed) return null;
  final c = v.selection.baseOffset;
  final ini = inicioLinea(v.text, c);
  final antes = v.text.substring(ini, c);
  final m = RegExp(r'\[\[([^\[\]\n]{0,60})$').firstMatch(antes);
  if (m == null) return null;
  return (ini + m.start, m.group(1)!);
}

List<OpcionBloque> filtrarOpciones(String q) {
  final s = _sinAcentos(q.toLowerCase());
  return opcionesBloque.where((o) => _sinAcentos(o.nombre.toLowerCase()).contains(s)).toList();
}

String _sinAcentos(String s) =>
    s.replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ú', 'u');
