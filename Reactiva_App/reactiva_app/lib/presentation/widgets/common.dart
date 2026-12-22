import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../wallet/movement_detail.dart';

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.gradient, this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: gradient == null ? Colors.white : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x12172B4D), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

class Stat extends StatelessWidget {
  const Stat(this.label, this.value, {super.key, this.color});
  final String label, value;
  final Color? color;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          width: double.infinity,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(value,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color)),
            ),
          ]),
        ),
      );
}

class ValueRow extends StatelessWidget {
  const ValueRow(this.label, this.value, {super.key, this.bold = false, this.color});
  final String label, value;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
            child: Text(label, style: const TextStyle(color: AppColors.muted)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color)),
          ),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Center(child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted))),
      );
}

/// Vuelve a cargar cuando cambia [deps]; mientras tanto conserva lo anterior.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.deps, required this.load, required this.builder});
  final String deps;
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _value;
  Object? _error;
  bool _busy = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(Loader<T> old) {
    super.didUpdateWidget(old);
    if (old.deps != widget.deps) _run();
  }

  Future<void> _run() async {
    final id = ++_request;
    _busy = true;
    try {
      final v = await widget.load();
      if (!mounted || id != _request) return;
      setState(() {
        _value = v;
        _error = null;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() {
        _error = e;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_busy) const LinearProgressIndicator(minHeight: 2),
      if (_error != null)
        AppCard(
          child: Column(children: [
            Text(friendlyError(_error!), style: const TextStyle(color: AppColors.expense)),
            TextButton(onPressed: () => setState(() {
              _run();
            }), child: const Text('Reintentar')),
          ]),
        ),
      if (v != null) widget.builder(context, v),
    ]);
  }
}

class PeriodSelector extends StatelessWidget {
  const PeriodSelector({super.key, required this.period, required this.span, required this.onChanged});
  final Period period;
  final DateSpan span;
  final void Function(Period, DateTimeRange?) onChanged;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final p in Period.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(p.label),
                  selected: p == period,
                  onSelected: (_) async {
                    if (p != Period.custom) return onChanged(p, null);
                    final r = await showDateRangePicker(
                        context: context, firstDate: DateTime(2020), lastDate: today());
                    if (r != null) onChanged(p, r);
                  },
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
          child: Text(span.label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ),
      ]);
}

class LedgerTile extends StatelessWidget {
  const LedgerTile(this.entry, {super.key});
  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final v = entry.signed;
    final color = entry.isReversal || v == 0
        ? AppColors.muted
        : v > 0 ? AppColors.positive : AppColors.expense;
    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => MovementDetailScreen(entry: entry))),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(
              entry.isReversal ? Icons.block : v > 0 ? Icons.south_west : v < 0 ? Icons.north_east : Icons.tune,
              color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(entry.description, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              [fmtDateTime(entry.occurredAt), entry.kindLabel, entry.category, entry.paymentMethod]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        Text('${v > 0 ? '+' : v < 0 ? '-' : ''}${Money.format(v.abs())}',
            style: TextStyle(fontWeight: FontWeight.w800, color: color)),
      ]),
    );
  }
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text), backgroundColor: error ? AppColors.expense : AppColors.text));
}

Future<bool> confirm(BuildContext context, String title, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirmar')),
        ],
      ),
    ) ??
    false;

/// Ejecuta una operación mostrando el error si falla. Devuelve true si se guardó.
Future<bool> attempt(BuildContext context, Future<void> Function() action, String done) async {
  try {
    await action();
    if (context.mounted) showMessage(context, done);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, friendlyError(e), error: true);
    return false;
  }
}

/// Botón que se bloquea mientras guarda (evita dobles envíos).
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed});
  final String label;
  final Future<void> Function()? onPressed;
  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final enabled = !_busy && widget.onPressed != null;
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: enabled ? AppColors.gradient : null,
          color: enabled ? null : AppColors.border,
          borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              shadowColor: Colors.transparent),
          onPressed: enabled
              ? () async {
                  setState(() => _busy = true);
                  try {
                    await widget.onPressed!();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                }
              : null,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.label),
        ),
      ),
    );
  }
}
