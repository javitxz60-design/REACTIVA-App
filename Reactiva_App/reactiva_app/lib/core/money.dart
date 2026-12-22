import 'package:intl/intl.dart';

/// El dinero se maneja en centavos (int) para evitar errores de coma flotante.
class Money {
  static final _f = NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 2);

  static int fromDb(dynamic v) {
    if (v == null) return 0;
    final n = v is num ? v : num.parse(v.toString());
    return (n * 100).round();
  }

  static double toDb(int cents) => cents / 100;
  static String format(int cents) => _f.format(cents / 100);
  static String plain(int cents) => (cents / 100).toStringAsFixed(2);

  /// Acepta "12", "12.5" o "12,50". Devuelve null si no es válido o es negativo.
  static int? parse(String input) {
    final s = input.trim().replaceAll(',', '.');
    final m = RegExp(r'^(\d{0,9})(?:\.(\d{0,2}))?$').firstMatch(s);
    if (m == null || s.isEmpty || s == '.') return null;
    final whole = int.parse(m.group(1)!.isEmpty ? '0' : m.group(1)!);
    final dec = int.parse((m.group(2) ?? '').padRight(2, '0'));
    return whole * 100 + dec;
  }
}
