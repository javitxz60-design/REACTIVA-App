import '../core/money.dart';

DateTime _date(dynamic v) => DateTime.parse(v as String).toUtc();

class Named {
  Named.fromMap(Map<String, dynamic> m)
      : id = m['id'] as String,
        name = m['name'] as String,
        active = m['active'] as bool;
  final String id, name;
  final bool active;
}

class ServiceItem extends Named {
  ServiceItem.fromMap(super.m)
      : price = Money.fromDb(m['default_price']),
        description = (m['description'] ?? '') as String,
        super.fromMap();
  final int price;
  final String description;
}

class Product extends Named {
  Product.fromMap(super.m)
      : categoryId = m['category_id'] as String?,
        description = (m['description'] ?? '') as String,
        cost = (m['cost'] as num).toDouble(),
        price = Money.fromDb(m['price']),
        stock = m['stock'] as int,
        minStock = m['min_stock'] as int,
        imagePath = m['image_path'] as String?,
        super.fromMap();
  final String? categoryId, imagePath;
  final String description;
  final double cost; // costo promedio, hasta 4 decimales
  final int price, stock, minStock;
  bool get lowStock => active && stock <= minStock;
}

/// Una línea del libro financiero.
class LedgerEntry {
  LedgerEntry({
    required this.id, required this.occurredAt, required this.kind, required this.sourceId,
    required this.description, required this.category, required this.paymentMethod,
    required this.amount, this.isReversal = false, this.serviceIncome = 0, this.salesIncome = 0,
    this.cogs = 0, this.expense = 0, this.cashFlow = 0, this.units = 0, this.operations = 0,
  });

  factory LedgerEntry.fromMap(Map<String, dynamic> m) => LedgerEntry(
        id: m['id'] as String,
        occurredAt: _date(m['occurred_at']),
        kind: m['kind'] as String,
        sourceId: m['source_id'] as String,
        description: m['description'] as String,
        category: m['category'] as String,
        paymentMethod: (m['payment_method'] ?? '') as String,
        amount: Money.fromDb(m['amount']),
        isReversal: m['is_reversal'] as bool,
        serviceIncome: Money.fromDb(m['service_income']),
        salesIncome: Money.fromDb(m['sales_income']),
        cogs: Money.fromDb(m['cogs']),
        expense: Money.fromDb(m['operating_expense']),
        cashFlow: Money.fromDb(m['cash_flow']),
        units: m['units'] as int,
        operations: m['operations'] as int,
      );

  final String id, kind, sourceId, description, category, paymentMethod;
  final DateTime occurredAt;
  final bool isReversal;
  final int amount, serviceIncome, salesIncome, cogs, expense, cashFlow, units, operations;

  String get kindLabel {
    const labels = {
      'service': 'Consulta', 'sale': 'Venta', 'expense': 'Gasto', 'purchase': 'Compra',
      'return': 'Devolución', 'adjustment': 'Ajuste',
    };
    return isReversal ? 'Anulación de ${labels[kind]!.toLowerCase()}' : labels[kind]!;
  }

  /// Efecto visual: positivo entra dinero, negativo sale, cero es neutro.
  int get signed => kind == 'adjustment' ? -expense : cashFlow;
}

class Totals {
  Totals(Iterable<LedgerEntry> rows) {
    for (final r in rows) {
      serviceIncome += r.serviceIncome;
      salesIncome += r.salesIncome;
      cogs += r.cogs;
      expenses += r.expense;
      cashFlow += r.cashFlow;
      if (r.kind == 'purchase') purchases += r.amount;
      if (r.kind == 'service') {
        consultations += r.operations;
        services += r.units;
      }
      if (r.kind == 'sale' || r.kind == 'return') {
        sales += r.operations;
        productUnits += r.units;
      }
    }
  }
  int serviceIncome = 0, salesIncome = 0, cogs = 0, expenses = 0, cashFlow = 0, purchases = 0;
  int consultations = 0, services = 0, sales = 0, productUnits = 0;
  int get income => serviceIncome + salesIncome;
  int get productProfit => salesIncome - cogs;
  int get net => income - cogs - expenses;
}

class Breakdown {
  Breakdown(this.name, this.units, this.total);
  Breakdown.fromMap(Map<String, dynamic> m)
      : name = m['name'] as String,
        units = (m['units'] as num).toInt(),
        total = Money.fromDb(m['total']);
  final String name;
  final int units, total;
}

class MonthPoint {
  MonthPoint.fromMap(Map<String, dynamic> m)
      : month = DateTime.parse(m['month'] as String),
        income = Money.fromDb(m['income']),
        expense = Money.fromDb(m['expense']),
        profit = Money.fromDb(m['profit']);
  final DateTime month;
  final int income, expense, profit;
}

class ClinicSettings {
  ClinicSettings.fromMap(Map<String, dynamic> m)
      : name = (m['clinic_name'] ?? 'Reactiva') as String,
        taxId = (m['tax_id'] ?? '') as String,
        address = (m['address'] ?? '') as String,
        phone = (m['phone'] ?? '') as String,
        email = (m['email'] ?? '') as String,
        footer = (m['report_footer'] ?? '') as String;
  final String name, taxId, address, phone, email, footer;
}
