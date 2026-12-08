import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Todas las horas se guardan en UTC y se muestran en Europe/Madrid.
abstract final class Tiempo {
  static tz.Location? _madrid;

  static void iniciar() {
    if (_madrid != null) return;
    tzdata.initializeTimeZones();
    _madrid = tz.getLocation('Europe/Madrid');
    tz.setLocalLocation(_madrid!);
  }

  static tz.Location get madrid {
    iniciar();
    return _madrid!;
  }

  /// Reloj inyectable para tests.
  static DateTime Function() reloj = DateTime.now;

  static DateTime ahoraUtc() => reloj().toUtc();

  /// Instante UTC -> hora de pared en Madrid.
  static tz.TZDateTime aMadrid(DateTime utc) => tz.TZDateTime.from(utc.toUtc(), madrid);

  /// Hora de pared en Madrid -> instante UTC.
  static DateTime desdeMadrid(int anio, int mes, int dia, [int hora = 0, int minuto = 0]) =>
      DateTime.fromMicrosecondsSinceEpoch(
          tz.TZDateTime(madrid, anio, mes, dia, hora, minuto).microsecondsSinceEpoch,
          isUtc: true);

  /// Fecha de hoy en Madrid.
  static Fecha hoy() => Fecha.deInstante(ahoraUtc());
}

/// Fecha sin hora (día civil). Se guarda como 'yyyy-MM-dd'.
class Fecha implements Comparable<Fecha> {
  Fecha(int anio, int mes, int dia) : _d = DateTime.utc(anio, mes, dia);
  Fecha._(this._d);

  final DateTime _d;

  int get anio => _d.year;
  int get mes => _d.month;
  int get dia => _d.day;

  /// 1 = lunes ... 7 = domingo.
  int get diaSemana => _d.weekday;

  factory Fecha.deInstante(DateTime instante) {
    final m = Tiempo.aMadrid(instante);
    return Fecha(m.year, m.month, m.day);
  }

  static Fecha? parse(String? s) {
    if (s == null || s.isEmpty) return null;
    final p = s.split('-');
    if (p.length != 3) return null;
    return Fecha(int.parse(p[0]), int.parse(p[1]), int.parse(p[2].substring(0, 2)));
  }

  String get iso =>
      '${anio.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}-${dia.toString().padLeft(2, '0')}';

  Fecha sumarDias(int n) => Fecha._(DateTime.utc(anio, mes, dia + n));

  /// Suma meses manteniendo el día; si no existe, el último día del mes.
  Fecha sumarMeses(int n, {int? diaDeseado}) {
    final total = anio * 12 + (mes - 1) + n;
    final a = total ~/ 12;
    final m = total % 12 + 1;
    final ultimo = DateTime.utc(a, m + 1, 0).day;
    final d = (diaDeseado ?? dia).clamp(1, ultimo);
    return Fecha(a, m, d);
  }

  int diasHasta(Fecha otra) => otra._d.difference(_d).inDays;

  /// Lunes de la semana de esta fecha.
  Fecha get lunes => sumarDias(-(diaSemana - 1));

  Fecha get inicioMes => Fecha(anio, mes, 1);

  int get diasDelMes => DateTime.utc(anio, mes + 1, 0).day;

  /// Instante UTC de las [hora]:[minuto] de este día en Madrid.
  DateTime aLas(int hora, int minuto) => Tiempo.desdeMadrid(anio, mes, dia, hora, minuto);

  /// Inicio del día (00:00 Madrid) en UTC.
  DateTime get inicioUtc => aLas(0, 0);

  bool operator <(Fecha o) => compareTo(o) < 0;
  bool operator <=(Fecha o) => compareTo(o) <= 0;
  bool operator >(Fecha o) => compareTo(o) > 0;
  bool operator >=(Fecha o) => compareTo(o) >= 0;

  @override
  int compareTo(Fecha other) => _d.compareTo(other._d);

  @override
  bool operator ==(Object other) => other is Fecha && other._d == _d;

  @override
  int get hashCode => _d.hashCode;

  @override
  String toString() => iso;
}

const nombresMes = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const nombresDia = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const iniciales = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

String dosDigitos(int n) => n.toString().padLeft(2, '0');

/// "18:05" en hora de Madrid.
String horaTexto(DateTime utc) {
  final m = Tiempo.aMadrid(utc);
  return '${dosDigitos(m.hour)}:${dosDigitos(m.minute)}';
}

/// "Hoy", "Mañana", "Ayer", "lun 8 dic" o "8 dic 2027".
String fechaCorta(Fecha f) {
  final hoy = Tiempo.hoy();
  final d = hoy.diasHasta(f);
  if (d == 0) return 'Hoy';
  if (d == 1) return 'Mañana';
  if (d == -1) return 'Ayer';
  final mes = nombresMes[f.mes - 1].substring(0, 3);
  if (f.anio != hoy.anio) return '${f.dia} $mes ${f.anio}';
  return '${nombresDia[f.diaSemana - 1].substring(0, 3)} ${f.dia} $mes';
}

String fechaLarga(Fecha f) => '${_cap(nombresDia[f.diaSemana - 1])}, ${f.dia} de ${nombresMes[f.mes - 1]} de ${f.anio}';

String mesAnio(Fecha f) => '${_cap(nombresMes[f.mes - 1])} ${f.anio}';

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
