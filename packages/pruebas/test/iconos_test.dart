// Genera el icono de Agenda (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

/// Agenda: fondo índigo (el acento de la app) con tres franjas blancas de mayor a menor,
/// una por sección (calendario, recordatorios, notas).
void agenda(Canvas c) {
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()
      ..shader = ui.Gradient.linear(
          Offset.zero, const Offset(t, t), const [Color(0xFF6166E6), Color(0xFF4146C8)]),
  );
  const izq = 248.0;
  const alto = 112.0;
  for (final (i, ancho, alfa) in const [(0, 528.0, 1.0), (1, 396.0, 0.8), (2, 264.0, 0.6)]) {
    final y = 300.0 + i * 156;
    c.drawRRect(
      RRect.fromLTRBR(izq, y, izq + ancho, y + alto, const Radius.circular(alto / 2)),
      Paint()..color = Colors.white.withValues(alpha: alfa),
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
