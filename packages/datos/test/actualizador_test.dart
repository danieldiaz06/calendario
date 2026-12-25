import 'package:datos/src/actualizador.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sha = 'a' * 64;
  String ficha(String nombre, String suma) =>
      '{"compilacion":42,"archivos":{"windows":{"nombre":"$nombre","sha256":"$suma"}}}';

  test('lee la versión publicada para su plataforma', () {
    final v = VersionPublicada.leer(ficha('Notas-Setup.exe', sha), 'windows')!;
    expect((v.compilacion, v.archivo, v.sha256), (42, 'Notas-Setup.exe', sha));
    expect(VersionPublicada.leer(ficha('Notas-Setup.exe', sha), 'linux'), isNull);
  });

  test('descarta fichas rotas, rutas raras y sumas que no lo son', () {
    expect(VersionPublicada.leer('<html>', 'windows'), isNull);
    expect(VersionPublicada.leer(ficha('../otro.exe', sha), 'windows'), isNull);
    expect(VersionPublicada.leer(ficha('Notas-Setup.exe', 'abc'), 'windows'), isNull);
  });
}
