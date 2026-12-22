import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import 'form_fields.dart';

/// Entrada de mercadería: suma stock. No es un gasto operativo.
class CompraScreen extends StatefulWidget {
  const CompraScreen({super.key, this.initial});
  final Product? initial;
  @override
  State<CompraScreen> createState() => _CompraScreenState();
}

class _Line {
  _Line(this.product) : cost = TextEditingController(text: product.cost.toStringAsFixed(2));
  final Product product;
  final TextEditingController cost;
  final quantity = TextEditingController(text: '1');
  int get qty => int.tryParse(quantity.text) ?? 0;
  int get total => qty * (Money.parse(cost.text) ?? 0);
}

class _CompraScreenState extends State<CompraScreen> {
  final _supplier = TextEditingController();
  final _notes = TextEditingController();
  final _key = RequestKey();
  late final _lines = <_Line>[if (widget.initial != null) _Line(widget.initial!)];
  DateTime _date = today();
  String? _method;

  int get _total => _lines.fold(0, (a, l) => a + l.total);

  Future<void> _save() async {
    final app = AppScope.of(context);
    if (_lines.isEmpty || _lines.any((l) => l.qty <= 0 || Money.parse(l.cost.text) == null)) {
      return showMessage(context, 'Revisa cantidades y costos', error: true);
    }
    if (_method == null) return showMessage(context, 'Selecciona un método de pago', error: true);
    if (!await confirm(context, 'Registrar compra', 'Total pagado: ${Money.format(_total)}')) return;
    if (!mounted) return;
    final params = <String, dynamic>{
      'p_method': _method,
      'p_supplier': _supplier.text.trim(),
      'p_notes': _notes.text.trim(),
      'p_items': [
        for (final l in _lines)
          {'product_id': l.product.id, 'quantity': l.qty, 'unit_cost': money(Money.parse(l.cost.text)!)}
      ],
    };
    final request = _key.forPayload([params, _date.toIso8601String()]);
    final ok = await attempt(
        context,
        () => app.repo.call('register_purchase',
            {...params, 'p_request': request, 'p_at': instantFor(_date).toIso8601String()}),
        'Compra registrada y stock actualizado');
    if (!ok || !mounted) return;
    app.refresh();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final products = AppScope.of(context)
        .products
        .where((p) => p.active && !_lines.any((l) => l.product.id == p.id))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Compra de mercadería')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          for (final l in _lines)
            AppCard(
              key: ObjectKey(l),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text(l.product.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                  IconButton(onPressed: () => setState(() => _lines.remove(l)), icon: const Icon(Icons.close)),
                ]),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: l.quantity,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Cantidad'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: MoneyField(controller: l.cost, label: 'Costo unitario', onChanged: () => setState(() {}))),
                ]),
              ]),
            ),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Agregar producto'),
            onPressed: () async {
              final p = await pickFrom<Product>(context, products, (p) => p.name, (p) => 'Stock ${p.stock}');
              if (p != null && mounted) setState(() => _lines.add(_Line(p)));
            },
          ),
          gap,
          TextField(controller: _supplier, decoration: const InputDecoration(labelText: 'Proveedor (opcional)')),
          gap,
          DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
          gap,
          MethodField(value: _method, onChanged: (v) => setState(() => _method = v)),
          gap,
          TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Notas')),
          gap,
          ValueRow('Total', Money.format(_total), bold: true),
          gap,
          BusyButton(label: 'Registrar compra', onPressed: _save),
        ]),
      ),
    );
  }
}
