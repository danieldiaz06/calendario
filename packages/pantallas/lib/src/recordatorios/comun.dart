import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:material_ui/material_ui.dart';


const nombresPrioridad = ['Ninguna', 'Baja', 'Media', 'Alta'];

extension VistaX on VistaRecordatorios {
  String get nombre => switch (this) {
        VistaRecordatorios.hoy => 'Hoy',
        VistaRecordatorios.programados => 'Programados',
        VistaRecordatorios.todos => 'Todos',
        VistaRecordatorios.completados => 'Completados',
      };

  IconData get icono => switch (this) {
        VistaRecordatorios.hoy => LucideIcons.sun,
        VistaRecordatorios.programados => LucideIcons.calendarClock,
        VistaRecordatorios.todos => LucideIcons.inbox,
        VistaRecordatorios.completados => LucideIcons.circleCheck,
      };

  String get vacio => switch (this) {
        VistaRecordatorios.hoy => 'Nada para hoy',
        VistaRecordatorios.programados => 'No hay recordatorios con fecha',
        VistaRecordatorios.todos => 'No hay recordatorios pendientes',
        VistaRecordatorios.completados => 'Aún no has completado nada',
      };
}

/// "Mañana, 18:00", "lun 8 dic" o null si no tiene fecha.
String? textoVencimiento(Reminder r) {
  final f = r.fecha;
  if (f == null) return null;
  return r.tieneHora ? '${fechaCorta(f)}, ${horaTexto(r.dueAt!)}' : fechaCorta(f);
}

/// Diálogo para crear o editar una lista (o un calendario): nombre y color.
Future<(String, int)?> pedirLista(BuildContext context,
    {String nombre = '', int color = 0, bool nueva = true, bool calendario = false}) {
  final cosa = calendario ? 'calendario' : 'lista';
  final c = TextEditingController(text: nombre);
  var elegido = color;
  return showDialog<(String, int)>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, setState) {
      void enviar() {
        final t = c.text.trim();
        if (t.isNotEmpty) Navigator.of(context).pop((t, elegido));
      }

      return AlertDialog(
        title: Text(nueva ? (calendario ? 'Nuevo calendario' : 'Nueva lista') : 'Editar $cosa'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: c,
              autofocus: true,
              decoration: InputDecoration(hintText: calendario ? 'Nombre (p. ej. Universidad)' : 'Nombre de la lista'),
              onSubmitted: (_) => enviar(),
            ),
            const SizedBox(height: Esp.x4),
            SelectorColor(seleccionado: elegido, onChanged: (i) => setState(() => elegido = i)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: enviar, child: Text(nueva ? 'Crear' : 'Guardar')),
        ],
      );
    }),
  );
}
