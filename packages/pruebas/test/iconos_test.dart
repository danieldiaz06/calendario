// Genera el icono de Agenda (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

/// Verde azulado de la app (el acento es #0B8276; en oscuro #3DD6BF).
const claro = Color(0xFF3DD6BF);
const medio = Color(0xFF14A08F);
const hondo = Color(0xFF0A6F65);

/// Degradado del símbolo: de arriba a la izquierda (claro) a abajo a la derecha (hondo).
Paint degradado() => Paint()
  ..shader = ui.Gradient.linear(const Offset(150, 130), const Offset(874, 900), const [claro, medio, hondo],
      const [0, 0.55, 1]);

/// El símbolo: una hoja de calendario con dos anillas (separadas por un hueco) y un check.
/// Ocupa casi todo el lienzo; [escala] lo encoge hacia el centro.
void simbolo(Canvas c, {required Paint cuerpo, required Paint anillas, required Color check, double escala = 1}) {
  c.save();
  c.translate(t / 2, t / 2);
  c.scale(escala);
  c.translate(-t / 2, -t / 2 - 3);
  c.saveLayer(const Rect.fromLTWH(-t, -t, 3 * t, 3 * t), Paint());

  final hoja = RRect.fromLTRBR(150, 236, 874, 900, const Radius.circular(176));
  c.drawRRect(hoja, cuerpo);

  // Brillo suave en la mitad de arriba: da algo de volumen sin recargar.
  c.save();
  c.clipRRect(hoja);
  c.drawRect(
    const Rect.fromLTRB(150, 236, 874, 560),
    Paint()
      ..shader = ui.Gradient.linear(const Offset(0, 236), const Offset(0, 560),
          [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0)]),
  );
  c.restore();

  // Anillas con un hueco transparente alrededor.
  for (final x in [362.0, 662.0]) {
    final anilla = RRect.fromLTRBR(x - 40, 130, x + 40, 340, const Radius.circular(40));
    c.drawRRect(anilla.inflate(30), Paint()..blendMode = BlendMode.clear);
    c.drawRRect(anilla, anillas);
  }

  // Check.
  c.drawPath(
    Path()
      ..moveTo(366, 596)
      ..lineTo(474, 700)
      ..lineTo(670, 498),
    Paint()
      ..color = check
      ..style = PaintingStyle.stroke
      ..strokeWidth = 84
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
  c.restore();
  c.restore();
}

/// iPhone (y Android): fondo verde azulado y el símbolo en blanco con el check del color de la app.
void agenda(Canvas c) {
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(t, t), const [Color(0xFF2CC3AC), Color(0xFF0A6F65)]),
  );
  simbolo(c, cuerpo: Paint()..color = Colors.white, anillas: Paint()..color = Colors.white, check: medio, escala: 0.6);
}

/// iOS modo oscuro: fondo transparente (iOS pone el suyo oscuro) y el símbolo de color.
void agendaOscuro(Canvas c) =>
    simbolo(c, cuerpo: degradado(), anillas: Paint()..color = claro, check: Colors.white, escala: 0.6);

/// iOS tintado: en escala de grises sobre negro; iOS lo colorea con el tono elegido.
void agendaTintado(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = Colors.black);
  simbolo(c, cuerpo: Paint()..color = Colors.white, anillas: Paint()..color = Colors.white, check: Colors.black, escala: 0.6);
}

/// Windows: solo el símbolo, sin fondo (como los iconos de Obsidian o Spotify en la barra de tareas).
void agendaWindows(Canvas c) =>
    simbolo(c, cuerpo: degradado(), anillas: Paint()..color = claro, check: Colors.white, escala: 0.98);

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
