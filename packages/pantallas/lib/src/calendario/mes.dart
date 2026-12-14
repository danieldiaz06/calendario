import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';
import 'editor_evento.dart';

/// Lo que se arrastra en la vista de mes: un evento (desde un día) o un recordatorio.
class Arrastre {
  const Arrastre.evento(this.id, this.desde) : recordatorio = false;
  const Arrastre.recordatorio(this.id, this.desde) : recordatorio = true;
  final String id;
  final Fecha desde;
  final bool recordatorio;
}

/// Primer día (lunes) de la rejilla de 6 semanas que contiene el mes de [f].
Fecha inicioRejillaMes(Fecha f) => f.inicioMes.lunes;

class VistaMes extends ConsumerWidget {
  const VistaMes({super.key, required this.fecha, required this.onDia});

  final Fecha fecha;
  final ValueChanged<Fecha> onDia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};
    final inicio = inicioRejillaMes(fecha);
    final fin = inicio.sumarDias(41);
    final ocs = RepoEventos.expandir(eventos, inicio, fin);
    final hoy = Tiempo.hoy();

    return Column(children: [
      Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Esp.x2),
                child: Text(
                  MediaQuery.sizeOf(context).width < 600 ? iniciales[i] : nombresDia[i].substring(0, 3),
                  textAlign: TextAlign.center,
                  style: Tipo.secundario.copyWith(color: i >= 5 ? p.secundario.withValues(alpha: 0.7) : p.secundario),
                ),
              ),
            ),
        ]),
      ),
      Expanded(
        child: Column(children: [
          for (var s = 0; s < 6; s++)
            Expanded(
              child: Row(children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: _Celda(
                      dia: inicio.sumarDias(s * 7 + d),
                      delMes: inicio.sumarDias(s * 7 + d).mes == fecha.mes,
                      esHoy: inicio.sumarDias(s * 7 + d) == hoy,
                      ocurrencias: [for (final o in ocs) if (ocupaDia(o, inicio.sumarDias(s * 7 + d))) o],
                      recordatorios: recordatoriosDelDia(recs, inicio.sumarDias(s * 7 + d)),
                      colorLista: colorLista,
                      ultimaColumna: d == 6,
                      onTap: () => onDia(inicio.sumarDias(s * 7 + d)),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _Celda extends ConsumerWidget {
  const _Celda({
    required this.dia,
    required this.delMes,
    required this.esHoy,
    required this.ocurrencias,
    required this.recordatorios,
    required this.colorLista,
    required this.ultimaColumna,
    required this.onTap,
  });

  final Fecha dia;
  final bool delMes;
  final bool esHoy;
  final List<Ocurrencia> ocurrencias;
  final List<Reminder> recordatorios;
  final Map<String, Color> colorLista;
  final bool ultimaColumna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final repoE = ref.watch(eventosRepoProvider);
    final repoR = ref.watch(recordatoriosRepoProvider);
    final soloLectura = ref.watch(soloLecturaProvider);

    return DragTarget<Arrastre>(
      onWillAcceptWithDetails: (d) => d.data.desde != dia,
      onAcceptWithDetails: (d) {
        final a = d.data;
        if (a.recordatorio) {
          repoR.moverAFecha(a.id, dia);
        } else {
          repoE.desplazarDias(a.id, a.desde.diasHasta(dia));
        }
      },
      builder: (context, candidatos, _) => InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: candidatos.isNotEmpty ? p.seleccion : null,
            border: Border(
              bottom: BorderSide(color: p.linea),
              right: ultimaColumna ? BorderSide.none : BorderSide(color: p.linea),
            ),
          ),
          child: LayoutBuilder(builder: (context, c) {
            final ancha = c.maxWidth >= 88;
            const altoLinea = 20.0;
            final cabecera = Padding(
              padding: const EdgeInsets.all(Esp.x1),
              child: Align(
                alignment: ancha ? Alignment.topRight : Alignment.topCenter,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: esHoy ? rojo : null, shape: BoxShape.circle),
                  child: Text(
                    '${dia.dia}',
                    style: Tipo.secundario.copyWith(
                      color: esHoy ? Colors.white : (delMes ? p.texto : p.secundario.withValues(alpha: 0.6)),
                      fontWeight: esHoy ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            );

            final elementos = <Widget>[];
            for (final o in ocurrencias) {
              final color = colorEvento(o.evento);
              final texto = o.inicio != null && o.dia == dia ? '${horaTexto(o.inicio!)} ${o.evento.title}' : o.evento.title;
              final chip = o.evento.allDay
                  ? Container(
                      height: altoLinea - 2,
                      margin: const EdgeInsets.only(bottom: 2),
                      padding: const EdgeInsets.symmetric(horizontal: Esp.x1),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(4)),
                      alignment: Alignment.centerLeft,
                      child: Text(o.evento.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.texto)),
                    )
                  : SizedBox(
                      height: altoLinea,
                      child: Row(children: [
                        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                        const SizedBox(width: Esp.x1),
                        Expanded(
                          child: Text(texto,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.texto)),
                        ),
                      ]),
                    );
              final abrir = GestureDetector(onTap: () => abrirOcurrencia(context, ref, o), child: chip);
              if (soloLectura(o.evento)) {
                elementos.add(abrir);
                continue;
              }
              elementos.add(Draggable<Arrastre>(
                data: Arrastre.evento(o.evento.id, dia),
                feedback: _Fantasma(texto: o.evento.title, color: color),
                childWhenDragging: Opacity(opacity: 0.3, child: chip),
                child: abrir,
              ));
            }
            for (final r in recordatorios) {
              final color = r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento);
              final chip = SizedBox(
                height: altoLinea,
                child: ChipRecordatorio(r: r, color: color, onCompletar: (v) => repoR.completar(r.id, v)),
              );
              elementos.add(Draggable<Arrastre>(
                data: Arrastre.recordatorio(r.id, dia),
                feedback: _Fantasma(texto: r.title, color: color),
                childWhenDragging: Opacity(opacity: 0.3, child: chip),
                child: chip,
              ));
            }

            if (!ancha) {
              // Celda estrecha (móvil): puntos de color.
              final colores = [
                for (final o in ocurrencias) colorEvento(o.evento),
                for (final r in recordatorios) r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento),
              ];
              return Column(children: [
                cabecera,
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 3,
                  runSpacing: 3,
                  children: [
                    for (final c in colores.take(6))
                      Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                  ],
                ),
              ]);
            }

            final caben = ((c.maxHeight - 32) / altoLinea).floor().clamp(0, 20);
            final visibles = elementos.length <= caben ? elementos : elementos.take((caben - 1).clamp(0, 20)).toList();
            final resto = elementos.length - visibles.length;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              cabecera,
              Expanded(
                child: ClipRect(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Esp.x1),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ...visibles,
                      if (resto > 0)
                        Text('$resto más', style: Tipo.secundario.copyWith(color: p.secundario)),
                    ]),
                  ),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

class _Fantasma extends StatelessWidget {
  const _Fantasma({required this.texto, required this.color});
  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Material(
      color: p.fondo,
      elevation: 8,
      borderRadius: BorderRadius.circular(radio),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radio),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: p.texto)),
      ),
    );
  }
}
