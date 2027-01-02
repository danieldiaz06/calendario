import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'db/base_datos.dart';
import 'logica/repeticion.dart';
import 'logica/tiempo.dart';
import 'repos/repositorios.dart';

/// Notificaciones locales (sin push remotas). iOS permite 64 pendientes:
/// se programan solo las más próximas y se recalculan al abrir y al sincronizar.
class Avisos implements AvisosRecordatorios, AvisosEventos {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _listo = false;
  static const _maximo = 60;

  /// En Windows los avisos los entrega el sistema con la app cerrada, así que de los eventos que
  /// se repiten se dejan puestos varios: los siguientes se programan al volver a abrirla.
  static const _repeticionesWindows = 7;

  /// Identificador de la repetición [n] de un evento (la primera usa el del evento).
  static String _idRepeticion(String id, int n) => n == 0 ? id : '$id#$n';

  Future<void> iniciar(String nombreApp) async {
    if (!(Platform.isIOS || Platform.isWindows || Platform.isMacOS || Platform.isAndroid || Platform.isLinux)) return;
    final nombre = nombreApp[0].toUpperCase() + nombreApp.substring(1);
    await _plugin.initialize(
      // Tocar un aviso en Windows enseña la ventana (si estaba cerrada, Windows la abre oculta para esto).
      onDidReceiveNotificationResponse: (r) {
        // Los botones «Cerrar» y «Parar» solo quitan el aviso.
        if (r.notificationResponseType == NotificationResponseType.selectedNotification) _mostrarVentana();
      },
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: const DarwinInitializationSettings(),
        macOS: const DarwinInitializationSettings(),
        linux: const LinuxInitializationSettings(defaultActionName: 'Abrir'),
        windows: WindowsInitializationSettings(
          appName: nombre,
          appUserModelId: 'MisApps.$nombre',
          guid: _guid(nombreApp),
        ),
      ),
    );
    if (Platform.isAndroid) {
      // Android 13+: el permiso de notificaciones se pide aparte (una vez).
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
    _listo = true;
  }

  /// Linux no programa avisos: los lanza la app con temporizadores mientras está abierta.
  final _temporizadores = <String, Timer>{};

  /// Quita los avisos programados que aún no han salido (no los que ya están en pantalla).
  Future<void> _cancelarPendientes() async {
    if (Platform.isLinux) {
      for (final t in _temporizadores.values) {
        t.cancel();
      }
      _temporizadores.clear();
      return;
    }
    try {
      if (Platform.isWindows) {
        // En Windows no existe cancelAllPendingNotifications (y cancelAll quitaría también
        // la alarma que esté sonando): se quitan uno a uno.
        for (final p in await _plugin.pendingNotificationRequests()) {
          await _plugin.cancel(id: p.id);
        }
      } else {
        await _plugin.cancelAllPendingNotifications();
      }
    } catch (e) {
      debugPrint('No se pudieron quitar los avisos pendientes: $e');
    }
  }

  static Future<void> _mostrarVentana() async {
    if (!Platform.isWindows) return;
    try {
      await const MethodChannel('misapps/ventana').invokeMethod<void>('mostrar');
    } catch (_) {
      // Notas y Recordatorios no tienen el canal: ya se abren solas.
    }
  }

  static String _guid(String app) => switch (app) {
        'notas' => '7b0f3d1e-5a8c-4c2e-9f61-2d8a1b3c4e01',
        'recordatorios' => '7b0f3d1e-5a8c-4c2e-9f61-2d8a1b3c4e02',
        _ => '7b0f3d1e-5a8c-4c2e-9f61-2d8a1b3c4e03',
      };

  /// Id numérico estable a partir del UUID.
  static int idNumerico(String uuid) {
    var h = 0;
    for (final c in uuid.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  static const _detalles = NotificationDetails(
    android: AndroidNotificationDetails('avisos', 'Avisos',
        channelDescription: 'Avisos de recordatorios y eventos',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true),
    macOS: DarwinNotificationDetails(),
    // En Windows se queda en pantalla hasta cerrarlo, como los recordatorios del Mac.
    windows: WindowsNotificationDetails(
      scenario: WindowsNotificationScenario.reminder,
      actions: [WindowsAction(content: 'Cerrar', arguments: 'cerrar')],
    ),
    linux: LinuxNotificationDetails(),
  );

  /// En Windows, una alarma es una notificación que se queda en pantalla y repite el sonido.
  /// En Android, suena como alarma (aunque el móvil esté en silencio) hasta que la quitas.
  static final _detallesAlarma = NotificationDetails(
    android: AndroidNotificationDetails('alarmas', 'Alarmas',
        channelDescription: 'Recordatorios y eventos marcados como alarma',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        additionalFlags: Int32List.fromList(const [4]), // FLAG_INSISTENT: repite el sonido
        actions: const [AndroidNotificationAction('parar', 'Parar', cancelNotification: true)]),
    iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBanner: true),
    macOS: const DarwinNotificationDetails(),
    windows: const WindowsNotificationDetails(
      scenario: WindowsNotificationScenario.alarm,
      actions: [WindowsAction(content: 'Parar', arguments: 'parar')],
    ),
    linux: const LinuxNotificationDetails(urgency: LinuxNotificationUrgency.critical),
  );

  final _alarmas = AlarmasIos();

  Future<void> _programarEn(String id, DateTime cuando, String titulo, String cuerpo, {bool alarma = false}) async {
    if (!_listo) return;
    if (!cuando.isAfter(Tiempo.ahoraUtc())) return;
    // En iPhone (iOS 26+) la alarma la pone el sistema y suena aunque esté en silencio.
    if (alarma && Platform.isIOS && await _alarmas.programar(id, cuando, titulo, cuerpo)) return;
    if (Platform.isLinux) {
      _temporizadores[id]?.cancel();
      final falta = cuando.difference(Tiempo.ahoraUtc());
      // Los lejanos se programan al volver a abrir o al sincronizar.
      if (falta > const Duration(days: 20)) return;
      _temporizadores[id] = Timer(falta, () {
        _temporizadores.remove(id);
        unawaited(_plugin.show(
          id: idNumerico(id),
          title: titulo,
          body: cuerpo,
          notificationDetails: alarma ? _detallesAlarma : _detalles,
          payload: id,
        ));
      });
      return;
    }
    try {
      await _plugin.zonedSchedule(
        id: idNumerico(id),
        scheduledDate: tz.TZDateTime.from(cuando, Tiempo.madrid),
        notificationDetails: alarma ? _detallesAlarma : _detalles,
        androidScheduleMode: alarma ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle,
        title: titulo,
        body: cuerpo,
        payload: id,
      );
    } catch (e) {
      debugPrint('No se pudo programar el aviso: $e');
    }
  }

  @override
  Future<void> cancelar(String id) async {
    if (!_listo) return;
    if (Platform.isIOS) await _alarmas.cancelar(id);
    _temporizadores.remove(id)?.cancel();
    try {
      for (var n = 0; n < (Platform.isWindows ? _repeticionesWindows : 1); n++) {
        await _plugin.cancel(id: idNumerico(_idRepeticion(id, n)));
      }
    } catch (e) {
      debugPrint('No se pudo cancelar el aviso: $e');
    }
  }

  // ----- Recordatorios -----

  @override
  Future<void> programar(Object r) async {
    if (r is Reminder) {
      await cancelar(r.id);
      final c = r.dueAt;
      if (c == null || r.completedAt != null || r.deletedAt != null) return;
      await _programarEn(r.id, c, r.title.isEmpty ? 'Recordatorio' : r.title, r.notes.isEmpty ? horaTexto(c) : r.notes,
          alarma: r.alarm);
    } else if (r is Event) {
      await cancelar(r.id);
      final proximos = proximosAvisosEvento(r, Tiempo.ahoraUtc(), Platform.isWindows ? _repeticionesWindows : 1);
      for (final (n, c) in proximos.indexed) {
        await _programarEvento(r, n, c);
      }
    }
  }

  Future<void> _programarEvento(Event e, int n, DateTime cuando) => _programarEn(
      _idRepeticion(e.id, n), cuando, e.title.isEmpty ? 'Evento' : e.title, _cuerpoEvento(e, cuando),
      alarma: e.alarm);

  String _cuerpoEvento(Event e, DateTime aviso) {
    final min = e.alertMinutes ?? 0;
    final cuando = min == 0 ? 'Ahora' : 'En ${textoAviso(min).toLowerCase().replaceFirst(' antes', '')}';
    return e.location.isEmpty ? cuando : '$cuando · ${e.location}';
  }

  /// Cancela los avisos pendientes y programa los más próximos de [elementos] (recordatorios y eventos).
  Future<void> sincronizar(List<Object> elementos) async {
    if (!_listo) return;
    final ahora = Tiempo.ahoraUtc();
    final previstos = <(DateTime, Object, int)>[];
    for (final x in elementos) {
      if (x is Reminder && x.dueAt != null && x.completedAt == null && x.dueAt!.isAfter(ahora)) {
        previstos.add((x.dueAt!, x, 0));
      } else if (x is Event) {
        final proximos = proximosAvisosEvento(x, ahora, Platform.isWindows ? _repeticionesWindows : 1);
        for (final (n, c) in proximos.indexed) {
          previstos.add((c, x, n));
        }
      }
    }
    previstos.sort((a, b) => a.$1.compareTo(b.$1));
    await _cancelarPendientes();
    if (Platform.isIOS) await _alarmas.cancelarTodas();
    for (final p in previstos.take(_maximo)) {
      final x = p.$2;
      if (Platform.isWindows && x is Event) {
        await _programarEvento(x, p.$3, p.$1);
      } else {
        await programar(x);
      }
    }
  }
}

/// Alarmas del sistema en iPhone (AlarmKit, iOS 26+), a través del código nativo de cada app.
class AlarmasIos {
  static const _canal = MethodChannel('misapps/alarmas');

  Future<T?> _llamar<T>(String metodo, [Object? args]) async {
    try {
      return await _canal.invokeMethod<T>(metodo, args);
    } catch (e) {
      debugPrint('Alarmas: $metodo falló: $e');
      return null;
    }
  }

  /// true si la alarma quedó programada; false si no hay AlarmKit o no hay permiso.
  Future<bool> programar(String id, DateTime cuando, String titulo, String cuerpo) async =>
      await _llamar<bool>('programar', {
        'id': id,
        'fecha': cuando.millisecondsSinceEpoch,
        'titulo': titulo,
        'cuerpo': cuerpo,
      }) ??
      false;

  Future<void> cancelar(String id) => _llamar<void>('cancelar', {'id': id});

  Future<void> cancelarTodas() => _llamar<void>('cancelarTodas');
}

/// Instante del próximo aviso de un evento (considerando repeticiones).
DateTime? proximoAvisoEvento(Event e, DateTime ahora) => proximosAvisosEvento(e, ahora, 1).firstOrNull;

/// Los próximos avisos de un evento, como mucho [maximo] (uno solo si no se repite).
List<DateTime> proximosAvisosEvento(Event e, DateTime ahora, int maximo) {
  final min = e.alertMinutes;
  if (min == null || e.deletedAt != null || e.trashedAt != null) return const [];
  final avisos = <DateTime>[];
  final hoy = Fecha.deInstante(ahora);
  final ocs = RepoEventos.expandir([e], hoy.sumarDias(-1), hoy.sumarDias(400));
  for (final o in ocs) {
    final inicio = o.inicio ?? o.dia.aLas(9, 0);
    final aviso = inicio.subtract(Duration(minutes: min));
    if (aviso.isAfter(ahora)) avisos.add(aviso);
    if (avisos.length >= maximo || Repeticion.de(e.repeat) == Repeticion.ninguna) break;
  }
  return avisos;
}

const opcionesAviso = <int?>[null, 0, 5, 10, 15, 30, 60, 120, 1440];

String textoAviso(int? min) {
  if (min == null) return 'Sin aviso';
  if (min == 0) return 'A la hora del evento';
  if (min < 60) return '$min minutos antes';
  if (min == 60) return '1 hora antes';
  if (min < 1440) return '${min ~/ 60} horas antes';
  return '1 día antes';
}
