import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:material_ui/material_ui.dart';

/// Selector de repetición: las opciones simples y «Días concretos…» (lunes y miércoles, entre semana…).
class SelectorRepeticion extends StatelessWidget {
  const SelectorRepeticion({super.key, required this.valor, required this.onChanged, this.inicio});

  final Repeticion valor;
  final ValueChanged<Repeticion> onChanged;

  /// Día de inicio: al elegir días concretos se marca su día de la semana por defecto.
  final Fecha? inicio;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return PopupMenuButton<String>(
      key: const ValueKey('elegir-repeticion'),
      tooltip: 'Repetir',
      onSelected: (v) async {
        if (v == 'dias') {
          final r = await elegirDiasSemana(context, valor, inicio: inicio);
          if (r != null) onChanged(r);
        } else {
          onChanged(Repeticion.de(v));
        }
      },
      itemBuilder: (_) => [
        for (final r in Repeticion.values)
          PopupMenuItem(
            value: r.codigo,
            child: Row(children: [
              Icon(r == valor ? LucideIcons.check : null, size: 16),
              const SizedBox(width: Esp.x2),
              Flexible(child: Text(r.texto, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        PopupMenuItem(
          value: 'dias',
          child: Row(children: [
            Icon(valor.porDias ? LucideIcons.check : null, size: 16),
            const SizedBox(width: Esp.x2),
            Flexible(
              child: Text(valor.porDias ? '${valor.texto}…' : 'Días concretos…',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: Esp.x2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(valor.texto,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
          ),
          const SizedBox(width: Esp.x1),
          Icon(LucideIcons.chevronsUpDown, size: 16, color: p.secundario),
        ]),
      ),
    );
  }
}

/// Elige los días de la semana en que se repite. null = cancelado.
Future<Repeticion?> elegirDiasSemana(BuildContext context, Repeticion actual, {Fecha? inicio}) {
  final marcados = <int>{...actual.dias};
  if (marcados.isEmpty) marcados.add((inicio ?? Tiempo.hoy()).diaSemana);
  return showDialog<Repeticion>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Repetir los días'),
        content: Wrap(spacing: Esp.x2, runSpacing: Esp.x2, children: [
          for (var d = 1; d <= 7; d++)
            FilterChip(
              key: ValueKey('dia-$d'),
              label: Text(nombresDia[d - 1].substring(0, 3)),
              tooltip: nombresDia[d - 1],
              selected: marcados.contains(d),
              onSelected: (v) => setState(() => v ? marcados.add(d) : marcados.remove(d)),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: marcados.isEmpty ? null : () => Navigator.of(context).pop(Repeticion.enDias(marcados)),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    ),
  );
}

/// A qué repeticiones de una serie afecta un cambio o un borrado.
enum Alcance { soloEste, siguientes, todos }

Future<Alcance?> preguntarAlcance(BuildContext context, {required bool borrar}) => showDialog<Alcance>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(borrar ? 'Eliminar evento repetido' : 'Guardar evento repetido'),
        content: Text(borrar ? '¿Qué repeticiones quieres eliminar?' : '¿A qué repeticiones se aplican los cambios?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          TextButton(
            key: const ValueKey('alcance-este'),
            onPressed: () => Navigator.of(context).pop(Alcance.soloEste),
            child: const Text('Solo este'),
          ),
          TextButton(
            key: const ValueKey('alcance-siguientes'),
            onPressed: () => Navigator.of(context).pop(Alcance.siguientes),
            child: const Text('Este y los siguientes'),
          ),
          FilledButton(
            key: const ValueKey('alcance-todos'),
            style: borrar ? FilledButton.styleFrom(backgroundColor: rojo) : null,
            onPressed: () => Navigator.of(context).pop(Alcance.todos),
            child: const Text('Todos'),
          ),
        ],
      ),
    );
