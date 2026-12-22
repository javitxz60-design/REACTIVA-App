import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../logic/app_data.dart';

const gap = SizedBox(height: 12);

class DateField extends StatelessWidget {
  const DateField({super.key, required this.value, required this.onChanged});
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final d = await showDatePicker(
              context: context, initialDate: value, firstDate: DateTime(2020), lastDate: today());
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: const InputDecoration(labelText: 'Fecha', suffixIcon: Icon(Icons.event)),
          child: Text(fmtDay(value)),
        ),
      );
}

class MethodField extends StatelessWidget {
  const MethodField({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final list = AppScope.of(context).methods.where((m) => m.active).toList();
    return DropdownButtonFormField<String>(
      key: ValueKey('method-$value'),
      value: list.any((m) => m.id == value) ? value : null,
      decoration: const InputDecoration(labelText: 'Método de pago'),
      items: [for (final m in list) DropdownMenuItem(value: m.id, child: Text(m.name))],
      onChanged: onChanged,
    );
  }
}

class MoneyField extends StatelessWidget {
  const MoneyField({super.key, required this.controller, required this.label, this.onChanged});
  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, prefixText: r'$ '),
        onChanged: (_) => onChanged?.call(),
        validator: (v) =>
            (v == null || v.trim().isEmpty) || Money.parse(v) != null ? null : 'Valor no válido',
      );
}

/// Lista con buscador para elegir un producto o servicio.
Future<T?> pickFrom<T>(BuildContext context, List<T> items, String Function(T) title,
    String Function(T) subtitle) {
  var query = '';
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final shown = items.where((i) => title(i).toLowerCase().contains(query)).toList();
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.6,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Buscar', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => set(() => query = v.toLowerCase()),
              ),
            ),
            Expanded(
              child: ListView(children: [
                for (final i in shown)
                  ListTile(title: Text(title(i)), subtitle: Text(subtitle(i)), onTap: () => Navigator.pop(c, i)),
                if (shown.isEmpty) const ListTile(title: Text('Sin resultados')),
              ]),
            ),
          ]),
        ),
      );
    }),
  );
}
