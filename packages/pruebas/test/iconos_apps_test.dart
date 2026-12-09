// Genera los iconos de las apps separadas (Calendario, Recordatorios y Notas).
// Diseño propio, en el estilo limpio de los iconos de iPhone pero con otros colores y otra
// composición (no son copias de los de Apple). Dibujados con código: sin imágenes de terceros.
//
// Además del PNG de 1024 px (iPhone y Android), crea el .ico de Windows con cada tamaño
// dibujado aparte (16 a 256 px): así se ven nítidos en la barra de tareas.
// Uso: ICONOS=1 flutter test test/iconos_apps_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

const t = 1024.0;

enum Version {
  /// iPhone y Android: fondo claro.
  claro,

  /// iOS 18 en modo oscuro: sin fondo (iOS pone el suyo casi negro).
  oscuro,

  /// iOS 18 tintado: en grises sobre negro; iOS lo colorea con el tono elegido.
  tintado,
}

// Colores propios.
const coral = Color(0xFFF25C54);
const coralOscuro = Color(0xFFD93F3A);
const ambar = Color(0xFFFFB238);
const ambarOscuro = Color(0xFFF59A1B);
const turquesa = Color(0xFF14B8A6);
const violeta = Color(0xFF8B5CF6);
const rosa = Color(0xFFFB6F92);

bool _oscuro(Version v) => v != Version.claro;

void fondo(Canvas c, Version v) {
  if (v == Version.oscuro) return;
  if (v == Version.tintado) {
    c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = Colors.black);
    return;
  }
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, t), const [Color(0xFFFFFFFF), Color(0xFFEFF0F3)]),
  );
}

void texto(Canvas c, String s,
    {required double tamano, required Color color, required FontWeight peso, required double y, double espacio = 0}) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: TextAlign.center, fontFamily: 'packages/diseno/Inter'))
    ..pushStyle(ui.TextStyle(
      color: color,
      fontSize: tamano,
      fontWeight: peso,
      letterSpacing: espacio,
      fontFamily: 'packages/diseno/Inter',
    ))
    ..addText(s);
  final p = b.build()..layout(const ui.ParagraphConstraints(width: t));
  c.drawParagraph(p, Offset(0, y));
}

/// Calendario: franja coral arriba con el día de la semana en blanco y el número grande debajo.
/// [simple]: para tamaños muy pequeños (solo la franja y el número, más gruesos).
void calendario(Canvas c, Version v, {bool simple = false}) {
  fondo(c, v);
  final tinta = v == Version.tintado;
  final banda = Rect.fromLTWH(0, 0, t, simple ? 300 : 280);
  c.drawRect(
    banda,
    Paint()
      ..shader = ui.Gradient.linear(banda.topCenter, banda.bottomCenter,
          tinta ? const [Color(0xFFDADADA), Color(0xFFBDBDBD)] : const [coral, coralOscuro]),
  );
  if (!simple) {
    texto(c, 'MIÉ', tamano: 150, color: tinta ? Colors.black : Colors.white, peso: FontWeight.w700, y: 52, espacio: 8);
  }
  final numero = _oscuro(v) ? Colors.white : const Color(0xFF24242A);
  texto(c, '9',
      tamano: simple ? 640 : 560, color: numero, peso: simple ? FontWeight.w700 : FontWeight.w600, y: simple ? 250 : 300);
}

/// Notas: franja ámbar con un borde ondulado suave y renglones de distinta longitud.
void notas(Canvas c, Version v, {bool simple = false}) {
  fondo(c, v);
  final tinta = v == Version.tintado;
  final alto = simple ? 330.0 : 290.0;
  final banda = Path()
    ..moveTo(0, 0)
    ..lineTo(t, 0)
    ..lineTo(t, alto - 18)
    ..quadraticBezierTo(t * 0.75, alto + 18, t * 0.5, alto)
    ..quadraticBezierTo(t * 0.25, alto - 18, 0, alto + 6)
    ..close();
  c.drawPath(
    banda,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, alto),
          tinta ? const [Color(0xFFE0E0E0), Color(0xFFC4C4C4)] : const [ambar, ambarOscuro]),
  );
  final renglon = Paint()
    ..color = _oscuro(v) ? const Color(0xFF6A6A70) : const Color(0xFFC9CAD1)
    ..strokeCap = StrokeCap.round
    ..strokeWidth = simple ? 70 : 34;
  final lineas =
      simple ? const [(560.0, 860.0), (780.0, 620.0)] : const [(470.0, 860.0), (610.0, 800.0), (750.0, 860.0), (890.0, 560.0)];
  for (final (y, fin) in lineas) {
    c.drawLine(Offset(164, y), Offset(fin, y), renglon);
  }
}

/// Recordatorios: casillas redondas de colores (la primera marcada) con sus líneas.
void recordatorios(Canvas c, Version v, {bool simple = false}) {
  fondo(c, v);
  final tinta = v == Version.tintado;
  final colores =
      tinta ? const [Color(0xFFEDEDED), Color(0xFFB8B8B8), Color(0xFF8A8A8A)] : const [turquesa, violeta, rosa];
  final linea = _oscuro(v) ? const Color(0xFF6A6A70) : const Color(0xFFC9CAD1);
  final filas = simple ? 2 : 3;
  final paso = simple ? 360.0 : 250.0;
  final y0 = simple ? 332.0 : 262.0;
  final radio = simple ? 120.0 : 92.0;
  final largos = [860.0, 760.0, 820.0];
  for (var i = 0; i < filas; i++) {
    final y = y0 + i * paso;
    final centro = Offset(250, y);
    if (i == 0) {
      // Marcada: círculo lleno con un check.
      c.drawCircle(centro, radio, Paint()..color = colores[0]);
      c.drawPath(
        Path()
          ..moveTo(centro.dx - radio * 0.42, centro.dy + radio * 0.02)
          ..lineTo(centro.dx - radio * 0.1, centro.dy + radio * 0.34)
          ..lineTo(centro.dx + radio * 0.46, centro.dy - radio * 0.3),
        Paint()
          ..color = tinta ? Colors.black : Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = radio * 0.26
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      c.drawCircle(
        centro,
        radio - radio * 0.11,
        Paint()
          ..color = colores[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = radio * 0.22,
      );
    }
    c.drawLine(
      Offset(420, y),
      Offset(largos[i], y),
      Paint()
        ..color = linea
        ..strokeWidth = simple ? 70 : 36
        ..strokeCap = StrokeCap.round,
    );
  }
}

typedef Dibujo = void Function(Canvas c, Version v, {bool simple});

/// Windows: el icono claro dentro de un cuadrado redondeado. A tamaños pequeños, con menos margen,
/// sin sombra y en versión simple (más grueso), para que se lea bien.
void enMarcoWindows(Canvas c, Dibujo dibujar, double lado) {
  final pequeno = lado <= 32;
  final margen = pequeno ? lado * 0.02 : lado * 0.06;
  final r = RRect.fromLTRBR(margen, margen, lado - margen, lado - margen * (pequeno ? 1 : 1.35),
      Radius.circular((lado - 2 * margen) * 0.22));
  if (!pequeno) {
    c.drawRRect(
      r.shift(Offset(0, lado * 0.012)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, lado * 0.015),
    );
  }
  c.save();
  c.clipRRect(r);
  c.translate(r.left, r.top);
  c.scale(r.width / t, r.height / t);
  dibujar(c, Version.claro, simple: lado <= 24);
  c.restore();
  c.drawRRect(
    r.deflate(lado * 0.004 + 0.25),
    Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (lado * 0.008).clamp(0.5, 3),
  );
}

Future<Uint8List> png(int lado, void Function(Canvas) dibujar) async {
  final rec = ui.PictureRecorder();
  dibujar(Canvas(rec));
  final img = await rec.endRecording().toImage(lado, lado);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// .ico con varias imágenes PNG (Windows Vista en adelante las admite).
Uint8List ico(List<(int, Uint8List)> imagenes) {
  final b = BytesBuilder();
  final cab = ByteData(6)
    ..setUint16(0, 0, Endian.little)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, imagenes.length, Endian.little);
  b.add(cab.buffer.asUint8List());
  var desplazamiento = 6 + 16 * imagenes.length;
  for (final (lado, datos) in imagenes) {
    final e = ByteData(16)
      ..setUint8(0, lado >= 256 ? 0 : lado)
      ..setUint8(1, lado >= 256 ? 0 : lado)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(6, 32, Endian.little)
      ..setUint32(8, datos.length, Endian.little)
      ..setUint32(12, desplazamiento, Endian.little);
    b.add(e.buffer.asUint8List());
    desplazamiento += datos.length;
  }
  for (final (_, datos) in imagenes) {
    b.add(datos);
  }
  return b.toBytes();
}

Future<void> guardar(String ruta, Uint8List datos) async {
  final f = File(ruta);
  await f.parent.create(recursive: true);
  await f.writeAsBytes(datos);
}

void main() {
  setUpAll(cargarFuentes);

  test('genera los iconos de Calendario, Recordatorios y Notas', () async {
    final apps = <(String, Dibujo)>[('calendario', calendario), ('recordatorios', recordatorios), ('notas', notas)];
    for (final (app, dibujar) in apps) {
      final base = '../../apps/$app';
      await guardar('$base/assets/icono.png', await png(1024, (c) => dibujar(c, Version.claro)));
      await guardar('$base/assets/icono_oscuro.png', await png(1024, (c) => dibujar(c, Version.oscuro)));
      await guardar('$base/assets/icono_tintado.png', await png(1024, (c) => dibujar(c, Version.tintado)));
      await guardar('$base/assets/icono_windows.png', await png(1024, (c) => enMarcoWindows(c, dibujar, 1024)));
      // Vista previa de los tamaños pequeños, para revisarlos.
      for (final l in [16, 24, 32, 48]) {
        await guardar('build/iconos/${app}_$l.png', await png(l, (c) => enMarcoWindows(c, dibujar, l.toDouble())));
      }
      final tamanos = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256];
      final imagenes = [
        for (final l in tamanos) (l, await png(l, (c) => enMarcoWindows(c, dibujar, l.toDouble()))),
      ];
      await guardar('$base/windows/runner/resources/app_icon.ico', ico(imagenes));
    }
  }, skip: Platform.environment['ICONOS'] != '1');
}
