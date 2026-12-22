import 'dart:math';

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/money.dart';
import '../../models/models.dart';

class Slice {
  const Slice(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
}

class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.slices, required this.centerLabel, required this.centerValue});
  final List<Slice> slices;
  final String centerLabel;
  final int centerValue;

  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
          width: 220,
          height: 220,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(slices.map((s) => s.value).join(',')),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => CustomPaint(painter: _Donut(slices, t), child: child),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(centerLabel, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  FittedBox(
                    child: Text(Money.format(centerValue),
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800,
                            color: centerValue < 0 ? AppColors.expense : AppColors.text)),
                  ),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final s in slices)
          Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(s.label)),
            Text(Money.format(s.value), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
      ]);
}

class _Donut extends CustomPainter {
  _Donut(this.slices, this.progress);
  final List<Slice> slices;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 26.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final total = slices.fold<int>(0, (a, s) => a + max(0, s.value));
    if (total == 0) {
      canvas.drawArc(rect, 0, 2 * pi, false, paint..color = AppColors.border);
      return;
    }
    var start = -pi / 2;
    for (final s in slices.where((s) => s.value > 0)) {
      final sweep = 2 * pi * s.value / total * progress;
      canvas.drawArc(rect, start, sweep, false, paint..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => true;
}

/// Ingresos, gastos y ganancia por mes.
class MonthlyChart extends StatelessWidget {
  const MonthlyChart(this.points, {super.key});
  final List<MonthPoint> points;

  @override
  Widget build(BuildContext context) {
    const names = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final top = points.fold<int>(1, (a, p) => [a, p.income, p.expense, p.profit.abs()].reduce(max));
    Widget bar(int v, Color c) => Tooltip(
          message: Money.format(v),
          triggerMode: TooltipTriggerMode.tap,
          child: Container(
            width: 9,
            height: max(2, 110 * v.abs() / top),
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
          ),
        );
    return Column(children: [
      SizedBox(
        height: 140,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final p in points)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  bar(p.income, AppColors.blue),
                  bar(p.expense, AppColors.expense),
                  bar(p.profit, p.profit < 0 ? AppColors.muted : AppColors.positive),
                ]),
                const SizedBox(height: 4),
                Text(names[p.month.month - 1], style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      const Wrap(spacing: 14, children: [
        _Legend('Ingresos', AppColors.blue),
        _Legend('Gastos', AppColors.expense),
        _Legend('Ganancia (gris = pérdida)', AppColors.positive),
      ]),
    ]);
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 9, color: color),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ]);
}

/// Barras horizontales ordenadas.
class RankBars extends StatelessWidget {
  const RankBars(this.items, {super.key, this.color = AppColors.blue, this.showUnits = true});
  final List<Breakdown> items;
  final Color color;
  final bool showUnits;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Text('Sin datos en este período', style: TextStyle(color: AppColors.muted));
    final top = items.fold<int>(1, (a, b) => max(a, b.total));
    return Column(children: [
      for (final i in items.take(8))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(showUnits ? '${i.name} (${i.units})' : i.name)),
              Text(Money.format(i.total), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            LinearProgressIndicator(
                value: (i.total / top).clamp(0, 1).toDouble(), color: color,
                backgroundColor: AppColors.border, minHeight: 7, borderRadius: BorderRadius.circular(6)),
          ]),
        ),
    ]);
  }
}

/// Gastos operativos agrupados por categoría, a partir del libro.
List<Breakdown> expensesByCategory(List<LedgerEntry> rows) {
  final sums = <String, int>{};
  for (final r in rows) {
    if (r.expense != 0) sums[r.category] = (sums[r.category] ?? 0) + r.expense;
  }
  return sums.entries.where((e) => e.value > 0).map((e) => Breakdown(e.key, 0, e.value)).toList()
    ..sort((a, b) => b.total.compareTo(a.total));
}
