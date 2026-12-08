// Genera el icono de Agenda (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

/// Agenda: fondo oscuro con tres franjas redondeadas, una por sección
/// (calendario rojo, recordatorios azul, notas amarillo), de mayor a menor.
void agenda(Canvas c) {
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()
      ..shader = ui.Gradient.linear(
          Offset.zero, const Offset(t, t), const [Color(0xFF2B2D42), Color(0xFF14151F)]),
  );
  const izq = 248.0;
  const alto = 112.0;
  for (final (i, color, ancho) in [
    (0, Color(0xFFFF453A), 528.0),
    (1, Color(0xFF0A84FF), 396.0),
    (2, Color(0xFFE5A800), 264.0),
  ]) {
    final y = 300.0 + i * 156;
    c.drawRRect(
      RRect.fromLTRBR(izq, y, izq + ancho, y + alto, const Radius.circular(alto / 2)),
      Paint()..color = color,
    );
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
  test('genera el icono', () async {
    await guardar('agenda', agenda);
  }, skip: Platform.environment['ICONOS'] != '1');
}
