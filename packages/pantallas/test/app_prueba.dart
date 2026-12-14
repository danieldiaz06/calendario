import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pantallas/apps_separadas.dart' show ArmazonSolo;
import 'package:pantallas/src/widget_ios.dart';

/// Una sola pantalla montada como en las apps separadas (para los tests).
class AppPrueba extends StatefulWidget {
  const AppPrueba(this.pantalla, {super.key});

  final Widget pantalla;

  @override
  State<AppPrueba> createState() => _AppPruebaState();
}

class _AppPruebaState extends State<AppPrueba> {
  late final _router = GoRouter(routes: [
    GoRoute(path: '/', builder: (context, state) => PublicadorWidget(child: ArmazonSolo(child: widget.pantalla))),
  ]);

  @override
  Widget build(BuildContext context) => AppBase(titulo: 'Pruebas', icono: LucideIcons.calendarCheck, router: _router);
}
