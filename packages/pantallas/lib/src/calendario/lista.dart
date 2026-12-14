import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';
import 'editor_evento.dart';

/// Vista de lista: lo que hay desde [desde] en adelante, agrupado por días (solo días con algo).
class VistaLista extends ConsumerWidget {
  const VistaLista({super.key, required this.desde, required this.onDia, this.dias = 90});

  final Fecha desde;
  final int dias;
  final ValueChanged<Fecha> onDia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};
    final repoR = ref.watch(recordatoriosRepoProvider);
    final hasta = desde.sumarDias(dias - 1);
    final ocs = RepoEventos.expandir(eventos, desde, hasta);
    final hoy = Tiempo.hoy();

    final filas = <Widget>[];
    for (var f = desde; f <= hasta; f = f.sumarDias(1)) {
      final delDia = [for (final o in ocs) if (ocupaDia(o, f)) o]
        ..sort((a, b) {
          if (a.evento.allDay != b.evento.allDay) return a.evento.allDay ? -1 : 1;
          if (a.inicio == null || b.inicio == null) return 0;
          return a.inicio!.compareTo(b.inicio!);
        });
      final recsDia = recordatoriosDelDia(recs, f);
      if (delDia.isEmpty && recsDia.isEmpty) continue;
      final dia = f;
      filas.add(InkWell(
        key: ValueKey('lista-dia-${f.iso}'),
        onTap: () => onDia(dia),
        child: Container(
          width: double.infinity,
          color: p.lateral,
          padding: const EdgeInsets.symmetric(horizontal: Esp.x4, vertical: Esp.x2),
          child: Text(
            f == hoy ? 'Hoy · ${diaConAnio(f)}' : diaConAnio(f),
            style: Tipo.secundario.copyWith(color: f == hoy ? rojo : p.texto, fontWeight: FontWeight.w600),
          ),
        ),
      ));
      for (final o in delDia) {
        filas.add(InkWell(
          onTap: () => abrirOcurrencia(context, ref, o),
          child: Container(
            constraints: const BoxConstraints(minHeight: tactil + 8),
            padding: const EdgeInsets.symmetric(horizontal: Esp.x4, vertical: Esp.x2),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
            child: Row(children: [
              SizedBox(
                width: 64,
                child: o.evento.allDay
                    ? Text('todo el día', style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 12))
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.dia == f ? horaTexto(o.inicio!) : '00:00',
                            style: Tipo.secundario.copyWith(color: p.texto)),
                        Text(o.ultimoDia == f ? horaTexto(o.fin!) : '24:00',
                            style: Tipo.secundario.copyWith(color: p.secundario, fontSize: 12)),
                      ]),
              ),
              Container(
                width: 4,
                height: 32,
                margin: const EdgeInsets.only(right: Esp.x3),
                decoration: BoxDecoration(color: colorEvento(o.evento), borderRadius: BorderRadius.circular(2)),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.evento.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
                  if (o.evento.location.isNotEmpty)
                    Text(o.evento.location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tipo.secundario.copyWith(color: p.secundario)),
                ]),
              ),
            ]),
          ),
        ));
      }
      for (final r in recsDia) {
        filas.add(Container(
          height: tactil,
          padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
          child: ChipRecordatorio(
            r: r,
            tamano: 18,
            color: r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento),
            onCompletar: (v) => repoR.completar(r.id, v),
          ),
        ));
      }
    }
    if (filas.isEmpty) {
      return const Vacio(icono: LucideIcons.calendar, texto: 'Nada en los próximos días');
    }
    return ListView(padding: EdgeInsets.only(bottom: Esp.x12 + MediaQuery.paddingOf(context).bottom), children: filas);
  }
}
