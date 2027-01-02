import 'dart:async';

import 'package:diseno/diseno.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../actualizador.dart';
import '../nucleo.dart';
import '../sync/esquema.dart';
import 'pie_sesion.dart';

/// Abre datos y sesión y arranca la app.
Future<void> lanzarApp({
  required String nombre,
  required List<EspecTabla> tablas,
  required Widget app,
  List<EspecTabla>? conAvisos,
  bool segundoPlano = false,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Actualizador.instancia.iniciar(nombre, segundoPlano: segundoPlano);
  Config.vueltaIos = 'com.misapps.$nombre://login-callback';
  final nucleo = await Nucleo.abrir(nombre: nombre, tablas: tablas, conAvisos: conAvisos);
  _cerrarDeVerdad(nucleo, segundoPlano: segundoPlano);
  final tema = await TemaElegido.leer();
  final calendarios = await PrefsCalendarios.leer();
  runApp(ProviderScope(
    overrides: [
      nucleoProvider.overrideWith((ref) => nucleo),
      temaProvider.overrideWith(() => TemaElegido(tema)),
      prefsCalendariosProvider.overrideWith(() => CalendariosElegidos(calendarios)),
    ],
    child: app,
  ));
}

/// Calendario en Windows no se queda en segundo plano: al ocultarse la ventana (o al arrancar con
/// Windows, sin ventana) sincroniza, deja los avisos programados en el sistema y termina.
void _cerrarDeVerdad(Nucleo nucleo, {required bool segundoPlano}) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  const canal = MethodChannel('misapps/ventana');
  Future<void> terminar() async {
    try {
      await canal.invokeMethod<void>('terminarSiOculta');
    } catch (_) {
      // Notas y Recordatorios no tienen el canal: se cierran con su ventana.
    }
  }

  canal.setMethodCallHandler((llamada) async {
    if (llamada.method != 'oculta') return;
    await nucleo.ponerAlDia(maximo: const Duration(seconds: 15));
    await terminar();
  });
  if (!segundoPlano) return;
  unawaited(() async {
    // Un momento por si la ha abierto Windows al tocar un aviso: entonces se enseña y no se cierra.
    await Future<void>.delayed(const Duration(seconds: 5));
    await nucleo.ponerAlDia(maximo: const Duration(seconds: 60), insistir: true);
    await Actualizador.instancia.comprobar().timeout(const Duration(seconds: 90), onTimeout: () {});
    await terminar();
  }());
}

/// Apariencia elegida (Sistema, Claro u Oscuro). Se guarda en el dispositivo.
class TemaElegido extends Notifier<ThemeMode> {
  TemaElegido([this._inicial = ThemeMode.system]);

  final ThemeMode _inicial;
  static const _clave = 'tema';

  @override
  ThemeMode build() => _inicial;

  static Future<ThemeMode> leer() async {
    try {
      final v = (await SharedPreferences.getInstance()).getString(_clave);
      return ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
    } catch (_) {
      return ThemeMode.system;
    }
  }

  Future<void> elegir(ThemeMode m) async {
    state = m;
    try {
      await (await SharedPreferences.getInstance()).setString(_clave, m.name);
    } catch (_) {}
  }
}

final temaProvider = NotifierProvider<TemaElegido, ThemeMode>(TemaElegido.new);

String nombreTema(ThemeMode m) => switch (m) {
      ThemeMode.system => 'Como el sistema',
      ThemeMode.light => 'Claro',
      ThemeMode.dark => 'Oscuro',
    };

IconData iconoTema(ThemeMode m) => switch (m) {
      ThemeMode.system => LucideIcons.sunMoon,
      ThemeMode.light => LucideIcons.sun,
      ThemeMode.dark => LucideIcons.moon,
    };

/// Menú para elegir la apariencia, abierto junto a [ancla].
Future<void> elegirTema(BuildContext context, WidgetRef ref, Offset ancla) async {
  final actual = ref.read(temaProvider);
  final v = await menuEn<ThemeMode>(context, ancla, [
    for (final m in ThemeMode.values)
      opcionMenu(m, m == actual ? LucideIcons.check : iconoTema(m), nombreTema(m)),
  ]);
  if (v != null) await ref.read(temaProvider.notifier).elegir(v);
}

/// MaterialApp común: tema elegido (o el del sistema), español y puerta de sesión.
class AppBase extends ConsumerWidget {
  const AppBase({
    super.key,
    required this.titulo,
    required this.icono,
    required this.router,
    this.acentoClaro,
    this.acentoOscuro,
  });

  /// Color propio de la app (las apps separadas: rojo, azul, ámbar). Sin él, el neutro de Agenda.
  final Color? acentoClaro;
  final Color? acentoOscuro;

  final String titulo;
  final IconData icono;
  final RouterConfig<Object> router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: titulo,
      debugShowCheckedModeBanner: false,
      theme: temaApp(brillo: Brightness.light, acento: acentoClaro),
      darkTheme: temaApp(brillo: Brightness.dark, acento: acentoOscuro),
      themeMode: ref.watch(temaProvider),
      themeAnimationDuration: duracion,
      themeAnimationCurve: curva,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) =>
          SoltarTeclas(child: PuertaSesion(nombreApp: titulo, icono: icono, child: child!)),
    );
  }
}
