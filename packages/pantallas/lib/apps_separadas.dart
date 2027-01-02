/// Las tres apps separadas (Calendario, Recordatorios y Notas), como las de Apple.
/// Viven en `apps/<nombre>` con su icono y su widget; las pantallas son las de este paquete.
library;

import 'dart:io' show Platform;

import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/calendario/inicio.dart' show InicioCalendario;
import 'src/notas/inicio.dart' show InicioNotas;
import 'src/recordatorios/inicio.dart' show InicioRecordatorios;
import 'src/widget_ios.dart';

export 'src/widget_ios.dart' show TipoWidget;

/// Cada app separada: qué guarda, qué avisa y cómo se ve.
enum AppSeparada {
  calendario(
    'Calendario',
    'calendario',
    LucideIcons.calendarDays,
    (Color(0xFFE5484D), Color(0xFFFF6B70)),
    TipoWidget.agenda,
    // Muestra los recordatorios con fecha (como Calendario de Apple), pero sus avisos los da Recordatorios.
    [especCalendars, especEvents, especReminderLists, especReminders],
    [especEvents],
  ),
  recordatorios(
    'Recordatorios',
    'recordatorios',
    LucideIcons.listChecks,
    (Color(0xFF2F6FEB), Color(0xFF5B92FF)),
    TipoWidget.recordatorios,
    [especReminderLists, especReminders],
    [especReminders],
  ),
  notas(
    'Notas',
    'notas',
    LucideIcons.notebookPen,
    (Color(0xFFC98A00), Color(0xFFF2B53A)),
    TipoWidget.notas,
    [especFolders, especNotes],
    [],
  );

  const AppSeparada(this.titulo, this.nombre, this.icono, this.acento, this.widget, this.tablas, this.conAvisos);

  /// Color propio de la app (claro, oscuro), parecido al de su icono.
  final (Color, Color) acento;

  final String titulo;

  /// Nombre interno: base de datos local y enlace de vuelta (`com.misapps.<nombre>://`).
  final String nombre;
  final IconData icono;
  final TipoWidget widget;
  final List<EspecTabla> tablas;
  final List<EspecTabla> conAvisos;

  Widget pantalla() => switch (this) {
    AppSeparada.calendario => const InicioCalendario(),
    AppSeparada.recordatorios => const InicioRecordatorios(empezarEnTodos: true),
    AppSeparada.notas => const InicioNotas(empezarEnTodas: true),
  };

  /// Qué avisa en este dispositivo. En Windows, Calendario programa los avisos
  /// de todo (eventos y recordatorios); Recordatorios no, para que no lleguen repetidos.
  List<EspecTabla> get avisosAqui => !Platform.isWindows
      ? conAvisos
      : switch (this) {
          AppSeparada.calendario => [especEvents, especReminders],
          _ => const [],
        };

  /// Arranca la app (el main de cada una).
  Future<void> lanzar([List<String> argumentos = const []]) => lanzarApp(
    nombre: nombre,
    tablas: tablas,
    conAvisos: avisosAqui,
    app: AppSola(app: this),
    // «-Embedding»: la abre Windows al tocar un aviso con la app cerrada.
    segundoPlano: argumentos.contains('--segundo-plano') || argumentos.contains('-Embedding'),
  );
}

/// MaterialApp de una app separada.
class AppSola extends StatefulWidget {
  const AppSola({super.key, required this.app});

  final AppSeparada app;

  @override
  State<AppSola> createState() => _AppSolaState();
}

class _AppSolaState extends State<AppSola> {
  late final _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => PublicadorWidget(
          tipo: widget.app.widget,
          child: ArmazonSolo(child: widget.app.pantalla()),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => AppBase(
    titulo: widget.app.titulo,
    icono: widget.app.icono,
    router: _router,
    acentoClaro: widget.app.acento.$1,
    acentoOscuro: widget.app.acento.$2,
  );
}

/// Armazón de una sola sección: fondo y atajos de teclado (Ctrl+N, Ctrl+F, Esc).
class ArmazonSolo extends StatefulWidget {
  const ArmazonSolo({super.key, required this.child});

  final Widget child;

  @override
  State<ArmazonSolo> createState() => _ArmazonSoloState();
}

class _ArmazonSoloState extends State<ArmazonSolo> {
  VoidCallback? _crear, _buscar, _cerrar;
  final _foco = FocusNode(debugLabel: 'armazon-solo');

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => _crear?.call(),
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => _buscar?.call(),
      const SingleActivator(LogicalKeyboardKey.escape): () => _cerrar?.call(),
    },
    child: Focus(
      focusNode: _foco,
      autofocus: true,
      child: Material(
        color: Paleta.de(context).fondo,
        child: RegistroAtajos(
          guardar: (crear, buscar, cerrar) {
            _crear = crear;
            _buscar = buscar;
            _cerrar = cerrar;
          },
          child: widget.child,
        ),
      ),
    ),
  );
}
