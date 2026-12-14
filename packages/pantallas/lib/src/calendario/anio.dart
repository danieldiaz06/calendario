import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'comun.dart';

/// Vista de año: los 12 meses en pequeño. Tocar un mes lo abre.
///
/// Con [continua] se puede seguir bajando o subiendo por los años (iPhone).
class VistaAnio extends ConsumerStatefulWidget {
  const VistaAnio({super.key, required this.anio, required this.onMes, this.continua = false});

  final int anio;
  final ValueChanged<Fecha> onMes;
  final bool continua;

  @override
  ConsumerState<VistaAnio> createState() => _VistaAnioState();
}

class _VistaAnioState extends ConsumerState<VistaAnio> {
  final _centro = UniqueKey();

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final eventos = ref.watch(eventosProvider).value ?? const <Event>[];
    final recs = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final colorLista = {for (final l in listas) l.id: colorElegible(l.color)};

    Widget anio(int a) {
      final conAlgo = coloresPorDia(eventos, recs, colorLista, p.acento, Fecha(a, 1, 1), Fecha(a, 12, 31)).keys.toSet();
      return _Anio(key: ValueKey('anio-$a'), anio: a, conAlgo: conAlgo, onMes: widget.onMes, conTitulo: widget.continua);
    }

    if (!widget.continua) {
      return ListView(padding: const EdgeInsets.all(Esp.x4), children: [anio(widget.anio)]);
    }
    return CustomScrollView(center: _centro, slivers: [
      SliverList.builder(itemCount: 30, itemBuilder: (_, i) => anio(widget.anio - 1 - i)),
      SliverToBoxAdapter(key: _centro, child: anio(widget.anio)),
      SliverList.builder(itemCount: 30, itemBuilder: (_, i) => anio(widget.anio + 1 + i)),
    ]);
  }
}

class _Anio extends StatelessWidget {
  const _Anio({super.key, required this.anio, required this.conAlgo, required this.onMes, required this.conTitulo});

  final int anio;
  final Set<Fecha> conAlgo;
  final ValueChanged<Fecha> onMes;
  final bool conTitulo;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final hoy = Tiempo.hoy();
    return LayoutBuilder(builder: (context, c) {
      final columnas = c.maxWidth >= 900 ? 4 : 3;
      final meses = [for (var m = 1; m <= 12; m++) Fecha(anio, m, 1)];
      return Padding(
        padding: const EdgeInsets.fromLTRB(Esp.x4, Esp.x2, Esp.x4, Esp.x4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (conTitulo) ...[
            Text('$anio',
                style: Tipo.titulo.copyWith(
                    fontSize: 30, color: anio == hoy.anio ? p.acento : p.texto, fontWeight: FontWeight.w700)),
            Divider(color: p.linea, height: Esp.x4),
          ],
          for (var f = 0; f < 12 / columnas; f++)
            Padding(
              padding: const EdgeInsets.only(bottom: Esp.x4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var k = 0; k < columnas; k++) ...[
                  if (k > 0) const SizedBox(width: Esp.x3),
                  Expanded(
                    child: _MesMini(
                      mes: meses[f * columnas + k],
                      hoy: hoy,
                      conAlgo: conAlgo,
                      onTap: () => onMes(meses[f * columnas + k]),
                    ),
                  ),
                ],
              ]),
            ),
        ]),
      );
    });
  }
}

class _MesMini extends StatelessWidget {
  const _MesMini({required this.mes, required this.hoy, required this.conAlgo, required this.onTap});

  final Fecha mes;
  final Fecha hoy;
  final Set<Fecha> conAlgo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final esEste = mes.anio == hoy.anio && mes.mes == hoy.mes;
    final inicio = mes.lunes;
    final semanas = ((mes.diaSemana - 1 + mes.diasDelMes) / 7).ceil();
    return Semantics(
      button: true,
      label: mesAnio(mes),
      child: InkWell(
        key: ValueKey('mes-mini-${mes.iso}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(radio),
        child: Padding(
          padding: const EdgeInsets.all(Esp.x1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              capitalizar(nombresMes[mes.mes - 1]),
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: Tipo.texto.copyWith(color: esEste ? p.acento : p.texto, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Esp.x1),
            for (var s = 0; s < semanas; s++)
              Row(children: [
                for (var d = 0; d < 7; d++)
                  Expanded(child: _numero(context, inicio.sumarDias(s * 7 + d))),
              ]),
          ]),
        ),
      ),
    );
  }

  Widget _numero(BuildContext context, Fecha f) {
    final p = Paleta.de(context);
    if (f.mes != mes.mes) return const SizedBox(height: 16);
    final esHoy = f == hoy;
    return SizedBox(
      height: 16,
      child: Center(
        child: Container(
          width: 15,
          height: 15,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: esHoy ? rojo : null, shape: BoxShape.circle),
          child: Text(
            '${f.dia}',
            style: TextStyle(
              fontFamily: fuente,
              package: paqueteFuente,
              fontSize: 8.5,
              height: 1,
              fontWeight: conAlgo.contains(f) || esHoy ? FontWeight.w700 : FontWeight.w400,
              color: esHoy ? Colors.white : (f.diaSemana >= 6 ? p.secundario : p.texto),
            ),
          ),
        ),
      ),
    );
  }
}
