import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';

/// Meses uno debajo de otro, como en Calendario del iPhone (se sigue bajando o subiendo).
/// [estilo] compacto: rayitas de colores; detallado: los títulos de lo que hay cada día.
class MesesContinuos extends ConsumerStatefulWidget {
  const MesesContinuos({
    super.key,
    required this.mes,
    required this.elegido,
    required this.estilo,
    required this.onDia,
  });

  /// Mes que aparece arriba al abrir.
  final Fecha mes;
  final Fecha elegido;
  final EstiloMes estilo;
  final ValueChanged<Fecha> onDia;

  @override
  ConsumerState<MesesContinuos> createState() => _MesesContinuosState();
}

class _MesesContinuosState extends ConsumerState<MesesContinuos> {
  final _centro = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};
    final base = widget.mes.inicioMes;

    Widget mes(int desplazamiento) => _Mes(
          key: ValueKey('mes-${base.sumarMeses(desplazamiento).iso}'),
          mes: base.sumarMeses(desplazamiento),
          elegido: widget.elegido,
          estilo: widget.estilo,
          eventos: eventos,
          recs: recs,
          colorLista: colorLista,
          acento: p.acento,
          onDia: widget.onDia,
        );

    return Column(children: [
      Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.linea))),
        padding: const EdgeInsets.symmetric(vertical: Esp.x1),
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(iniciales[i],
                  textAlign: TextAlign.center,
                  style: Tipo.secundario.copyWith(color: i >= 5 ? p.secundario : p.texto, fontSize: 12)),
            ),
        ]),
      ),
      Expanded(
        child: CustomScrollView(center: _centro, slivers: [
          SliverList.builder(itemCount: 120, itemBuilder: (_, i) => mes(-1 - i)),
          SliverToBoxAdapter(key: _centro, child: mes(0)),
          SliverList.builder(itemCount: 120, itemBuilder: (_, i) => mes(1 + i)),
          SliverToBoxAdapter(child: SizedBox(height: Esp.x12 + MediaQuery.paddingOf(context).bottom)),
        ]),
      ),
    ]);
  }
}

class _Mes extends StatelessWidget {
  const _Mes({
    super.key,
    required this.mes,
    required this.elegido,
    required this.estilo,
    required this.eventos,
    required this.recs,
    required this.colorLista,
    required this.acento,
    required this.onDia,
  });

  final Fecha mes;
  final Fecha elegido;
  final EstiloMes estilo;
  final List<Event> eventos;
  final List<Reminder> recs;
  final Map<String, Color> colorLista;
  final Color acento;
  final ValueChanged<Fecha> onDia;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final hoy = Tiempo.hoy();
    final fin = Fecha(mes.anio, mes.mes, mes.diasDelMes);
    final detallado = estilo == EstiloMes.detallado;
    final colores = coloresPorDia(eventos, recs, colorLista, acento, mes, fin);
    final ocs = detallado ? RepoEventos.expandir(eventos, mes, fin) : const <Ocurrencia>[];
    final inicio = mes.lunes;
    final semanas = ((mes.diaSemana - 1 + mes.diasDelMes) / 7).ceil();
    final alto = detallado ? 104.0 : 62.0;
    final esEste = mes.anio == hoy.anio && mes.mes == hoy.mes;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Nombre del mes sobre la columna de su primer día.
      LayoutBuilder(
        builder: (context, c) => Padding(
          padding: EdgeInsets.only(
            top: Esp.x4,
            bottom: Esp.x1,
            left: ((mes.diaSemana - 1) * c.maxWidth / 7 + Esp.x2).clamp(0.0, (c.maxWidth - 150).clamp(0.0, c.maxWidth)),
          ),
          child: Text(
            mes.mes == 1 ? 'Enero ${mes.anio}' : capitalizar(nombresMes[mes.mes - 1]),
            maxLines: 1,
            overflow: TextOverflow.visible,
            softWrap: false,
            style: Tipo.seccion.copyWith(color: esEste ? p.acento : p.texto, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      for (var s = 0; s < semanas; s++)
        Container(
          height: alto,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.linea))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var d = 0; d < 7; d++)
              Expanded(
                child: Builder(builder: (context) {
                  final f = inicio.sumarDias(s * 7 + d);
                  if (f.mes != mes.mes) return const SizedBox.shrink();
                  return _Dia(
                    dia: f,
                    esHoy: f == hoy,
                    elegido: f == elegido,
                    colores: colores[f] ?? const [],
                    ocurrencias: detallado ? [for (final o in ocs) if (ocupaDia(o, f)) o] : const [],
                    recordatorios: detallado ? recordatoriosDelDia(recs, f).where((r) => !r.completado).toList() : const [],
                    colorLista: colorLista,
                    detallado: detallado,
                    onTap: () => onDia(f),
                  );
                }),
              ),
          ]),
        ),
    ]);
  }
}

class _Dia extends StatelessWidget {
  const _Dia({
    required this.dia,
    required this.esHoy,
    required this.elegido,
    required this.colores,
    required this.ocurrencias,
    required this.recordatorios,
    required this.colorLista,
    required this.detallado,
    required this.onTap,
  });

  final Fecha dia;
  final bool esHoy;
  final bool elegido;
  final List<Color> colores;
  final List<Ocurrencia> ocurrencias;
  final List<Reminder> recordatorios;
  final Map<String, Color> colorLista;
  final bool detallado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final finde = dia.diaSemana >= 6;
    final fondo = esHoy ? rojo : (elegido ? p.texto : null);
    final numero = Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      child: Text(
        '${dia.dia}',
        style: Tipo.texto.copyWith(
          fontSize: 17,
          fontWeight: esHoy || elegido ? FontWeight.w700 : FontWeight.w500,
          color: esHoy ? Colors.white : (elegido ? p.fondo : (finde ? p.secundario : p.texto)),
        ),
      ),
    );

    Widget indicador;
    if (!detallado) {
      // Rayita con un trozo de color por cada cosa (hasta 4).
      final c = colores.take(4).toList();
      indicador = c.isEmpty
          ? const SizedBox(height: 6)
          : ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                width: c.length == 1 ? 6 : 6.0 * c.length + 2,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final x in c) Expanded(child: ColoredBox(color: x, child: const SizedBox.expand())),
                ]),
              ),
            );
    } else {
      final lineas = <Widget>[
        for (final o in ocurrencias)
          _Linea(texto: o.evento.title, color: colorEvento(o.evento), relleno: o.evento.allDay),
        for (final r in recordatorios)
          _Linea(
              texto: r.title,
              color: r.listId == null ? p.acento : (colorLista[r.listId] ?? p.acento),
              relleno: false),
      ];
      const caben = 3;
      indicador = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...lineas.take(lineas.length > caben ? caben - 1 : caben),
        if (lineas.length > caben)
          Text('+${lineas.length - caben + 1}',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: fuente, package: paqueteFuente, fontSize: 9.5, color: p.secundario)),
      ]);
    }

    return Semantics(
      button: true,
      label: fechaLarga(dia),
      child: InkWell(
        key: ValueKey('dia-${dia.iso}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: Esp.x1, left: 1, right: 1),
          child: Column(children: [
            numero,
            const SizedBox(height: 4),
            if (detallado) Expanded(child: ClipRect(child: indicador)) else indicador,
          ]),
        ),
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({required this.texto, required this.color, required this.relleno});
  final String texto;
  final Color color;
  final bool relleno;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Container(
      height: 15,
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: relleno ? 0.35 : 0.18),
        borderRadius: BorderRadius.circular(3),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        texto,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        style: TextStyle(fontFamily: fuente, package: paqueteFuente, fontSize: 9.5, height: 1.2, color: p.texto),
      ),
    );
  }
}
