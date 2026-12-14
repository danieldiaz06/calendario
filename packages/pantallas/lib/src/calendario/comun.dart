import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:material_ui/material_ui.dart';


/// Vistas del calendario. En el iPhone, Año y Mes son niveles por encima del día
/// (como en Calendario de Apple) y Día, Varios días y Lista son formas de ver el día.
enum VistaCal { dia, varios, semana, mes, anio, lista }

extension VistaCalX on VistaCal {
  String get nombre => switch (this) {
        VistaCal.dia => 'Día',
        VistaCal.varios => 'Varios días',
        VistaCal.semana => 'Semana',
        VistaCal.mes => 'Mes',
        VistaCal.anio => 'Año',
        VistaCal.lista => 'Lista',
      };
}

/// Cómo se ve el mes en el iPhone.
enum EstiloMes { compacto, detallado, lista }

extension EstiloMesX on EstiloMes {
  String get nombre => switch (this) {
        EstiloMes.compacto => 'Compacta',
        EstiloMes.detallado => 'Detalles',
        EstiloMes.lista => 'Lista',
      };
  IconData get icono => switch (this) {
        EstiloMes.compacto => LucideIcons.grip,
        EstiloMes.detallado => LucideIcons.layoutGrid,
        EstiloMes.lista => LucideIcons.listCollapse,
      };
}

String capitalizar(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// "Miércoles – 9 dic 2026".
String diaConAnio(Fecha f) =>
    '${capitalizar(nombresDia[f.diaSemana - 1])} – ${f.dia} ${nombresMes[f.mes - 1].substring(0, 3)} ${f.anio}';

/// Colores de lo que hay en cada día (eventos y recordatorios pendientes) entre [desde] y [hasta].
Map<Fecha, List<Color>> coloresPorDia(
  List<Event> eventos,
  List<Reminder> recs,
  Map<String, Color> colorLista,
  Color acento,
  Fecha desde,
  Fecha hasta,
) {
  final res = <Fecha, List<Color>>{};
  for (final o in RepoEventos.expandir(eventos, desde, hasta)) {
    for (var f = o.dia < desde ? desde : o.dia; f <= o.ultimoDia && f <= hasta; f = f.sumarDias(1)) {
      (res[f] ??= []).add(colorEvento(o.evento));
    }
  }
  for (final r in recs) {
    final f = r.fecha;
    if (r.parentId != null || r.completado || f == null || f < desde || f > hasta) continue;
    (res[f] ??= []).add(r.listId == null ? acento : (colorLista[r.listId] ?? acento));
  }
  return res;
}

/// Minutos desde las 00:00 (hora de Madrid) de un instante UTC.
int minutosDelDia(DateTime utc) {
  final m = Tiempo.aMadrid(utc);
  return m.hour * 60 + m.minute;
}

/// Tramo [inicio, fin) en minutos que ocupa una ocurrencia con hora en el día [d].
(int, int) tramoEnDia(Ocurrencia o, Fecha d) {
  final ini = o.dia == d ? minutosDelDia(o.inicio!) : 0;
  final fin = o.ultimoDia == d && Fecha.deInstante(o.fin!) == d ? minutosDelDia(o.fin!) : 24 * 60;
  return (ini, fin <= ini ? ini + 15 : fin);
}

bool ocupaDia(Ocurrencia o, Fecha d) => o.dia <= d && o.ultimoDia >= d;

Color colorEvento(Event e) => colorElegible(e.color);

String rangoHoras(Ocurrencia o) => '${horaTexto(o.inicio!)} – ${horaTexto(o.fin!)}';

/// Recordatorios con fecha que se ven en un día (pendientes y completados).
List<Reminder> recordatoriosDelDia(List<Reminder> todos, Fecha d) =>
    todos.where((r) => r.parentId == null && r.fecha == d).toList()
      ..sort((a, b) {
        if (a.dueAt == null) return b.dueAt == null ? 0 : -1;
        if (b.dueAt == null) return 1;
        return a.dueAt!.compareTo(b.dueAt!);
      });

/// Casilla pequeña para completar recordatorios desde el calendario.
class CasillaRecordatorio extends StatelessWidget {
  const CasillaRecordatorio({super.key, required this.hecho, required this.color, required this.onChanged, this.tamano = 14});

  final bool hecho;
  final Color color;
  final ValueChanged<bool> onChanged;
  final double tamano;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: hecho,
        button: true,
        label: hecho ? 'Marcar como pendiente' : 'Completar recordatorio',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(!hecho),
          child: Padding(
            padding: const EdgeInsets.all(Esp.x1),
            child: AnimatedContainer(
              duration: duracion,
              curve: curva,
              width: tamano,
              height: tamano,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hecho ? color : Colors.transparent,
                border: Border.all(color: color, width: 1.5),
              ),
              child: hecho ? Icon(LucideIcons.check, size: tamano * 0.65, color: Colors.white) : null,
            ),
          ),
        ),
      );
}

/// Línea de un recordatorio dentro del calendario.
class ChipRecordatorio extends StatelessWidget {
  const ChipRecordatorio(
      {super.key, required this.r, required this.color, required this.onCompletar, this.conHora = true, this.tamano = 14});

  final Reminder r;
  final Color color;
  final ValueChanged<bool> onCompletar;
  final bool conHora;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Row(children: [
      CasillaRecordatorio(hecho: r.completado, color: color, tamano: tamano, onChanged: onCompletar),
      const SizedBox(width: 2),
      Expanded(
        child: Text(
          conHora && r.dueAt != null ? '${horaTexto(r.dueAt!)} ${r.title}' : r.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Tipo.secundario.copyWith(
            color: r.completado ? p.secundario : p.texto,
            decoration: r.completado ? TextDecoration.lineThrough : null,
          ),
        ),
      ),
    ]);
  }
}
