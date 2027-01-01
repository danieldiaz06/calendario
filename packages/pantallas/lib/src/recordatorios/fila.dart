import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';

/// Casilla redonda para completar.
class Casilla extends StatelessWidget {
  const Casilla({super.key, required this.hecho, required this.color, required this.onChanged, this.tamano = 22});

  final bool hecho;
  final Color color;
  final ValueChanged<bool> onChanged;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Semantics(
      checked: hecho,
      button: true,
      label: hecho ? 'Marcar como pendiente' : 'Completar',
      child: InkResponse(
        onTap: () => onChanged(!hecho),
        radius: tactil / 2,
        child: SizedBox(
          width: tactil,
          height: tactil,
          child: Center(
            child: AnimatedContainer(
              duration: duracion,
              curve: curva,
              width: tamano,
              height: tamano,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hecho ? color : Colors.transparent,
                border: Border.all(color: hecho ? color : p.secundario.withValues(alpha: 0.6), width: 1.5),
              ),
              child: hecho ? Icon(LucideIcons.check, size: tamano * 0.6, color: Colors.white) : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila de un recordatorio con sus subtareas.
class FilaRecordatorio extends ConsumerWidget {
  const FilaRecordatorio({
    super.key,
    required this.r,
    required this.hijos,
    required this.lista,
    required this.mostrarLista,
    required this.onAbrir,
  });

  final Reminder r;
  final List<Reminder> hijos;
  final ReminderList? lista;
  final bool mostrarLista;
  final VoidCallback onAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final repo = ref.watch(recordatoriosRepoProvider);
    final ahora = ref.watch(relojProvider).value ?? Tiempo.ahoraUtc();
    final color = lista != null ? colorElegible(lista!.color) : p.acento;
    final venc = textoVencimiento(r);
    final vencido = r.vencido(ahora);
    final hechos = hijos.where((h) => h.completado).length;

    final meta = <Widget>[
      if (venc != null)
        Text(venc, style: Tipo.secundario.copyWith(color: vencido ? rojo : p.secundario)),
      if (r.repeticion != Repeticion.ninguna) Icon(LucideIcons.repeat, size: 12, color: p.secundario),
      if (r.alarm && r.dueAt != null) Icon(LucideIcons.alarmClock, size: 12, color: vencido ? rojo : p.acento),
      if (mostrarLista && lista != null)
        Text(lista!.name, style: Tipo.secundario.copyWith(color: color)),
      if (hijos.isNotEmpty) Text('$hechos/${hijos.length} subtareas', style: Tipo.secundario.copyWith(color: p.secundario)),
      if (r.notes.trim().isNotEmpty) Icon(LucideIcons.textAlignStart, size: 12, color: p.secundario),
    ];

    Future<void> borrar() async {
      final avisos = ScaffoldMessenger.maybeOf(context);
      await repo.borrar(r.id);
      avisos
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: const Text('Recordatorio eliminado'),
          persist: false, // con un botón, Flutter lo dejaría puesto para siempre
          action: SnackBarAction(label: 'Deshacer', onPressed: () => repo.restaurar(r.id)),
        ));
    }

    Future<void> menu(Offset pos) async {
      final v = await menuEn<String>(context, pos, [
        opcionMenu('editar', LucideIcons.pencil, 'Editar'),
        opcionMenu('borrar', LucideIcons.trash2, 'Eliminar', peligro: true),
      ]);
      if (v == 'editar') onAbrir();
      if (v == 'borrar') await borrar();
    }

    return Deslizable(
      inicio: [
        AccionDeslizar(
          icono: r.completado ? LucideIcons.rotateCcw : LucideIcons.check,
          etiqueta: r.completado ? 'Pendiente' : 'Hecho',
          color: p.acento,
          alPulsar: () => repo.completar(r.id, !r.completado),
        ),
      ],
      fin: [
        AccionDeslizar(icono: LucideIcons.trash2, etiqueta: 'Eliminar', color: rojo, quitaFila: true, alPulsar: borrar),
        AccionDeslizar(icono: LucideIcons.slidersHorizontal, etiqueta: 'Detalles', color: grisAccion, alPulsar: onAbrir),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: onAbrir,
        onLongPress: () {
          final box = context.findRenderObject() as RenderBox?;
          menu(box == null ? Offset.zero : box.localToGlobal(box.size.centerRight(Offset.zero)));
        },
        onSecondaryTapUp: (d) => menu(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.only(left: Esp.x2, right: Esp.x4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Casilla(hecho: r.completado, color: color, onChanged: (v) => repo.completar(r.id, v)),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: tactil),
                padding: const EdgeInsets.symmetric(vertical: Esp.x3 - 1),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    if (r.priority > 0)
                      TextSpan(
                          text: '${'!' * r.priority} ',
                          style: TextStyle(color: color, fontWeight: FontWeight.w700)),
                    TextSpan(text: r.title.isEmpty ? 'Sin título' : r.title),
                  ]), style: Tipo.texto.copyWith(color: r.completado || r.title.isEmpty ? p.secundario : p.texto)),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: Esp.x2,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: meta,
                    ),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
      for (final h in hijos)
        Padding(
          padding: const EdgeInsets.only(left: Esp.x2 + tactil - Esp.x2, right: Esp.x4),
          child: InkWell(
            onTap: onAbrir,
            child: Row(children: [
              Casilla(hecho: h.completado, color: color, tamano: 18, onChanged: (v) => repo.completar(h.id, v)),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: tactil),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
                  child: Text(h.title.isEmpty ? 'Sin título' : h.title,
                      style: Tipo.texto.copyWith(color: h.completado ? p.secundario : p.texto)),
                ),
              ),
            ]),
          ),
        ),
    ]),
    );
  }
}
