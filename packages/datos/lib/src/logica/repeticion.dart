import 'tiempo.dart';

enum Repeticion {
  ninguna('none', 'No se repite'),
  diaria('daily', 'Cada día'),
  semanal('weekly', 'Cada semana'),
  mensual('monthly', 'Cada mes');

  const Repeticion(this.codigo, this.texto);
  final String codigo;
  final String texto;

  static Repeticion de(String? codigo) =>
      values.firstWhere((r) => r.codigo == codigo, orElse: () => Repeticion.ninguna);
}

/// Fecha de la ocurrencia número [n] (0 = la original) a partir de [ancla].
/// En mensual se conserva el día del ancla y se ajusta al último día si no existe (31 -> 30, 28/29).
Fecha ocurrencia(Fecha ancla, Repeticion r, int n) {
  switch (r) {
    case Repeticion.ninguna:
      return ancla;
    case Repeticion.diaria:
      return ancla.sumarDias(n);
    case Repeticion.semanal:
      return ancla.sumarDias(7 * n);
    case Repeticion.mensual:
      return ancla.sumarMeses(n, diaDeseado: ancla.dia);
  }
}

/// Siguiente fecha estrictamente posterior a [actual] (y a [despuesDe] si se da),
/// respetando el día original del ancla en la repetición mensual.
Fecha? siguiente(Fecha ancla, Repeticion r, Fecha actual, {Fecha? despuesDe}) {
  if (r == Repeticion.ninguna) return null;
  final limite = (despuesDe != null && despuesDe > actual) ? despuesDe : actual;
  var n = _indiceAproximado(ancla, r, limite);
  if (n < 0) n = 0;
  while (ocurrencia(ancla, r, n) <= limite) {
    n++;
  }
  return ocurrencia(ancla, r, n);
}

int _indiceAproximado(Fecha ancla, Repeticion r, Fecha f) {
  switch (r) {
    case Repeticion.ninguna:
      return 0;
    case Repeticion.diaria:
      return ancla.diasHasta(f) - 1;
    case Repeticion.semanal:
      return ancla.diasHasta(f) ~/ 7 - 1;
    case Repeticion.mensual:
      return (f.anio - ancla.anio) * 12 + (f.mes - ancla.mes) - 1;
  }
}

/// Fechas de inicio de las ocurrencias que solapan [desde, hasta] (inclusive),
/// para un evento que dura [duracionDias] días (0 = un solo día).
List<Fecha> ocurrenciasEnRango(Fecha ancla, Repeticion r, Fecha desde, Fecha hasta, {int duracionDias = 0}) {
  final res = <Fecha>[];
  if (r == Repeticion.ninguna) {
    if (ancla <= hasta && ancla.sumarDias(duracionDias) >= desde) res.add(ancla);
    return res;
  }
  var n = _indiceAproximado(ancla, r, desde.sumarDias(-duracionDias)) - 1;
  if (n < 0) n = 0;
  while (true) {
    final f = ocurrencia(ancla, r, n);
    if (f > hasta) break;
    if (f.sumarDias(duracionDias) >= desde) res.add(f);
    n++;
    if (n > 100000) break;
  }
  return res;
}
