import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../../services/report_export.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

const _kinds = {
  null: 'Todos', 'service': 'Consultas', 'sale': 'Ventas', 'expense': 'Gastos',
  'purchase': 'Compras', 'return': 'Devoluciones', 'adjustment': 'Ajustes',
};

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Period _period = Period.month;
  DateTimeRange? _custom;
  String? _kind, _method, _category;
  String _query = '';

  /// Un solo filtro alimenta gráfico, totales, lista y exportación.
  List<LedgerEntry> _filter(List<LedgerEntry> rows) => rows
      .where((r) =>
          (_kind == null || r.kind == _kind) &&
          (_method == null || r.paymentMethod == _method) &&
          (_category == null || r.category == _category) &&
          (_query.isEmpty || '${r.description} ${r.category}'.toLowerCase().contains(_query)))
      .toList();

  Future<void> _export(AppData app, DateSpan span, bool pdf) async {
    await attempt(context, () async {
      final rows = _filter(await app.repo.ledger(span));
      final filtered = _kind != null || _method != null || _category != null || _query.isNotEmpty;
      final report = Report(
        settings: app.settings,
        span: span,
        rows: rows,
        services: filtered ? null : await app.repo.breakdown('service_breakdown', span),
        products: filtered ? null : await app.repo.breakdown('product_breakdown', span),
      );
      await (pdf ? sharePdf(report) : shareExcel(report));
    }, 'Reporte generado');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.methods.isNotEmpty && !app.methods.any((m) => m.name == _method)) _method = null;
    if (app.expenseCategories.isNotEmpty && !app.expenseCategories.any((c) => c.name == _category)) {
      _category = null;
    }
    final span = DateSpan.of(_period, now: DateTime.now(), start: _custom?.start, end: _custom?.end);
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet'), actions: [
        PopupMenuButton<bool>(
          tooltip: 'Exportar reporte',
          icon: const Icon(Icons.ios_share),
          onSelected: (pdf) => _export(app, span, pdf),
          itemBuilder: (_) => const [
            PopupMenuItem(value: true, child: Text('Compartir PDF')),
            PopupMenuItem(value: false, child: Text('Compartir Excel')),
          ],
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          PeriodSelector(
            period: _period,
            span: span,
            onChanged: (p, r) => setState(() {
              _period = p;
              _custom = r;
            }),
          ),
          TextField(
            decoration: const InputDecoration(hintText: 'Buscar movimiento', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _query = v.toLowerCase()),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final k in _kinds.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                      label: Text(k.value),
                      selected: _kind == k.key,
                      onSelected: (_) => setState(() => _kind = k.key)),
                ),
              DropdownButton<String?>(
                value: app.methods.any((m) => m.name == _method) ? _method : null,
                hint: const Text('Método'),
                underline: const SizedBox(),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Todo método')),
                  for (final m in app.methods) DropdownMenuItem(value: m.name, child: Text(m.name)),
                ],
                onChanged: (v) => setState(() => _method = v),
              ),
              const SizedBox(width: 12),
              DropdownButton<String?>(
                value: app.expenseCategories.any((c) => c.name == _category) ? _category : null,
                hint: const Text('Categoría de gasto'),
                underline: const SizedBox(),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Toda categoría')),
                  for (final c in app.expenseCategories) DropdownMenuItem(value: c.name, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
            ]),
          ),
          Loader<List<LedgerEntry>>(
            deps: '${app.version}|$span',
            load: () => app.repo.ledger(span),
            builder: (context, all) {
              final rows = _filter(all);
              final t = Totals(rows);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCard(
                  padding: const EdgeInsets.all(20),
                  child: DonutChart(centerLabel: 'Balance neto', centerValue: t.net, slices: [
                    Slice('Ingresos por consultas', t.serviceIncome, AppColors.blue),
                    Slice('Ingresos por ventas', t.salesIncome, AppColors.purple),
                    Slice('Gastos operativos', t.expenses, AppColors.expense),
                  ]),
                ),
                AppCard(
                  child: Column(children: [
                    ValueRow('Total de ingresos', Money.format(t.income), color: AppColors.positive),
                    ValueRow('Gastos operativos', Money.format(t.expenses), color: AppColors.expense),
                    ValueRow('Costo de productos vendidos', Money.format(t.cogs)),
                    ValueRow('Utilidad de productos', Money.format(t.productProfit)),
                    const Divider(),
                    ValueRow('Ganancia neta', Money.format(t.net), bold: true),
                    const Divider(),
                    ValueRow('Compras de mercadería', Money.format(t.purchases)),
                    ValueRow('Flujo de dinero (entra - sale)', Money.format(t.cashFlow)),
                  ]),
                ),
                const SectionTitle('Gastos por categoría'),
                AppCard(child: RankBars(expensesByCategory(rows), color: AppColors.expense, showUnits: false)),
                SectionTitle('Movimientos (${rows.length})'),
                if (rows.isEmpty) const EmptyState('No hay movimientos con estos filtros'),
                for (final e in rows) LedgerTile(e),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}
