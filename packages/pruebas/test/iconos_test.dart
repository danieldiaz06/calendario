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
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()
      ..shader = ui.Gradient.linear(
          const Offset(0, 0), const Offset(t, t), const [Color(0xFF7075F2), Color(0xFF4247CC)]),
  );
  // Sombra suave bajo la hoja.
  final hoja = RRect.fromLTRBR(262, 252, 762, 772, const Radius.circular(112));
  c.drawRRect(
    hoja.shift(const Offset(0, 18)),
    Paint()
      ..color = const Color(0xFF1E2080).withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 36),
  );
  c.drawRRect(hoja, Paint()..color = Colors.white);
  c.save();
  c.clipRRect(hoja);
  c.drawRect(const Rect.fromLTRB(262, 252, 762, 382), Paint()..color = const Color(0xFFE3E4FD));
  c.restore();
  // Dos anillas.
  for (final x in [402.0, 622.0]) {
    c.drawRRect(RRect.fromLTRBR(x - 22, 212, x + 22, 300, const Radius.circular(22)), Paint()..color = Colors.white);
  }
  // Check.
  c.drawPath(
    Path()
      ..moveTo(392, 572)
      ..lineTo(478, 652)
      ..lineTo(636, 488),
    Paint()
      ..color = const Color(0xFF5156DB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 56
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

Future<void> guardar(String app, void Function(Canvas) dibujar) async {
  final rec = ui.PictureRecorder();
  dibujar(Canvas(rec));
  final img = await rec.endRecording().toImage(t.toInt(), t.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('../../apps/$app/assets/icono.png');
  await f.parent.create(recursive: true);
  await f.writeAsBytes(png!.buffer.asUint8List());
}

void main() {
  test('genera el icono', () async {
    await guardar('agenda', agenda);
  }, skip: Platform.environment['ICONOS'] != '1');
}
