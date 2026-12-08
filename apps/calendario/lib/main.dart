import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/inicio.dart';

Future<void> main() => lanzarApp(nombre: 'calendario', tablas: tablasCalendario, app: const AppCalendario());

final _router = GoRouter(routes: [
  GoRoute(path: '/', builder: (context, state) => const InicioCalendario()),
]);

class AppCalendario extends StatelessWidget {
  const AppCalendario({super.key});

  @override
  Widget build(BuildContext context) =>
      AppBase(titulo: 'Calendario', acento: Acentos.calendario, icono: LucideIcons.calendarDays, router: _router);
}
