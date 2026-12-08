import 'tiempo.dart';

enum TipoRepeticion { ninguna, diaria, semanal, mensual, anual }

/// Cómo se repite un evento o recordatorio. Se guarda como texto en `repeat`:
/// 'none', 'daily', 'weekly', 'monthly', 'yearly' o 'weekly:1,3' (lunes y miércoles; 1 = lunes … 7 = domingo).
class Repeticion {
  const Repeticion._(this.tipo, [this.dias = const []]);

  final TipoRepeticion tipo;

  /// Días de la semana (1 = lunes … 7 = domingo), ordenados. Solo en semanal; vacío = el mismo día que el inicio.
  final List<int> dias;

  static const ninguna = Repeticion._(TipoRepeticion.ninguna);
  static const diaria = Repeticion._(TipoRepeticion.diaria);
  static const semanal = Repeticion._(TipoRepeticion.semanal);
  static const mensual = Repeticion._(TipoRepeticion.mensual);
  static const anual = Repeticion._(TipoRepeticion.anual);

  /// Las opciones simples (para los desplegables).
  static const values = [ninguna, diaria, semanal, mensual, anual];

  /// Semanal en varios días concretos. Con un solo día o ninguno equivale a [semanal] anclado a ese día.
  factory Repeticion.enDias(Iterable<int> dias) {
    final l = {...dias.where((d) => d >= 1 && d <= 7)}.toList()..sort();
    return l.length <= 1 ? semanal : Repeticion._(TipoRepeticion.semanal, List.unmodifiable(l));
  }

  bool get porDias => dias.isNotEmpty;

  String get codigo => switch (tipo) {
        TipoRepeticion.ninguna => 'none',
        TipoRepeticion.diaria => 'daily',
        TipoRepeticion.semanal => dias.isEmpty ? 'weekly' : 'weekly:${dias.join(',')}',
        TipoRepeticion.mensual => 'monthly',
        TipoRepeticion.anual => 'yearly',
      };

  String get texto {
    switch (tipo) {
      case TipoRepeticion.ninguna:
        return 'No se repite';
      case TipoRepeticion.diaria:
        return 'Cada día';
      case TipoRepeticion.mensual:
        return 'Cada mes';
      case TipoRepeticion.anual:
        return 'Cada año';
      case TipoRepeticion.semanal:
        if (dias.isEmpty) return 'Cada semana';
        if (_igual(dias, const [1, 2, 3, 4, 5])) return 'Entre semana';
        if (_igual(dias, const [6, 7])) return 'Fines de semana';
        final n = [for (final d in dias) nombresDia[d - 1]];
        return 'Cada ${n.length == 1 ? n.first : '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}'}';
    }
  }

  static bool _igual(List<int> a, List<int> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  static Repeticion de(String? codigo) {
    switch (codigo) {
      case 'daily':
        return diaria;
      case 'weekly':
        return semanal;
      case 'monthly':
        return mensual;
      case 'yearly':
        return anual;
    }
    if (codigo != null && codigo.startsWith('weekly:')) {
      return Repeticion.enDias(codigo.substring(7).split(',').map((x) => int.tryParse(x.trim()) ?? 0));
    }
    return ninguna;
  }

  @override
  bool operator ==(Object other) => other is Repeticion && other.codigo == codigo;

  @override
  int get hashCode => codigo.hashCode;

  @override
  String toString() => codigo;
}

/// Fecha de la ocurrencia número [n] (0 = la original) a partir de [ancla].
/// En mensual se conserva el día del ancla y se ajusta al último día si no existe (31 -> 30, 28/29).
/// En anual, el 29 de febrero pasa al 28 los años no bisiestos.
Fecha ocurrencia(Fecha ancla, Repeticion r, int n) {
  if (r.porDias) {
    var f = ancla;
    var i = r.dias.contains(ancla.diaSemana) ? 0 : -1;
    while (i < n) {
      f = _siguienteDiaDe(f, r.dias);
      i++;
    }
    return f;
  }
  switch (r.tipo) {
    case TipoRepeticion.ninguna:
      return ancla;
    case TipoRepeticion.diaria:
      return ancla.sumarDias(n);
    case TipoRepeticion.semanal:
      return ancla.sumarDias(7 * n);
    case TipoRepeticion.mensual:
      return ancla.sumarMeses(n, diaDeseado: ancla.dia);
    case TipoRepeticion.anual:
      return ancla.sumarMeses(12 * n, diaDeseado: ancla.dia);
  }
}

/// Primer día posterior a [f] cuyo día de la semana está en [dias].
Fecha _siguienteDiaDe(Fecha f, List<int> dias) {
  var x = f.sumarDias(1);
  while (!dias.contains(x.diaSemana)) {
    x = x.sumarDias(1);
  }
  return x;
}

/// Siguiente fecha estrictamente posterior a [actual] (y a [despuesDe] si se da),
/// respetando el día original del ancla en la repetición mensual y anual.
Fecha? siguiente(Fecha ancla, Repeticion r, Fecha actual, {Fecha? despuesDe}) {
  if (r.tipo == TipoRepeticion.ninguna) return null;
  final limite = (despuesDe != null && despuesDe > actual) ? despuesDe : actual;
  if (r.porDias) return _siguienteDiaDe(limite < ancla ? ancla.sumarDias(-1) : limite, r.dias);
  var n = _indiceAproximado(ancla, r, limite);
  if (n < 0) n = 0;
  while (ocurrencia(ancla, r, n) <= limite) {
    n++;
  }
  return ocurrencia(ancla, r, n);
}

int _indiceAproximado(Fecha ancla, Repeticion r, Fecha f) {
  switch (r.tipo) {
    case TipoRepeticion.ninguna:
      return 0;
    case TipoRepeticion.diaria:
      return ancla.diasHasta(f) - 1;
    case TipoRepeticion.semanal:
      return ancla.diasHasta(f) ~/ 7 - 1;
    case TipoRepeticion.mensual:
      return (f.anio - ancla.anio) * 12 + (f.mes - ancla.mes) - 1;
    case TipoRepeticion.anual:
      return f.anio - ancla.anio - 1;
  }
}

/// Fechas de inicio de las ocurrencias que solapan [desde, hasta] (inclusive),
/// para un evento que dura [duracionDias] días (0 = un solo día).
/// [limite]: último día en que puede empezar una repetición. [excluidas]: días quitados de la serie.
List<Fecha> ocurrenciasEnRango(Fecha ancla, Repeticion r, Fecha desde, Fecha hasta,
    {int duracionDias = 0, Fecha? limite, Set<String> excluidas = const {}}) {
  final res = <Fecha>[];
  if (limite != null && limite < hasta) hasta = limite;
  bool vale(Fecha f) => f.sumarDias(duracionDias) >= desde && !excluidas.contains(f.iso);
  if (r.tipo == TipoRepeticion.ninguna) {
    if (ancla <= hasta && vale(ancla)) res.add(ancla);
    return res;
  }
  if (r.porDias) {
    var f = desde.sumarDias(-duracionDias);
    if (f < ancla) f = ancla;
    for (; f <= hasta; f = f.sumarDias(1)) {
      if (r.dias.contains(f.diaSemana) && vale(f)) res.add(f);
    }
    return res;
  }
  var n = _indiceAproximado(ancla, r, desde.sumarDias(-duracionDias)) - 1;
  if (n < 0) n = 0;
  while (true) {
    final f = ocurrencia(ancla, r, n);
    if (f > hasta) break;
    if (vale(f)) res.add(f);
    n++;
    if (n > 100000) break;
  }
  return res;
}

/// Días excluidos de una serie, guardados como 'yyyy-MM-dd' separados por comas.
Set<String> excluidasDe(String? texto) =>
    {for (final x in (texto ?? '').split(',')) if (x.trim().isNotEmpty) x.trim()};
