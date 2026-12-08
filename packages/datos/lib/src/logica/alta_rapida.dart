import 'repeticion.dart';
import 'tiempo.dart';

/// Resultado de interpretar una frase como "comprar pan mañana 18:00".
class AltaRapida {
  const AltaRapida({
    required this.titulo,
    this.fecha,
    this.hora,
    this.minuto,
    this.repeticion = Repeticion.ninguna,
    this.prioridad = 0,
  });

  final String titulo;
  final Fecha? fecha;
  final int? hora;
  final int? minuto;
  final Repeticion repeticion;
  final int prioridad;

  bool get tieneHora => hora != null;

  /// Instante UTC si tiene hora.
  DateTime? get instante => (fecha != null && hora != null) ? fecha!.aLas(hora!, minuto ?? 0) : null;

  @override
  String toString() => 'AltaRapida($titulo, $fecha, $hora:$minuto, $repeticion, !$prioridad)';
}

const _dias = {
  'lunes': 1, 'martes': 2, 'miercoles': 3, 'miércoles': 3, 'jueves': 4,
  'viernes': 5, 'sabado': 6, 'sábado': 6, 'domingo': 7,
};

const _meses = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6, 'julio': 7,
  'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10, 'noviembre': 11, 'diciembre': 12,
};

/// Interpreta español natural. [hoy] permite fijar el día en tests.
AltaRapida interpretarAltaRapida(String texto, {Fecha? hoy}) {
  final base = hoy ?? Tiempo.hoy();
  var t = ' ${texto.trim()} ';
  Fecha? fecha;
  int? hora;
  int? minuto;
  var rep = Repeticion.ninguna;
  var prioridad = 0;

  String quitar(Match m) => '${t.substring(0, m.start)} ${t.substring(m.end)}';

  // Prioridad: !, !!, !!!
  final mp = RegExp(r'\s(!{1,3})(?=\s)').firstMatch(t);
  if (mp != null) {
    prioridad = mp.group(1)!.length;
    t = quitar(mp);
  }

  // Repetición.
  final reps = <RegExp, Repeticion>{
    RegExp(r'\s(cada\s+d[ií]a|todos\s+los\s+d[ií]as|diariamente|diario)(?=\s)', caseSensitive: false):
        Repeticion.diaria,
    RegExp(r'\s(cada\s+semana|todas\s+las\s+semanas|semanalmente|semanal)(?=\s)', caseSensitive: false):
        Repeticion.semanal,
    RegExp(r'\s(cada\s+mes|todos\s+los\s+meses|mensualmente|mensual)(?=\s)', caseSensitive: false):
        Repeticion.mensual,
    RegExp(r'\s(cada\s+año|todos\s+los\s+años|anualmente|anual)(?=\s)', caseSensitive: false):
        Repeticion.anual,
  };
  for (final e in reps.entries) {
    final m = e.key.firstMatch(t);
    if (m != null) {
      rep = e.value;
      t = quitar(m);
      break;
    }
  }
  // "cada lunes" -> semanal ese día; "cada lunes y miércoles" -> esos días.
  const dia = r'(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)';
  final mCada = RegExp(r'\scada\s+(' + dia + r'(?:\s*(?:,|y)\s*' + dia + r')*)(?=\s)', caseSensitive: false).firstMatch(t);
  if (mCada != null) {
    final dias = [
      for (final m in RegExp(dia, caseSensitive: false).allMatches(mCada.group(1)!))
        _dias[m.group(0)!.toLowerCase()]!,
    ];
    rep = Repeticion.enDias(dias);
    final primero = [for (final d in dias) _proximoDia(base, d, incluirHoy: true)]..sort();
    fecha = primero.first;
    t = quitar(mCada);
  }

  // Hora: "18:00", "a las 18", "a las 6 de la tarde", "18h", "9.30", "a las 9:15".
  final mh = RegExp(
    r'\s(?:a\s+las?\s+)?(\d{1,2})(?:[:.](\d{2}))?\s*(h\b|horas?\b)?\s*(de\s+la\s+(mañana|tarde|noche)|am|pm)?(?=\s)',
    caseSensitive: false,
  ).allMatches(t).where((m) {
    final conPrefijo = m.group(0)!.toLowerCase().contains('a la');
    return m.group(2) != null || m.group(3) != null || conPrefijo || m.group(4) != null;
  }).firstOrNull;
  if (mh != null) {
    var h = int.parse(mh.group(1)!);
    final mi = mh.group(2) == null ? 0 : int.parse(mh.group(2)!);
    final franja = (mh.group(5) ?? mh.group(4) ?? '').toLowerCase();
    if ((franja == 'tarde' || franja == 'noche' || franja == 'pm') && h < 12) h += 12;
    if ((franja == 'mañana' || franja == 'am') && h == 12) h = 0;
    if (h <= 23 && mi <= 59) {
      hora = h;
      minuto = mi;
      t = quitar(mh);
    }
  }

  // Fecha relativa.
  final relativas = <RegExp, int>{
    RegExp(r'\spasado\s+mañana(?=\s)', caseSensitive: false): 2,
    RegExp(r'\smañana(?=\s)', caseSensitive: false): 1,
    RegExp(r'\shoy(?=\s)', caseSensitive: false): 0,
  };
  if (fecha == null) {
    for (final e in relativas.entries) {
      final m = e.key.firstMatch(t);
      if (m != null) {
        fecha = base.sumarDias(e.value);
        t = quitar(m);
        break;
      }
    }
  }

  // "en 3 días", "dentro de 2 semanas".
  if (fecha == null) {
    final m = RegExp(r'\s(?:en|dentro\s+de)\s+(\d+)\s+(d[ií]as?|semanas?)(?=\s)', caseSensitive: false)
        .firstMatch(t);
    if (m != null) {
      final n = int.parse(m.group(1)!);
      fecha = base.sumarDias(m.group(2)!.toLowerCase().startsWith('s') ? n * 7 : n);
      t = quitar(m);
    }
  }

  // "el lunes", "lunes", "el próximo viernes".
  if (fecha == null) {
    final m = RegExp(
      r'\s(?:el\s+)?(?:pr[oó]ximo\s+)?(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?=\s)',
      caseSensitive: false,
    ).firstMatch(t);
    if (m != null) {
      fecha = _proximoDia(base, _dias[m.group(1)!.toLowerCase()]!, incluirHoy: false);
      t = quitar(m);
    }
  }

  // "el 24 de diciembre", "24 dic".
  if (fecha == null) {
    final m = RegExp(r'\s(?:el\s+)?(\d{1,2})\s+(?:de\s+)?([a-záéíóú]+)(?:\s+(?:de\s+)?(\d{4}))?(?=\s)',
            caseSensitive: false)
        .allMatches(t)
        .where((m) => _mes(m.group(2)!) != null)
        .firstOrNull;
    if (m != null) {
      final d = int.parse(m.group(1)!);
      final mes = _mes(m.group(2)!)!;
      final anio = m.group(3) != null ? int.parse(m.group(3)!) : null;
      final f = _fechaValida(anio ?? base.anio, mes, d);
      if (f != null) {
        fecha = (anio == null && f < base) ? _fechaValida(base.anio + 1, mes, d) : f;
        t = quitar(m);
      }
    }
  }

  // "24/12", "24/12/2027", "24-12".
  if (fecha == null) {
    final m = RegExp(r'\s(?:el\s+)?(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?(?=\s)').firstMatch(t);
    if (m != null) {
      final d = int.parse(m.group(1)!);
      final mes = int.parse(m.group(2)!);
      var anio = m.group(3) == null ? null : int.parse(m.group(3)!);
      if (anio != null && anio < 100) anio += 2000;
      final f = _fechaValida(anio ?? base.anio, mes, d);
      if (f != null) {
        fecha = (anio == null && f < base) ? _fechaValida(base.anio + 1, mes, d) : f;
        t = quitar(m);
      }
    }
  }

  // Con hora pero sin fecha: hoy si aún no ha pasado, si no mañana.
  if (fecha == null && hora != null) {
    final ahora = Tiempo.aMadrid(Tiempo.ahoraUtc());
    final hoyReal = Fecha(ahora.year, ahora.month, ahora.day);
    final yaPaso = base == hoyReal && (hora * 60 + (minuto ?? 0)) <= ahora.hour * 60 + ahora.minute;
    fecha = yaPaso ? base.sumarDias(1) : base;
  }
  // Con repetición pero sin fecha: empieza hoy.
  if (fecha == null && rep != Repeticion.ninguna) fecha = base;

  var titulo = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  titulo = titulo.replaceAll(RegExp(r'\s+(el|a|para|de|las?)$', caseSensitive: false), '').trim();
  if (titulo.isEmpty) titulo = texto.trim();
  return AltaRapida(
    titulo: titulo,
    fecha: fecha,
    hora: hora,
    minuto: hora == null ? null : minuto,
    repeticion: rep,
    prioridad: prioridad,
  );
}

int? _mes(String s) {
  final l = s.toLowerCase();
  if (_meses.containsKey(l)) return _meses[l];
  if (l.length >= 3) {
    for (final e in _meses.entries) {
      if (e.key.startsWith(l)) return e.value;
    }
  }
  return null;
}

Fecha? _fechaValida(int a, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return null;
  final f = Fecha(a, m, 1);
  if (d > f.diasDelMes) return null;
  return Fecha(a, m, d);
}

Fecha _proximoDia(Fecha base, int diaSemana, {required bool incluirHoy}) {
  var delta = (diaSemana - base.diaSemana) % 7;
  if (delta == 0 && !incluirHoy) delta = 7;
  return base.sumarDias(delta);
}
