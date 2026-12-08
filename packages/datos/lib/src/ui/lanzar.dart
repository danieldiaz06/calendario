import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo.dart';
import '../sync/esquema.dart';
import 'pie_sesion.dart';

/// Abre datos y sesión y arranca la app.
Future<void> lanzarApp({
  required String nombre,
  required List<EspecTabla> tablas,
  required Widget app,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final nucleo = await Nucleo.abrir(nombre: nombre, tablas: tablas);
  runApp(ProviderScope(
    overrides: [nucleoProvider.overrideWith((ref) => nucleo)],
    child: app,
  ));
}

/// MaterialApp común: tema claro/oscuro según el sistema, español y puerta de sesión.
class AppBase extends StatelessWidget {
  const AppBase({
    super.key,
    required this.titulo,
    required this.acento,
    required this.icono,
    required this.router,
  });

  final String titulo;
  final Color acento;
  final IconData icono;
  final RouterConfig<Object> router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: titulo,
      debugShowCheckedModeBanner: false,
      theme: temaApp(acento: acento, brillo: Brightness.light),
      darkTheme: temaApp(acento: acento, brillo: Brightness.dark),
      themeMode: ThemeMode.system,
      themeAnimationDuration: duracion,
      themeAnimationCurve: curva,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) => PuertaSesion(nombreApp: titulo, icono: icono, child: child!),
    );
  }
}
