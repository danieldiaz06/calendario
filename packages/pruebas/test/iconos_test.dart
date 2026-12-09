// Genera el icono de Agenda (diseño propio y sencillo).
// Uso: ICONOS=1 flutter test test/iconos_test.dart  (desde packages/pruebas)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const t = 1024.0;

/// Neutros: casi negro y casi blanco (el acento de la app es #18181B; en oscuro #ECECEF).
const negro = Color(0xFF18181B);
const blanco = Color(0xFFFFFFFF);
const gris = Color(0xFFD4D4D8);

/// Degradado del símbolo en Windows: blanco arriba a la izquierda, gris claro abajo a la derecha.
Paint degradado() => Paint()
  ..shader = ui.Gradient.linear(const Offset(150, 130), const Offset(874, 900), const [blanco, Color(0xFFE4E4E7), gris],
      const [0, 0.5, 1]);

/// El símbolo: una hoja de calendario con dos anillas (separadas por un hueco) y un check.
/// Ocupa casi todo el lienzo; [escala] lo encoge hacia el centro.
void simbolo(Canvas c,
    {required Paint cuerpo, required Paint anillas, required Color check, double escala = 1, bool borde = false}) {
  c.save();
  c.translate(t / 2, t / 2);
  c.scale(escala);
  c.translate(-t / 2, -t / 2 - 3);
  c.saveLayer(const Rect.fromLTWH(-t, -t, 3 * t, 3 * t), Paint());

  final hoja = RRect.fromLTRBR(150, 236, 874, 900, const Radius.circular(176));
  if (borde) c.drawRRect(hoja.inflate(10), Paint()..color = const Color(0xFF71717A));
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
    if (borde) c.drawRRect(anilla.inflate(10), Paint()..color = const Color(0xFF71717A));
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

/// iPhone (y Android): fondo casi negro y el símbolo en blanco con el check negro.
void agenda(Canvas c) {
  c.drawRect(
    const Rect.fromLTWH(0, 0, t, t),
    Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(t, t), const [Color(0xFF2E2E33), Color(0xFF0E0E10)]),
  );
  simbolo(c, cuerpo: Paint()..color = blanco, anillas: Paint()..color = blanco, check: negro, escala: 0.8);
}

/// iOS modo oscuro: fondo transparente (iOS pone el suyo oscuro) y el símbolo en blanco.
void agendaOscuro(Canvas c) =>
    simbolo(c, cuerpo: Paint()..color = blanco, anillas: Paint()..color = blanco, check: negro, escala: 0.8);

/// iOS tintado: en escala de grises sobre negro; iOS lo colorea con el tono elegido.
void agendaTintado(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, t, t), Paint()..color = Colors.black);
  simbolo(c, cuerpo: Paint()..color = Colors.white, anillas: Paint()..color = Colors.white, check: Colors.black, escala: 0.8);
}

/// Windows: solo el símbolo, sin fondo (como Obsidian en la barra de tareas). Blanco con un
/// borde gris fino para que se vea igual de bien en barras oscuras y claras.
void agendaWindows(Canvas c) =>
    simbolo(c, cuerpo: degradado(), anillas: Paint()..color = blanco, check: negro, escala: 0.98, borde: true);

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
