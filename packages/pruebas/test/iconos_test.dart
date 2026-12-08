// Genera el icono de Agenda (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

/// Agenda: hoja de calendario blanca con franja superior suave y un check índigo,
/// sobre fondo índigo degradado. Minimalista y legible en tamaño pequeño.
void agenda(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, t, t), fondo());
  hoja(c);
}

Paint fondo() => Paint()
  ..shader = ui.Gradient.linear(
      const Offset(0, 0), const Offset(t, t), const [Color(0xFF7075F2), Color(0xFF4247CC)]);

/// Hoja de calendario con check. Colores cambiables para las versiones oscura y tintada de iOS.
void hoja(Canvas c,
    {Color papel = Colors.white,
    Color franja = const Color(0xFFE3E4FD),
    Color anillas = Colors.white,
    Color check = const Color(0xFF5156DB),
    bool sombra = true}) {
  // Sombra suave bajo la hoja.
  final h = RRect.fromLTRBR(262, 252, 762, 772, const Radius.circular(112));
  if (sombra) {
    c.drawRRect(
      h.shift(const Offset(0, 18)),
      Paint()
        ..color = const Color(0xFF1E2080).withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 36),
    );
  }
  c.drawRRect(h, Paint()..color = papel);
  c.save();
  c.clipRRect(h);
  c.drawRect(const Rect.fromLTRB(262, 252, 762, 382), Paint()..color = franja);
  c.restore();
  // Dos anillas.
  for (final x in [402.0, 622.0]) {
    c.drawRRect(RRect.fromLTRBR(x - 22, 212, x + 22, 300, const Radius.circular(22)), Paint()..color = anillas);
  }
  // Check.
  c.drawPath(
    Path()
      ..moveTo(392, 572)
      ..lineTo(478, 652)
      ..lineTo(636, 488),
    Paint()
      ..color = check
      ..style = PaintingStyle.stroke
      ..strokeWidth = 56
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

/// iOS modo oscuro: fondo transparente (iOS pone el suyo oscuro) y hoja índigo.
void agendaOscuro(Canvas c) => hoja(c,
    papel: const Color(0xFF6E73F5),
    franja: const Color(0xFF9A9EFF),
    anillas: const Color(0xFF9A9EFF),
    check: Colors.white,
    sombra: false);

/// iOS tintado: en escala de grises sobre negro; iOS lo colorea con el tono elegido.
void agendaTintado(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = Colors.black);
  hoja(c,
      papel: Colors.white,
      franja: const Color(0xFFBDBDBD),
      anillas: Colors.white,
      check: Colors.black,
      sombra: false);
}

/// Windows: esquinas redondeadas y un poco de margen, como los iconos de Windows 11.
void agendaWindows(Canvas c) {
  const m = 40.0;
  final forma = RRect.fromLTRBR(m, m, t - m, t - m, const Radius.circular(210));
  c.save();
  c.clipRRect(forma);
  c.drawRect(const Rect.fromLTWH(0, 0, t, t), fondo());
  hoja(c);
  c.restore();
}

Future<void> guardar(String app, void Function(Canvas) dibujar, [String nombre = 'icono']) async {
  final rec = ui.PictureRecorder();
  dibujar(Canvas(rec));
  final img = await rec.endRecording().toImage(t.toInt(), t.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('../../apps/$app/assets/$nombre.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png!.buffer.asUint8List());
}

void main() {
  test('genera el icono', () async {
    await guardar('agenda', agenda);
    await guardar('agenda', agendaOscuro, 'icono_oscuro');
    await guardar('agenda', agendaTintado, 'icono_tintado');
    await guardar('agenda', agendaWindows, 'icono_windows');
  }, skip: Platform.environment['ICONOS'] != '1');
}
