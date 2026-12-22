import 'package:intl/intl.dart';

/// America/Guayaquil es UTC-5 todo el año (sin horario de verano), así que la app
/// calcula igual aunque el teléfono tenga otra zona horaria.
const _offset = Duration(hours: 5);

/// Hora de pared en Guayaquil.
DateTime wall(DateTime instant) => instant.toUtc().subtract(_offset);
DateTime fromWall(int y, [int m = 1, int d = 1, int h = 0]) => DateTime.utc(y, m, d, h).add(_offset);
DateTime today() {
  final n = wall(DateTime.now());
  return DateTime(n.year, n.month, n.day);
}

/// Instante a guardar para un día elegido en el calendario.
DateTime instantFor(DateTime day) =>
    day == today() ? DateTime.now().toUtc() : fromWall(day.year, day.month, day.day, 12);

String fmtDate(DateTime instant) => DateFormat('dd/MM/yyyy').format(wall(instant));
String fmtDateTime(DateTime instant) => DateFormat('dd/MM/yyyy HH:mm').format(wall(instant));
String fmtDay(DateTime day) => DateFormat('dd/MM/yyyy').format(day);

enum Period {
  today('Hoy'),
  week('Esta semana'),
  month('Este mes'),
  previousMonth('Mes anterior'),
  last3('Últimos 3 meses'),
  year('Este año'),
  custom('Personalizado');

  const Period(this.label);
  final String label;
}

/// Rango [from, to) en UTC.
class DateSpan {
  const DateSpan(this.from, this.to);
  final DateTime from, to;

  static DateSpan of(Period p, {required DateTime now, DateTime? start, DateTime? end}) {
    final t = wall(now);
    final y = t.year, m = t.month, d = t.day;
    final tomorrow = fromWall(y, m, d + 1);
    switch (p) {
      case Period.today:
        return DateSpan(fromWall(y, m, d), tomorrow);
      case Period.week:
        return DateSpan(fromWall(y, m, d - (t.weekday - 1)), tomorrow);
      case Period.month:
        return DateSpan(fromWall(y, m, 1), tomorrow);
      case Period.previousMonth:
        return DateSpan(fromWall(y, m - 1, 1), fromWall(y, m, 1));
      case Period.last3:
        return DateSpan(fromWall(y, m - 2, 1), tomorrow);
      case Period.year:
        return DateSpan(fromWall(y), tomorrow);
      case Period.custom:
        final a = start ?? DateTime(y, m, d);
        final b = end ?? a;
        return DateSpan(fromWall(a.year, a.month, a.day), fromWall(b.year, b.month, b.day + 1));
    }
  }

  String get label {
    final last = to.subtract(const Duration(seconds: 1));
    return fmtDate(from) == fmtDate(last) ? fmtDate(from) : '${fmtDate(from)} - ${fmtDate(last)}';
  }

  @override
  String toString() => '${from.toIso8601String()}_${to.toIso8601String()}';
}
