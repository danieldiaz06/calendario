// Genera los iconos de las tres apps (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

void fondo(Canvas c, Color color) => c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = color);

Paint blanco([double grosor = 0]) => Paint()
  ..color = Colors.white
  ..style = grosor > 0 ? PaintingStyle.stroke : PaintingStyle.fill
  ..strokeWidth = grosor
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Notas: hoja con esquina doblada y renglones.
void notas(Canvas c) {
  const acento = Color(0xFFE5A800);
  fondo(c, acento);
  final hoja = Path()
    ..moveTo(292, 212)
    ..lineTo(632, 212)
    ..lineTo(752, 332)
    ..lineTo(752, 812)
    ..arcToPoint(const Offset(712, 852), radius: const Radius.circular(40))
    ..lineTo(312, 852)
    ..arcToPoint(const Offset(272, 812), radius: const Radius.circular(40))
    ..lineTo(272, 252)
    ..arcToPoint(const Offset(312, 212), radius: const Radius.circular(40))
    ..close();
  c.drawPath(hoja, blanco());
  c.drawPath(
      Path()
        ..moveTo(632, 212)
        ..lineTo(632, 332)
        ..lineTo(752, 332)
        ..close(),
      Paint()..color = const Color(0xFFF2D27A));
  final linea = Paint()
    ..color = acento
    ..strokeWidth = 36
    ..strokeCap = StrokeCap.round;
  for (final (y, fin) in [(452.0, 672.0), (572.0, 672.0), (692.0, 552.0)]) {
    c.drawLine(Offset(352, y), Offset(fin, y), linea);
  }
}

/// Recordatorios: tres filas con casilla, la primera marcada.
void recordatorios(Canvas c) {
  const acento = Color(0xFF0A84FF);
  fondo(c, acento);
  for (var i = 0; i < 3; i++) {
    final y = 322.0 + i * 190;
    if (i == 0) {
      c.drawCircle(Offset(332, y), 62, blanco());
      c.drawPath(
          Path()
            ..moveTo(302, y)
            ..lineTo(324, y + 24)
            ..lineTo(364, y - 22),
          Paint()
            ..color = acento
            ..style = PaintingStyle.stroke
            ..strokeWidth = 22
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
    } else {
      c.drawCircle(Offset(332, y), 54, blanco(16));
    }
    c.drawLine(Offset(452, y), Offset(i == 2 ? 642 : 752, y), blanco(44));
  }
}

/// Calendario: tarjeta con cabecera y rejilla de días.
void calendario(Canvas c) {
  const acento = Color(0xFFFF453A);
  fondo(c, acento);
  final tarjeta = RRect.fromLTRBR(232, 252, 792, 812, const Radius.circular(64));
  c.drawRRect(tarjeta, blanco());
  c.save();
  c.clipRRect(tarjeta);
  c.drawRect(const Rect.fromLTRB(232, 252, 792, 392), Paint()..color = const Color(0xFFFFB3AD));
  c.restore();
  for (final x in [372.0, 652.0]) {
    c.drawLine(Offset(x, 212), Offset(x, 292), blanco(44));
  }
  for (var f = 0; f < 3; f++) {
    for (var k = 0; k < 4; k++) {
      final centro = Offset(322 + k * 127, 482 + f * 110);
      final marcado = f == 1 && k == 2;
      c.drawCircle(centro, marcado ? 40 : 22, Paint()..color = marcado ? acento : const Color(0xFFC7C7CC));
    }
  }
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
  test('genera iconos', () async {
    await guardar('notas', notas);
    await guardar('recordatorios', recordatorios);
    await guardar('calendario', calendario);
  }, skip: Platform.environment['ICONOS'] != '1');
}
