import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Imágenes pegadas en una nota. Se guardan dentro de la propia nota (data:image/…;base64),
/// reducidas, para que se sincronicen con ella y se vean sin conexión.
const _ladoMayor = 1600;
const _pesoMaximo = 600 * 1024;

const prefijoDatos = 'data:image/';

final _leidas = <String, Uint8List>{};

/// Bytes de una imagen guardada en la nota, o null si no se pueden leer. Se recuerdan: el texto
/// se redibuja con cada tecla.
Uint8List? bytesDeDatos(String url) {
  final ya = _leidas[url];
  if (ya != null) return ya;
  final coma = url.indexOf(',');
  if (coma < 0) return null;
  try {
    final b = base64Decode(url.substring(coma + 1));
    if (_leidas.length >= 40) _leidas.remove(_leidas.keys.first);
    return _leidas[url] = b;
  } on FormatException {
    return null;
  }
}

final _tamanos = <String, (int, int)>{};

/// Ancho y alto, leídos de la cabecera: el hueco tiene su tamaño antes de que se pinte la imagen
/// y el texto no salta ni queda mal colocado.
(int, int)? tamanoDeDatos(String url) {
  final ya = _tamanos[url];
  if (ya != null) return ya;
  final b = bytesDeDatos(url);
  if (b == null) return null;
  try {
    final i = img.findDecoderForData(b)?.startDecode(b);
    if (i == null || i.width <= 0 || i.height <= 0) return null;
    if (_tamanos.length >= 40) _tamanos.remove(_tamanos.keys.first);
    return _tamanos[url] = (i.width, i.height);
  } catch (_) {
    return null;
  }
}

/// Reduce la imagen y la convierte en una dirección `data:`. Null si no es una imagen.
Future<String?> imagenADatos(Uint8List bytes) async {
  final url = await compute(reducirImagen, bytes);
  if (url != null) return url;
  // Formatos que solo lee el sistema (HEIC de las fotos del iPhone).
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final foto = (await codec.getNextFrame()).image;
    final png = await foto.toByteData(format: ui.ImageByteFormat.png);
    foto.dispose();
    codec.dispose();
    return png == null ? null : await compute(reducirImagen, png.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

/// De dónde se eligen las imágenes de una nota (los tests ponen otros).
abstract final class SelectorImagenes {
  static Future<List<Uint8List>> Function() galeria = _deGaleria;
  static Future<List<Uint8List>> Function() camara = _deCamara;
  static Future<List<Uint8List>> Function() archivos = _deArchivos;
}

/// Fotos de una vez: van dentro de la nota y se sincronizan con ella.
const maximoImagenes = 10;

Future<List<Uint8List>> _leer(Iterable<XFile> fotos) async =>
    [for (final f in fotos.take(maximoImagenes)) await f.readAsBytes()];

Future<List<Uint8List>> _deGaleria() async => _leer(await ImagePicker().pickMultiImage(
      maxWidth: _ladoMayor.toDouble(),
      maxHeight: _ladoMayor.toDouble(),
      imageQuality: 85,
      limit: maximoImagenes,
      requestFullMetadata: false, // sin pedir permiso para toda la fototeca
    ));

Future<List<Uint8List>> _deCamara() async {
  final f = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: _ladoMayor.toDouble(),
    maxHeight: _ladoMayor.toDouble(),
    imageQuality: 85,
    requestFullMetadata: false,
  );
  return _leer([?f]);
}

Future<List<Uint8List>> _deArchivos() async => _leer(await fs.openFiles(acceptedTypeGroups: const [
      fs.XTypeGroup(
        label: 'Imágenes',
        extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'],
        mimeTypes: ['image/*'],
        uniformTypeIdentifiers: ['public.image'],
      ),
    ]));

String? reducirImagen(Uint8List bytes) {
  img.Image? i;
  try {
    i = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (i == null) return null;
  i = img.bakeOrientation(i);
  var lado = _ladoMayor;
  while (true) {
    final mayor = i!.width > i.height ? i.width : i.height;
    if (mayor > lado) {
      i = img.copyResize(i,
          width: i.width >= i.height ? lado : null,
          height: i.width >= i.height ? null : lado,
          interpolation: img.Interpolation.average);
    }
    // PNG para capturas y dibujos; JPEG si pesa menos (fotos). Con transparencia, siempre PNG.
    final png = img.encodePng(i);
    final transparente = i.hasAlpha && i.any((p) => p.a < p.maxChannelValue);
    final jpg = transparente ? null : img.encodeJpg(i, quality: 82);
    final (tipo, datos) = jpg != null && jpg.length < png.length ? ('jpeg', jpg) : ('png', png);
    if (datos.length <= _pesoMaximo || lado <= 500) return '$prefijoDatos$tipo;base64,${base64Encode(datos)}';
    lado = lado * 3 ~/ 4;
  }
}

/// Imagen que hay en el portapapeles (captura, imagen del navegador o archivo copiado), o null.
Future<Uint8List?> imagenDelPortapapeles() async {
  try {
    if (Platform.isWindows) return await _portapapelesWindows();
    if (Platform.isLinux) return await _portapapelesLinux();
  } catch (e) {
    debugPrint('Portapapeles: $e');
  }
  return null;
}

Future<Uint8List?> _portapapelesLinux() async {
  for (final (orden, args) in const [
    ('wl-paste', ['--type', 'image/png']),
    ('xclip', ['-selection', 'clipboard', '-t', 'image/png', '-o']),
  ]) {
    try {
      final r = await Process.run(orden, args, stdoutEncoding: null);
      final b = r.stdout as List<int>;
      if (r.exitCode == 0 && b.isNotEmpty) return Uint8List.fromList(b);
    } on ProcessException {
      continue; // no está instalado
    }
  }
  return null;
}

const _cfDib = 8, _cfArchivos = 15;
const _extensiones = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

Future<Uint8List?> _portapapelesWindows() async {
  final user32 = DynamicLibrary.open('user32.dll');
  final kernel32 = DynamicLibrary.open('kernel32.dll');
  final abrir = user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('OpenClipboard');
  final cerrar = user32.lookupFunction<Int32 Function(), int Function()>('CloseClipboard');
  final leer = user32.lookupFunction<IntPtr Function(Uint32), int Function(int)>('GetClipboardData');
  final registrar = user32.lookupFunction<Uint32 Function(Pointer<Utf16>), int Function(Pointer<Utf16>)>(
      'RegisterClipboardFormatW');
  final bloquear =
      kernel32.lookupFunction<Pointer<Uint8> Function(IntPtr), Pointer<Uint8> Function(int)>('GlobalLock');
  final soltar = kernel32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('GlobalUnlock');
  final tamano = kernel32.lookupFunction<IntPtr Function(IntPtr), int Function(int)>('GlobalSize');

  Uint8List? datos(int formato) {
    final h = leer(formato);
    if (h == 0) return null;
    final p = bloquear(h);
    if (p == nullptr) return null;
    try {
      return Uint8List.fromList(p.asTypedList(tamano(h)));
    } finally {
      soltar(h);
    }
  }

  // Otro programa puede tenerlo abierto un instante.
  var abierto = false;
  for (var i = 0; i < 5 && !abierto; i++) {
    if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 30));
    abierto = abrir(0) != 0;
  }
  if (!abierto) return null;
  String? archivo;
  try {
    final nombre = 'PNG'.toNativeUtf16();
    final png = datos(registrar(nombre));
    calloc.free(nombre);
    if (png != null) return png;
    final dib = datos(_cfDib);
    if (dib != null) return bmpDeDib(dib);
    final h = leer(_cfArchivos);
    if (h != 0) {
      final rutaDe = DynamicLibrary.open('shell32.dll').lookupFunction<
          Uint32 Function(IntPtr, Uint32, Pointer<Utf16>, Uint32),
          int Function(int, int, Pointer<Utf16>, int)>('DragQueryFileW');
      final n = rutaDe(h, 0, nullptr, 0);
      final b = calloc<Uint16>(n + 1).cast<Utf16>();
      rutaDe(h, 0, b, n + 1);
      archivo = b.toDartString(length: n);
      calloc.free(b);
    }
  } finally {
    cerrar();
  }
  if (archivo == null || !_extensiones.contains(archivo.split('.').last.toLowerCase())) return null;
  return File(archivo).readAsBytes();
}

/// Un DIB del portapapeles es un .bmp sin su cabecera de archivo. El cuarto byte de los de
/// 32 bits suele venir a cero sin que la imagen sea transparente: se marca como opaco.
Uint8List? bmpDeDib(Uint8List dib) {
  if (dib.length < 40) return null;
  final d = ByteData.sublistView(dib);
  final cabecera = d.getUint32(0, Endian.little);
  final bits = d.getUint16(14, Endian.little);
  final compresion = d.getUint32(16, Endian.little);
  final colores = d.getUint32(32, Endian.little);
  final paleta = (colores == 0 && bits <= 8 ? 1 << bits : colores) * 4;
  final mascaras = cabecera == 40 && compresion == 3 ? 12 : 0;
  final inicio = cabecera + mascaras + paleta;
  if (inicio >= dib.length) return null;
  final cuerpo = Uint8List.fromList(dib);
  if (bits == 32) {
    for (var i = inicio + 3; i < cuerpo.length; i += 4) {
      cuerpo[i] = 255;
    }
  }
  final archivo = ByteData(14)
    ..setUint8(0, 0x42)
    ..setUint8(1, 0x4D)
    ..setUint32(2, 14 + cuerpo.length, Endian.little)
    ..setUint32(10, 14 + inicio, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(archivo.buffer.asUint8List())
        ..add(cuerpo))
      .toBytes();
}
