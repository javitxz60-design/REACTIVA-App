import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import 'form_fields.dart';

class VentaForm extends StatefulWidget {
  const VentaForm({super.key, this.onSaved});
  final VoidCallback? onSaved;
  @override
  State<VentaForm> createState() => _VentaFormState();
}

class _VentaFormState extends State<VentaForm> with AutomaticKeepAliveClientMixin {
  final _cart = <String, int>{}; // producto -> cantidad
  final _discount = TextEditingController();
  final _notes = TextEditingController();
  final _key = RequestKey();
  DateTime _date = today();
  String? _method;

  @override
  bool get wantKeepAlive => true;

  List<(Product, int)> _lines(AppData app) => [
        for (final p in app.products)
          if (_cart.containsKey(p.id)) (p, _cart[p.id]!)
      ];

  int _subtotal(AppData app) => _lines(app).fold(0, (a, l) => a + l.$1.price * l.$2);

  Future<void> _save() async {
    final app = AppScope.of(context);
    final lines = _lines(app);
    final subtotal = _subtotal(app);
    final discount = _discount.text.trim().isEmpty ? 0 : Money.parse(_discount.text);
    String? problem;
    if (lines.isEmpty) {
      problem = 'El carrito está vacío';
    } else if (lines.any((l) => l.$2 > l.$1.stock || !l.$1.active)) {
      problem = 'Hay productos sin stock suficiente';
    } else if (discount == null || discount > subtotal) {
      problem = 'El descuento no es válido';
    } else if (_method == null) {
      problem = 'Selecciona un método de pago';
    }
    if (problem != null) return showMessage(context, problem, error: true);
    final total = subtotal - discount!;
    if (!await confirm(context, 'Confirmar venta', 'Total a cobrar: ${Money.format(total)}')) return;
    if (!mounted) return;

    final params = <String, dynamic>{
      'p_method': _method,
      'p_discount': money(discount),
      'p_notes': _notes.text.trim(),
      'p_items': [for (final l in lines) {'product_id': l.$1.id, 'quantity': l.$2}],
      'p_expected_total': money(total),
    };
    final request = _key.forPayload([params, _date.toIso8601String()]);
    final ok = await attempt(
        context,
        () => app.repo.call('register_sale',
            {...params, 'p_request': request, 'p_at': instantFor(_date).toIso8601String()}),
        'Venta registrada');
    app.refresh();
    if (!ok || !mounted) return;
    setState(() {
      _cart.clear();
      _discount.clear();
      _notes.clear();
      _date = today();
      _key.reset();
    });
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final available = app.products.where((p) => p.active && p.stock > 0 && !_cart.containsKey(p.id)).toList();
    final discount = Money.parse(_discount.text) ?? 0;
    return ListView(padding: const EdgeInsets.all(16), children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Agregar producto'),
        onPressed: () async {
          final p = await pickFrom<Product>(
              context, available, (p) => p.name, (p) => '${Money.format(p.price)} · stock ${p.stock}');
          if (p != null && mounted) setState(() => _cart[p.id] = 1);
        },
      ),
      gap,
      if (_cart.isEmpty) const EmptyState('Agrega productos para iniciar la venta'),
      for (final (p, q) in _lines(app))
        AppCard(
          key: ValueKey(p.id),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700))),
              IconButton(onPressed: () => setState(() => _cart.remove(p.id)), icon: const Icon(Icons.close)),
            ]),
            Row(children: [
              Text('${Money.format(p.price)} c/u'),
              const Spacer(),
              IconButton(
                  onPressed: q > 1 ? () => setState(() => _cart[p.id] = q - 1) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('$q'),
              IconButton(
                  onPressed: q < p.stock ? () => setState(() => _cart[p.id] = q + 1) : null,
                  icon: const Icon(Icons.add_circle_outline)),
            ]),
            ValueRow('Subtotal', Money.format(p.price * q)),
            if (q > p.stock)
              Text('Solo quedan ${p.stock}', style: const TextStyle(color: AppColors.expense)),
          ]),
        ),
      MoneyField(controller: _discount, label: 'Descuento', onChanged: () => setState(() {})),
      gap,
      DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
      gap,
      MethodField(value: _method, onChanged: (v) => setState(() => _method = v)),
      gap,
      TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Observaciones')),
      gap,
      ValueRow('Total', Money.format(_subtotal(app) - discount), bold: true),
      gap,
      BusyButton(label: 'Confirmar venta', onPressed: _save),
    ]);
  }
}
