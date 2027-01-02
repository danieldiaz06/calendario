import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'notas/documento.dart' show Documento;

/// Días que se dejan preparados para el widget (así sigue al día aunque no abras la app).
const diasWidget = 14;

/// Datos para el widget del iPhone: eventos de los próximos días y recordatorios pendientes
/// con fecha (los vencidos incluidos). Horas en milisegundos UTC; días en formato AAAA-MM-DD (Madrid).
String datosWidget({
  required List<Event> eventos,
  required List<Reminder> recordatorios,
  required List<ReminderList> listas,
  required DateTime ahora,
}) {
  final hoy = Fecha.deInstante(ahora);
  final hasta = hoy.sumarDias(diasWidget - 1);
  final colorLista = {for (final l in listas) l.id: l.color};
  String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  final items = <Map<String, Object?>>[
    for (final o in RepoEventos.expandir(eventos, hoy, hasta))
      {
        'k': 'e',
        't': o.evento.title.isEmpty ? 'Sin título' : o.evento.title,
        'dia': o.dia.iso,
        'ult': o.ultimoDia.iso,
        'ini': o.inicio?.millisecondsSinceEpoch,
        'fin': o.fin?.millisecondsSinceEpoch,
        'col': hex(colorElegible(o.evento.color)),
      },
    for (final r in recordatorios)
      if (r.parentId == null && !r.completado && r.fecha != null && r.fecha!.compareTo(hasta) <= 0)
        {
          'k': 'r',
          't': r.title.isEmpty ? 'Sin título' : r.title,
          'dia': r.fecha!.iso,
          'ini': r.dueAt?.millisecondsSinceEpoch,
          'col': hex(colorElegible(colorLista[r.listId] ?? 0)),
        },
  ];
  return jsonEncode({'v': 1, 'items': items});
}

/// Datos para el widget de la app Recordatorios: lo pendiente, primero lo que tiene fecha.
/// Mismo formato que el servidor (`asistente/<clave>/widget?tipo=recordatorios`).
String datosWidgetRecordatorios({required List<Reminder> recordatorios, required List<ReminderList> listas, int max = 40}) {
  final porId = {for (final l in listas) l.id: l};
  String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  final pendientes = [
    for (final r in recordatorios)
      if (r.parentId == null && !r.completado) r,
  ];
  int comparar(Reminder a, Reminder b) {
    final fa = a.fecha, fb = b.fecha;
    if ((fa == null) != (fb == null)) return fa == null ? 1 : -1;
    if (fa != null && fb != null && fa.compareTo(fb) != 0) return fa.compareTo(fb);
    final ia = a.dueAt?.millisecondsSinceEpoch ?? 0, ib = b.dueAt?.millisecondsSinceEpoch ?? 0;
    if (ia != ib) return ia.compareTo(ib);
    final la = porId[a.listId]?.sortOrder ?? 0, lb = porId[b.listId]?.sortOrder ?? 0;
    if (la != lb) return la.compareTo(lb);
    return a.sortOrder.compareTo(b.sortOrder);
  }

  pendientes.sort(comparar);
  return jsonEncode({
    'v': 1,
    'n': pendientes.length,
    'items': [
      for (final r in pendientes.take(max))
        {
          't': r.title.isEmpty ? 'Sin título' : r.title,
          'l': porId[r.listId]?.name ?? '',
          'col': hex(colorElegible(porId[r.listId]?.color ?? 0)),
          'dia': r.fecha?.iso,
          'ini': r.dueAt?.millisecondsSinceEpoch,
        },
    ],
  });
}

/// Datos para el widget de la app Notas: las más recientes, las fijadas primero.
String datosWidgetNotas({required List<Note> notas, required List<Folder> carpetas, int max = 12}) {
  final nombres = {for (final c in carpetas) c.id: c.name};
  final orden = [...notas]..sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
  return jsonEncode({
    'v': 1,
    'n': orden.length,
    'items': [
      for (final n in orden.take(max))
        () {
          final lineas = _lineasDe(n.content).where((l) => l.trim().isNotEmpty).map((l) => l.trim()).toList();
          final titulo = n.title.trim().isNotEmpty ? n.title.trim() : (lineas.isEmpty ? 'Nota nueva' : lineas.removeAt(0));
          if (lineas.isNotEmpty && lineas.first == titulo) lineas.removeAt(0);
          final p = lineas.join(' ');
          return {
            'id': n.id,
            't': titulo,
            'p': p.length > 160 ? p.substring(0, 160) : p,
            'f': (nombres[n.folderId] ?? '').isEmpty ? 'Notas' : nombres[n.folderId],
            'act': n.updatedAt.millisecondsSinceEpoch,
            'fij': n.pinned,
          };
        }(),
    ],
  });
}

/// Líneas de una nota en texto plano (sin símbolos de Markdown).
List<String> _lineasDe(String md) {
  final d = Documento.desdeMarkdown(md);
  return [for (var i = 0; i < d.lineas.length; i++) d.contenidoDe(i)];
}

/// Qué enseña el widget de cada app.
enum TipoWidget {
  /// Eventos y recordatorios con fecha (Agenda y Calendario).
  agenda,
  recordatorios,
  notas,
}

final _notasWidgetProvider = StreamProvider((ref) => ref.watch(notasRepoProvider).notas());

/// Mantiene al día el widget del iPhone mientras la app está abierta. En otras plataformas no hace nada.
class PublicadorWidget extends ConsumerStatefulWidget {
  const PublicadorWidget({super.key, required this.child, this.tipo = TipoWidget.agenda});

  final Widget child;
  final TipoWidget tipo;

  static const canal = MethodChannel('misapps/widget');

  @override
  ConsumerState<PublicadorWidget> createState() => _PublicadorWidgetState();
}

class _PublicadorWidgetState extends ConsumerState<PublicadorWidget> {
  Timer? _espera;
  Timer? _recarga;
  String? _ultimo;
  bool _registrado = false;
  String? _servidor;

  bool get _activo => !kIsWeb && Platform.isIOS;

  @override
  void initState() {
    super.initState();
    if (!_activo) return;
    switch (widget.tipo) {
      case TipoWidget.agenda:
        ref.listenManual(eventosProvider, (_, _) => _programar(), fireImmediately: true);
        ref.listenManual(recordatoriosProvider, (_, _) => _programar(), fireImmediately: true);
        ref.listenManual(listasProvider, (_, _) => _programar(), fireImmediately: true);
      case TipoWidget.recordatorios:
        ref.listenManual(recordatoriosProvider, (_, _) => _programar(), fireImmediately: true);
        ref.listenManual(listasProvider, (_, _) => _programar(), fireImmediately: true);
      case TipoWidget.notas:
        ref.listenManual(_notasWidgetProvider, (_, _) => _programar(), fireImmediately: true);
        ref.listenManual(carpetasProvider, (_, _) => _programar(), fireImmediately: true);
    }
  }

  /// JSON para el widget, o null si los datos aún no han cargado.
  String? _json() {
    switch (widget.tipo) {
      case TipoWidget.agenda:
        final eventos = ref.read(eventosProvider).value;
        final recordatorios = ref.read(recordatoriosProvider).value;
        if (eventos == null || recordatorios == null) return null;
        return datosWidget(
          eventos: eventos,
          recordatorios: recordatorios,
          listas: ref.read(listasProvider).value ?? const [],
          ahora: Tiempo.ahoraUtc(),
        );
      case TipoWidget.recordatorios:
        final recordatorios = ref.read(recordatoriosProvider).value;
        if (recordatorios == null) return null;
        return datosWidgetRecordatorios(
            recordatorios: recordatorios, listas: ref.read(listasProvider).value ?? const []);
      case TipoWidget.notas:
        final notas = ref.read(_notasWidgetProvider).value;
        if (notas == null) return null;
        return datosWidgetNotas(
          notas: notas,
          carpetas: ref.read(carpetasProvider).value ?? const [],
        );
    }
  }

  void _programar() {
    _espera?.cancel();
    _espera = Timer(const Duration(seconds: 1), _publicar);
  }

  Future<void> _publicar() async {
    final json = _json();
    if (json == null) return;
    final servidor = ref.read(nucleoProvider).servidor?.url ?? '';
    if (servidor != _servidor) {
      try {
        // El widget pregunta a este servidor; vacío: solo lee lo que deja la app.
        await PublicadorWidget.canal.invokeMethod<void>('servidor', servidor);
      } catch (_) {}
      _servidor = servidor;
      _registrado = false;
    }
    if (!_registrado) unawaited(_registrar());
    if (json == _ultimo) return;
    try {
      await PublicadorWidget.canal.invokeMethod<void>('actualizar', json);
    } on PlatformException catch (_) {
      // Sin carpeta compartida (instalación sin App Group): el widget lee por internet.
    } on MissingPluginException catch (_) {
      return;
    }
    _ultimo = json;
    // Si el widget lee por internet, el cambio tarda unos segundos en llegar al servidor:
    // se le pide otra vez que se redibuje cuando ya se ha sincronizado.
    _recarga?.cancel();
    _recarga = Timer(const Duration(seconds: 12), () {
      PublicadorWidget.canal.invokeMethod<void>('recargar').catchError((_) {});
    });
  }

  /// Registra este iPhone en la cuenta para que el widget pueda pedir sus datos al servidor
  /// sin configurar nada (lo necesita si la carpeta compartida no está activa).
  Future<void> _registrar() async {
    final cliente = ref.read(nucleoProvider).cliente;
    if (cliente == null || cliente.auth.currentUser == null) return;
    _registrado = true;
    try {
      final clave = await PublicadorWidget.canal.invokeMethod<String>('claveDispositivo');
      if (clave == null) return;
      await cliente.rpc<void>('widget_registrar', params: {'p_token': clave});
      await PublicadorWidget.canal.invokeMethod<void>('recargar');
    } catch (_) {
      _registrado = false; // se reintenta en el próximo cambio
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _recarga?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
