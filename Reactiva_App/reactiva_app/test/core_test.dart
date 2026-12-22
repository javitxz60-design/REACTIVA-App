import 'package:flutter_test/flutter_test.dart';
import 'package:reactiva_app/core/dates.dart';
import 'package:reactiva_app/core/money.dart';
import 'package:reactiva_app/core/request_key.dart';
import 'package:reactiva_app/models/models.dart';

LedgerEntry entry(String kind, {int service = 0, int sales = 0, int cogs = 0, int expense = 0}) => LedgerEntry(
    id: 'x', occurredAt: DateTime.utc(2026), kind: kind, sourceId: 's', description: '', category: '',
    paymentMethod: '', amount: 0, serviceIncome: service, salesIncome: sales, cogs: cogs, expense: expense);

void main() {
  test('dinero sin errores decimales', () {
    expect(Money.parse('0,10')! + Money.parse('0.20')!, 30);
    expect(Money.fromDb(19.99), 1999);
    expect(Money.parse('-1'), isNull);
    expect(Money.parse('1.234'), isNull);
  });

  test('ganancia neta = ingresos - costos - gastos', () {
    final t = Totals([
      entry('service', service: 2000),
      entry('sale', sales: 3000, cogs: 1200),
      entry('expense', expense: 500),
      entry('purchase'),
    ]);
    expect(t.net, 3300);
    expect(t.productProfit, 1800);
  });

  test('los períodos usan la hora de Guayaquil', () {
    // 01/01/2027 02:00 UTC todavía es 31/12/2026 en Ecuador
    final s = DateSpan.of(Period.month, now: DateTime.utc(2027, 1, 1, 2));
    expect(s.from, DateTime.utc(2026, 12, 1, 5));
    expect(s.to, DateTime.utc(2027, 1, 1, 5));
  });

  test('reintentar no cambia el identificador', () {
    final k = RequestKey();
    final a = k.forPayload({'v': 1});
    expect(k.forPayload({'v': 1}), a);
    expect(k.forPayload({'v': 2}), isNot(a));
  });
}
