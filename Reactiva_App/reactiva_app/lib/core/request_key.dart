import 'dart:convert';
import 'dart:math';

String uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Reintentar el mismo contenido reutiliza el identificador, y el servidor no duplica.
class RequestKey {
  String? _signature;
  String _id = uuidV4();

  String forPayload(Object payload) {
    final s = jsonEncode(payload);
    if (_signature != null && _signature != s) _id = uuidV4();
    _signature = s;
    return _id;
  }

  void reset() {
    _signature = null;
    _id = uuidV4();
  }
}
