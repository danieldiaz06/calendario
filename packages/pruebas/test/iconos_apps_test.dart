// Genera los iconos de las apps separadas (Calendario, Recordatorios y Notas), con el
// mismo estilo que los de Apple. Dibujados con código: sin imágenes de terceros.
// Uso: ICONOS=1 flutter test test/iconos_apps_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pruebas/pruebas.dart';

const t = 1024.0;

/// Cómo se dibuja cada versión del icono.
enum Version {
  /// iPhone y Android: fondo blanco (claro, como en la pantalla de inicio de Apple).
  claro,

  /// iOS 18 en modo oscuro: sin fondo (iOS pone el suyo casi negro).
  oscuro,

  /// iOS 18 tintado: en grises sobre negro; iOS lo colorea con el tono elegido.
  tintado,

  /// Windows: el icono claro en un cuadrado redondeado, con las esquinas transparentes.
  windows,
}

const rojo = Color(0xFFFF3B30);
const naranja = Color(0xFFFF9500);
const azul = Color(0xFF007AFF);
const amarillo = Color(0xFFFFCC00);

bool _oscuro(Version v) => v == Version.oscuro || v == Version.tintado;

/// Fondo blanco con un degradado muy suave (como los iconos de Apple). En Windows, con las
/// esquinas redondeadas; en oscuro, sin fondo (y negro en tintado).
void fondo(Canvas c, Version v) {
  if (v == Version.oscuro) return;
  if (v == Version.tintado) {
    c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = Colors.black);
    return;
  }
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, t), const [Color(0xFFFFFFFF), Color(0xFFF1F1F3)]),
  );
}

/// Windows: el icono claro dentro de un cuadrado redondeado, con sombra suave y borde fino.
void enMarcoWindows(Canvas c, void Function(Canvas, Version) dibujar) {
  final r = RRect.fromLTRBR(48, 40, t - 48, t - 56, const Radius.circular(200));
  c.drawRRect(
    r.shift(const Offset(0, 12)),
    Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
  );
  c.save();
  c.clipRRect(r);
  c.translate(r.left, r.top);
  c.scale(r.width / t, r.height / t);
  dibujar(c, Version.claro);
  c.restore();
  c.drawRRect(
    r.deflate(2),
    Paint()
      ..color = const Color(0xFFD4D4D8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4,
  );
}

void texto(
  Canvas c,
  String s, {
  required double tamano,
  required Color color,
  required FontWeight peso,
  required double y,
  double espacio = 0,
}) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: TextAlign.center, fontFamily: 'packages/diseno/Inter'))
    ..pushStyle(
      ui.TextStyle(
        color: color,
        fontSize: tamano,
        fontWeight: peso,
        letterSpacing: espacio,
        fontFamily: 'packages/diseno/Inter',
        fontFamilyFallback: const ['Inter'],
      ),
    )
    ..addText(s);
  final p = b.build()..layout(const ui.ParagraphConstraints(width: t));
  c.drawParagraph(p, Offset(0, y));
}

/// Calendario: el día de la semana en rojo y el número grande debajo.
/// (iOS no deja que otras apps cambien el icono cada día sin avisar, así que la fecha es fija.)
void calendario(Canvas c, Version v) {
  fondo(c, v);
  {
    final rojoV = v == Version.tintado ? const Color(0xFFB0B0B0) : rojo;
    final numero = _oscuro(v) ? Colors.white : const Color(0xFF1C1C1E);
    texto(c, 'miércoles', tamano: 150, color: rojoV, peso: FontWeight.w500, y: 120, espacio: -2);
    texto(c, '9', tamano: 600, color: numero, peso: FontWeight.w400, y: 230, espacio: -20);
  }
}

/// Notas: franja amarilla arriba, una línea de puntos y renglones grises.
void notas(Canvas c, Version v) {
  fondo(c, v);
  {
    final tinta = v == Version.tintado;
    final franja = tinta ? const Color(0xFFD8D8D8) : amarillo;
    final renglon = _oscuro(v) ? const Color(0xFF5A5A5E) : const Color(0xFFD1D1D6);
    final puntos = _oscuro(v) ? const Color(0xFF8E8E93) : const Color(0xFFB4B4BA);

    c.save();
    // Franja amarilla con un brillo suave.
    c.drawRect(
      const Rect.fromLTWH(0, 0, t, 300),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(0, 300),
          tinta ? [franja, franja] : const [Color(0xFFFFD84D), Color(0xFFFFC700)],
        ),
    );
    c.restore();

    // Línea de puntos bajo la franja.
    for (var x = 30.0; x < t - 20; x += 52) {
      c.drawCircle(Offset(x, 352), 9, Paint()..color = puntos);
    }
    // Renglones.
    for (var i = 0; i < 4; i++) {
      final y = 500.0 + i * 140;
      c.drawRect(Rect.fromLTWH(0, y, t, 12), Paint()..color = renglon);
    }
  }
}

/// Recordatorios: tres círculos de colores (con un aro blanco dentro) y sus líneas.
void recordatorios(Canvas c, Version v) {
  fondo(c, v);
  {
    final tinta = v == Version.tintado;
    final colores = tinta
        ? const [Color(0xFFEDEDED), Color(0xFFB8B8B8), Color(0xFF8A8A8A)]
        : const [azul, rojo, naranja];
    final linea = _oscuro(v) ? const Color(0xFF5A5A5E) : const Color(0xFFD1D1D6);
    final hueco = v == Version.oscuro ? Colors.transparent : (tinta ? Colors.black : Colors.white);
    for (var i = 0; i < 3; i++) {
      final y = 262.0 + i * 250;
      const x = 262.0;
      final centro = Offset(x, y);
      c.saveLayer(Rect.fromCircle(center: centro, radius: 110), Paint());
      c.drawCircle(centro, 96, Paint()..color = colores[i]);
      // Aro interior (blanco en claro; transparente en oscuro).
      c.drawCircle(
        centro,
        66,
        Paint()
          ..color = hueco
          ..blendMode = v == Version.oscuro ? BlendMode.clear : BlendMode.srcOver
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16,
      );
      c.restore();
      c.drawRRect(RRect.fromLTRBR(430, y - 10, 880, y + 10, const Radius.circular(10)), Paint()..color = linea);
    }
  }
}

Future<void> guardar(String app, void Function(Canvas, Version) dibujar, Version v, String nombre) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  if (v == Version.windows) {
    enMarcoWindows(c, dibujar);
  } else {
    dibujar(c, v);
  }
  final img = await rec.endRecording().toImage(t.toInt(), t.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('../../apps/$app/assets/$nombre.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png!.buffer.asUint8List());
}

void main() {
  setUpAll(cargarFuentes);

  test('genera los iconos de Calendario, Recordatorios y Notas', () async {
    for (final (app, dibujar) in [('calendario', calendario), ('recordatorios', recordatorios), ('notas', notas)]) {
      await guardar(app, dibujar, Version.claro, 'icono');
      await guardar(app, dibujar, Version.oscuro, 'icono_oscuro');
      await guardar(app, dibujar, Version.tintado, 'icono_tintado');
      await guardar(app, dibujar, Version.windows, 'icono_windows');
    }
  }, skip: Platform.environment['ICONOS'] != '1');
}
