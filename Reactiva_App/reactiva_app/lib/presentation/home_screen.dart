import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../logic/app_data.dart';
import '../models/models.dart';
import 'productos/product_form.dart';
import 'registros/registros_screen.dart';
import 'settings_screen.dart';
import 'widgets/charts.dart';
import 'widgets/common.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

typedef _Data = ({
  List<LedgerEntry> period,
  List<LedgerEntry> month,
  List<LedgerEntry> latest,
  List<MonthPoint> months,
  List<Breakdown> services,
  List<Breakdown> products,
});

class _HomeScreenState extends State<HomeScreen> {
  Period _period = Period.month;
  DateTimeRange? _custom;

  Future<_Data> _load(AppData app, DateSpan span) async {
    final now = DateTime.now();
    final t = wall(now);
    final r = await Future.wait<Object>([
      app.repo.ledger(span),
      app.repo.ledger(DateSpan.of(Period.month, now: now)),
      app.repo.latest(),
      app.repo.monthly(fromWall(t.year, t.month - 5, 1)),
      app.repo.breakdown('service_breakdown', span),
      app.repo.breakdown('product_breakdown', span),
    ]);
    return (
      period: r[0] as List<LedgerEntry>,
      month: r[1] as List<LedgerEntry>,
      latest: r[2] as List<LedgerEntry>,
      months: r[3] as List<MonthPoint>,
      services: r[4] as List<Breakdown>,
      products: r[5] as List<Breakdown>,
    );
  }

  Widget _quick(IconData icon, String label, Widget Function() page) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page())),
          child: Column(children: [
            Icon(icon, color: AppColors.purple),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      );

  Widget _pair(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final span = DateSpan.of(_period, now: DateTime.now(), start: _custom?.start, end: _custom?.end);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Image.asset('assets/images/logo.png', height: 64),
            const SizedBox(width: 8),
            Expanded(
              child: Text(app.settings?.name ?? 'Reactiva',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'Configuración',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ]),
          const SizedBox(height: 8),
          if (app.error != null)
            AppCard(child: Text(app.error!, style: const TextStyle(color: AppColors.expense))),
          PeriodSelector(
            period: _period,
            span: span,
            onChanged: (p, r) => setState(() {
              _period = p;
              _custom = r;
            }),
          ),
          Row(children: [
            _quick(Icons.healing_outlined, 'Registrar consulta', () => const FormPage.service()),
            const SizedBox(width: 8),
            _quick(Icons.shopping_bag_outlined, 'Registrar venta', () => const FormPage.sale()),
            const SizedBox(width: 8),
            _quick(Icons.payments_outlined, 'Registrar gasto', () => const FormPage.expense()),
            const SizedBox(width: 8),
            _quick(Icons.add_box_outlined, 'Agregar producto', () => const ProductFormScreen()),
          ]),
          Loader<_Data>(
            deps: '${app.version}|$span',
            load: () => _load(app, span),
            builder: (context, d) {
              final p = Totals(d.period);
              final month = Totals(d.month);
              final dayStart = DateSpan.of(Period.today, now: DateTime.now()).from;
              final day = Totals(d.month.where((e) => !e.occurredAt.isBefore(dayStart)));
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCard(
                  gradient: AppColors.gradient,
                  padding: const EdgeInsets.all(22),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Balance neto · ${_period.label}', style: const TextStyle(color: Colors.white70)),
                    Text(Money.format(p.net),
                        style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
                    Text('Ingresos ${Money.format(p.income)} · Costos ${Money.format(p.cogs)} · '
                        'Gastos ${Money.format(p.expenses)}',
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ]),
                ),
                _pair(Stat('Ingresos de hoy', Money.format(day.income), color: AppColors.positive),
                    Stat('Ingresos del mes', Money.format(month.income), color: AppColors.positive)),
                _pair(Stat('Gastos de hoy', Money.format(day.expenses), color: AppColors.expense),
                    Stat('Gastos del mes', Money.format(month.expenses), color: AppColors.expense)),
                Stat('Ganancia neta del mes', Money.format(month.net)),
                _pair(Stat('Consultas · ${_period.label}', '${p.consultations} (${p.services} serv.)'),
                    Stat('Ventas · ${_period.label}', '${p.sales} (${p.productUnits} und.)')),
                const SectionTitle('Evolución (últimos 6 meses)'),
                AppCard(child: d.months.isEmpty ? const EmptyState('Aún no hay movimientos') : MonthlyChart(d.months)),
                const SectionTitle('Ingresos por consultas'),
                AppCard(child: RankBars(d.services)),
                const SectionTitle('Productos vendidos'),
                AppCard(child: RankBars(d.products, color: AppColors.purple)),
                const SectionTitle('Gastos por categoría'),
                AppCard(child: RankBars(expensesByCategory(d.period), color: AppColors.expense, showUnits: false)),
                if (app.lowStock.isNotEmpty) ...[
                  const SectionTitle('Inventario bajo'),
                  AppCard(
                    child: Column(children: [
                      for (final x in app.lowStock)
                        ValueRow(x.name, 'Quedan ${x.stock} (mín. ${x.minStock})', color: AppColors.expense),
                    ]),
                  ),
                ],
                const SectionTitle('Últimos movimientos'),
                if (d.latest.isEmpty) const EmptyState('Aún no hay movimientos'),
                for (final e in d.latest) LedgerTile(e),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}
