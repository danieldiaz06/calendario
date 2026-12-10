import 'tiempo.dart';

/// Festivos (España + Comunidad de Madrid + Madrid capital) y días importantes, ya incluidos
/// en el calendario como dos calendarios fijos que se pueden ocultar (como «Festivos» en Apple).
/// La misma lista está en supabase/functions/asistente/festivos.ts: si cambias una, cambia la otra.

const idFestivos = '__festivos';
const idDiasImportantes = '__importantes';

/// Color de cada calendario fijo: dos grises propios (pizarra y piedra) que no se pueden elegir,
/// para no confundirlos con los calendarios del usuario. Ver colorElegible en packages/diseno.
const colorFestivos = 100;
const colorDiasImportantes = 101;

class DiaEspecial {
  const DiaEspecial(this.fecha, this.nombre, {this.festivo = true});
  final Fecha fecha;
  final String nombre;

  /// true = festivo (no laborable); false = día importante.
  final bool festivo;

  String get calendario => festivo ? idFestivos : idDiasImportantes;
}

/// Domingo de Pascua (algoritmo anónimo gregoriano).
Fecha domingoDePascua(int anio) {
  final a = anio % 19, b = anio ~/ 100, c = anio % 100;
  final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final mes = (h + l - 7 * m + 114) ~/ 31;
  final dia = ((h + l - 7 * m + 114) % 31) + 1;
  return Fecha(anio, mes, dia);
}

/// Último [diaSemana] (1 = lunes … 7 = domingo) del mes.
Fecha _ultimo(int anio, int mes, int diaSemana) {
  var f = Fecha(anio, mes + 1, 1).sumarDias(-1);
  while (f.diaSemana != diaSemana) {
    f = f.sumarDias(-1);
  }
  return f;
}

/// [n]-ésimo [diaSemana] del mes (n = 1 es el primero).
Fecha _enesimo(int anio, int mes, int diaSemana, int n) {
  var f = Fecha(anio, mes, 1);
  while (f.diaSemana != diaSemana) {
    f = f.sumarDias(1);
  }
  return f.sumarDias(7 * (n - 1));
}

/// Calendarios laborales oficiales publicados (BOE y BOCM). Para otros años se usan las reglas fijas.
const _oficiales = <int, List<(int, int, String)>>{
  2026: [
    (1, 1, 'Año Nuevo'),
    (1, 6, 'Epifanía del Señor (Reyes)'),
    (4, 2, 'Jueves Santo'),
    (4, 3, 'Viernes Santo'),
    (5, 1, 'Fiesta del Trabajo'),
    (5, 2, 'Fiesta de la Comunidad de Madrid'),
    (5, 15, 'San Isidro (Madrid capital)'),
    (8, 15, 'Asunción de la Virgen'),
    (10, 12, 'Fiesta Nacional de España'),
    (11, 1, 'Todos los Santos'),
    (11, 2, 'Lunes siguiente a Todos los Santos'),
    (11, 9, 'La Almudena (Madrid capital)'),
    (12, 6, 'Día de la Constitución'),
    (12, 7, 'Lunes siguiente al Día de la Constitución'),
    (12, 8, 'Inmaculada Concepción'),
    (12, 25, 'Navidad'),
  ],
  2027: [
    (1, 1, 'Año Nuevo'),
    (1, 6, 'Epifanía del Señor (Reyes)'),
    (3, 19, 'San José'),
    (3, 25, 'Jueves Santo'),
    (3, 26, 'Viernes Santo'),
    (5, 1, 'Fiesta del Trabajo'),
    (5, 15, 'San Isidro (Madrid capital)'),
    (8, 15, 'Asunción de la Virgen'),
    (8, 16, 'Lunes siguiente a la Asunción'),
    (10, 12, 'Fiesta Nacional de España'),
    (11, 1, 'Todos los Santos'),
    (11, 9, 'La Almudena (Madrid capital)'),
    (12, 6, 'Día de la Constitución'),
    (12, 8, 'Inmaculada Concepción'),
    (12, 25, 'Navidad'),
  ],
};

List<DiaEspecial> festivosDe(int anio) {
  final oficial = _oficiales[anio];
  if (oficial != null) return [for (final (m, d, n) in oficial) DiaEspecial(Fecha(anio, m, d), n)];
  final pascua = domingoDePascua(anio);
  return [
    DiaEspecial(Fecha(anio, 1, 1), 'Año Nuevo'),
    DiaEspecial(Fecha(anio, 1, 6), 'Epifanía del Señor (Reyes)'),
    DiaEspecial(pascua.sumarDias(-3), 'Jueves Santo'),
    DiaEspecial(pascua.sumarDias(-2), 'Viernes Santo'),
    DiaEspecial(Fecha(anio, 5, 1), 'Fiesta del Trabajo'),
    DiaEspecial(Fecha(anio, 5, 2), 'Fiesta de la Comunidad de Madrid'),
    DiaEspecial(Fecha(anio, 5, 15), 'San Isidro (Madrid capital)'),
    DiaEspecial(Fecha(anio, 8, 15), 'Asunción de la Virgen'),
    DiaEspecial(Fecha(anio, 10, 12), 'Fiesta Nacional de España'),
    DiaEspecial(Fecha(anio, 11, 1), 'Todos los Santos'),
    DiaEspecial(Fecha(anio, 11, 9), 'La Almudena (Madrid capital)'),
    DiaEspecial(Fecha(anio, 12, 6), 'Día de la Constitución'),
    DiaEspecial(Fecha(anio, 12, 8), 'Inmaculada Concepción'),
    DiaEspecial(Fecha(anio, 12, 25), 'Navidad'),
  ];
}

List<DiaEspecial> diasImportantesDe(int anio) {
  final pascua = domingoDePascua(anio);
  final accionDeGracias = _enesimo(anio, 11, 4, 4);
  return [
    DiaEspecial(Fecha(anio, 1, 5), 'Noche de Reyes', festivo: false),
    DiaEspecial(Fecha(anio, 2, 14), 'San Valentín', festivo: false),
    DiaEspecial(pascua.sumarDias(-47), 'Carnaval', festivo: false),
    DiaEspecial(Fecha(anio, 3, 8), 'Día de la Mujer', festivo: false),
    DiaEspecial(Fecha(anio, 3, 19), 'Día del Padre', festivo: false),
    DiaEspecial(_ultimo(anio, 3, 7), 'Cambio de hora: se adelanta 1 hora', festivo: false),
    DiaEspecial(pascua.sumarDias(-7), 'Domingo de Ramos', festivo: false),
    DiaEspecial(pascua, 'Domingo de Pascua', festivo: false),
    DiaEspecial(Fecha(anio, 4, 23), 'Día del Libro', festivo: false),
    DiaEspecial(_enesimo(anio, 5, 7, 1), 'Día de la Madre', festivo: false),
    DiaEspecial(_ultimo(anio, 10, 7), 'Cambio de hora: se retrasa 1 hora', festivo: false),
    DiaEspecial(Fecha(anio, 10, 31), 'Halloween', festivo: false),
    DiaEspecial(accionDeGracias.sumarDias(1), 'Black Friday', festivo: false),
    DiaEspecial(Fecha(anio, 12, 24), 'Nochebuena', festivo: false),
    DiaEspecial(Fecha(anio, 12, 28), 'Día de los Inocentes', festivo: false),
    DiaEspecial(Fecha(anio, 12, 31), 'Nochevieja', festivo: false),
  ];
}

/// Festivos y días importantes entre [desde] y [hasta] (inclusive), por orden de fecha.
List<DiaEspecial> diasEspeciales(Fecha desde, Fecha hasta) => [
      for (var a = desde.anio; a <= hasta.anio; a++) ...[...festivosDe(a), ...diasImportantesDe(a)],
    ].where((d) => d.fecha >= desde && d.fecha <= hasta).toList()
      ..sort((x, y) => x.fecha.compareTo(y.fecha));
