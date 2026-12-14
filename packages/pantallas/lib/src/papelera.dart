import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final _eventosBorrados = StreamProvider((ref) => ref.watch(eventosRepoProvider).papelera());
final _recordatoriosBorrados = StreamProvider((ref) => ref.watch(recordatoriosRepoProvider).papelera());

/// Eventos y recordatorios eliminados en los últimos 30 días (las notas tienen su propia papelera).
Future<void> abrirEliminados(BuildContext context) =>
    mostrarPanel<void>(context, ancho: 480, builder: (_) => const PanelEliminados());

class PanelEliminados extends ConsumerWidget {
  const PanelEliminados({super.key});

  String _cuando(Event e) {
    if (e.allDay) return fechaCorta(Fecha.parse(e.startDate)!);
    return '${fechaCorta(Fecha.deInstante(e.startAt!))} · ${horaTexto(e.startAt!)}';
  }

  String _quedan(DateTime borrado) {
    final dias = RepoNotas.diasPapelera - Tiempo.ahoraUtc().difference(borrado).inDays;
    return dias <= 1 ? 'Se borra mañana' : 'Se borra en $dias días';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final eventos = ref.watch(_eventosBorrados).value ?? const <Event>[];
    final recs = ref.watch(_recordatoriosBorrados).value ?? const <Reminder>[];
    final repoE = ref.read(eventosRepoProvider);
    final repoR = ref.read(recordatoriosRepoProvider);

    Widget fila({
      required Key key,
      required IconData icono,
      required Color color,
      required String titulo,
      required String detalle,
      required VoidCallback restaurar,
      required VoidCallback borrar,
    }) =>
        ConstrainedBox(
          key: key,
          constraints: const BoxConstraints(minHeight: tactil),
          child: Row(children: [
            Icon(icono, size: 18, color: color),
            const SizedBox(width: Esp.x3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(titulo.isEmpty ? 'Sin título' : titulo,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
                Text(detalle, style: Tipo.secundario.copyWith(color: p.secundario)),
              ]),
            ),
            BotonIcono(icono: LucideIcons.undo2, ayuda: 'Recuperar', color: p.acento, onPressed: restaurar),
            BotonIcono(icono: LucideIcons.trash2, ayuda: 'Eliminar para siempre', color: p.secundario, onPressed: borrar),
          ]),
        );

    Future<void> vaciar() async {
      final ok = await confirmar(context,
          titulo: 'Vaciar Eliminados recientemente',
          mensaje: 'Se borrarán para siempre ${eventos.length + recs.length} elementos. No se puede deshacer.',
          aceptar: 'Vaciar');
      if (!ok) return;
      for (final e in eventos) {
        await repoE.borrarDefinitivo(e.id);
      }
      for (final r in recs) {
        await repoR.borrarDefinitivo(r.id);
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(Esp.x5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(child: Text('Eliminados recientemente', style: Tipo.seccion)),
          BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
        ]),
        const SizedBox(height: Esp.x1),
        Text('Eventos y recordatorios borrados. Se pueden recuperar durante 30 días.',
            style: Tipo.secundario.copyWith(color: p.secundario)),
        const SizedBox(height: Esp.x3),
        if (eventos.isEmpty && recs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Esp.x4),
            child: Text('No hay nada eliminado.', style: Tipo.texto.copyWith(color: p.secundario)),
          ),
        if (eventos.isNotEmpty) const TituloSeccion('Eventos'),
        for (final e in eventos)
          fila(
            key: ValueKey('borrado-${e.id}'),
            icono: LucideIcons.calendar,
            color: colorElegible(e.color),
            titulo: e.title,
            detalle: '${_cuando(e)} · ${_quedan(e.trashedAt!)}',
            restaurar: () => repoE.restaurar(e.id),
            borrar: () => repoE.borrarDefinitivo(e.id),
          ),
        if (recs.isNotEmpty) const TituloSeccion('Recordatorios'),
        for (final r in recs)
          fila(
            key: ValueKey('borrado-${r.id}'),
            icono: LucideIcons.circleCheck,
            color: p.secundario,
            titulo: r.title,
            detalle: _quedan(r.trashedAt!),
            restaurar: () => repoR.restaurar(r.id),
            borrar: () => repoR.borrarDefinitivo(r.id),
          ),
        if (eventos.isNotEmpty || recs.isNotEmpty) ...[
          const SizedBox(height: Esp.x3),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: rojo),
              onPressed: vaciar,
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text('Vaciar'),
            ),
          ),
        ],
      ]),
    );
  }
}
