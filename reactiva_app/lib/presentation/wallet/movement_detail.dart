import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../registros/form_fields.dart';
import '../registros/gasto_form.dart';
import '../widgets/common.dart';

class MovementDetailScreen extends StatelessWidget {
  const MovementDetailScreen({super.key, required this.entry});
  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(entry.kindLabel)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          child: Column(children: [
            ValueRow('Fecha y hora', fmtDateTime(entry.occurredAt)),
            ValueRow('Descripción', entry.description),
            ValueRow('Tipo', entry.kindLabel),
            ValueRow('Categoría', entry.category),
            if (entry.paymentMethod.isNotEmpty) ValueRow('Método de pago', entry.paymentMethod),
            ValueRow('Importe', Money.format(entry.amount), bold: true),
          ]),
        ),
        Loader<DbRow>(
          deps: '${app.version}',
          load: () => app.repo.detail(entry.kind, entry.sourceId),
          builder: (context, d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _body(context, d)),
        ),
      ]),
    );
  }

  Widget _info(List<Widget> rows) => AppCard(child: Column(children: rows));
  Widget _money(String label, dynamic v) => ValueRow(label, Money.format(Money.fromDb(v)));
  Widget _text(String label, dynamic v) =>
      (v as String? ?? '').isEmpty ? const SizedBox() : ValueRow(label, v!);

  List<Widget> _body(BuildContext context, DbRow d) {
    const status = {
      'active': 'Activo', 'voided': 'Anulado',
      'partially_returned': 'Devuelta en parte', 'returned': 'Devuelta',
    };
    final state = d['status'] as String?;
    final head = [if (state != null) ValueRow('Estado', status[state]!, bold: true)];
    switch (entry.kind) {
      case 'service':
        return [
          _info([
            ...head,
            _text('Paciente', d['patient_name']),
            for (final i in d['service_transaction_items'] as List)
              _money('${i['quantity']} × ${i['service_name']}', i['line_total']),
            _money('Descuento', d['discount']),
            _money('Total', d['total']),
            _text('Observaciones', d['notes']),
          ]),
          if (state == 'active') _voidButton(context, 'void_service', 'Anular consulta'),
        ];
      case 'sale':
        final items = (d['sale_items'] as List).cast<DbRow>();
        final profit = Money.fromDb(d['total']) - Money.fromDb(d['cost_total']);
        return [
          _info([
            ...head,
            for (final i in items)
              _money(
                  '${i['quantity']} × ${i['product_name']}'
                  '${(i['returned_qty'] as int) > 0 ? ' (devueltas ${i['returned_qty']})' : ''}',
                  i['line_total']),
            _money('Descuento', d['discount']),
            _money('Total', d['total']),
            _money('Costo de los productos', d['cost_total']),
            ValueRow('Utilidad original', Money.format(profit)),
            for (final r in d['sale_returns'] as List)
              _money('Devolución ${fmtDate(DateTime.parse(r['occurred_at'] as String))}', r['refund_total']),
            _text('Observaciones', d['notes']),
          ]),
          if (state == 'active' || state == 'partially_returned')
            OutlinedButton(onPressed: () => _return(context, items), child: const Text('Registrar devolución')),
          if (state == 'active') _voidButton(context, 'void_sale', 'Anular venta'),
        ];
      case 'expense':
        return [
          _info([
            ...head,
            _text('Concepto', d['concept']),
            ValueRow('Categoría', d['expense_categories']['name'] as String),
            _money('Valor', d['amount']),
            _text('Descripción', d['description']),
          ]),
          if (d['receipt_path'] != null)
            FutureBuilder<String>(
              future: AppScope.of(context).repo.fileUrl('receipts', d['receipt_path'] as String),
              builder: (_, s) => s.data == null ? const SizedBox() : AppCard(child: Image.network(s.data!)),
            ),
          if (state == 'active') ...[
            OutlinedButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                builder: (c) => Scaffold(
                  appBar: AppBar(title: const Text('Corregir gasto')),
                  body: SafeArea(child: GastoForm(expense: d, onSaved: () => Navigator.of(c).pop())),
                ),
              )),
              child: const Text('Editar gasto'),
            ),
            _voidButton(context, 'void_expense', 'Anular gasto'),
          ],
        ];
      case 'purchase':
        return [
          _info([
            ...head,
            _text('Proveedor', d['supplier']),
            for (final i in d['inventory_purchase_items'] as List)
              _money('${i['quantity']} × ${i['product_name']}', i['line_total']),
            _money('Total pagado', d['total']),
            _text('Notas', d['notes']),
          ]),
          if (state == 'active') _voidButton(context, 'void_purchase', 'Anular compra'),
        ];
      case 'return':
        return [
          _info([
            _text('Motivo', d['reason']),
            for (final i in d['sale_return_items'] as List)
              _money('${i['quantity']} × ${i['sale_items']['product_name']}', i['refund']),
            _money('Total devuelto', d['refund_total']),
          ]),
        ];
      default:
        return [
          _info([
            ValueRow('Producto', d['products']['name'] as String),
            ValueRow('Unidades', '${d['quantity']}'),
            ValueRow('Stock resultante', '${d['stock_after']}'),
            _text('Motivo', d['note']),
          ]),
        ];
    }
  }

  Widget _voidButton(BuildContext context, String function, String label) => TextButton(
        style: TextButton.styleFrom(foregroundColor: AppColors.expense),
        onPressed: () async {
          final reason = TextEditingController();
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(label),
              content: TextField(controller: reason, decoration: const InputDecoration(labelText: 'Motivo (obligatorio)')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Anular')),
              ],
            ),
          );
          if (ok != true || !context.mounted) return;
          final app = AppScope.of(context);
          final done = await attempt(
              context,
              () => app.repo.call(function, {'p_id': entry.sourceId, 'p_reason': reason.text.trim()}),
              'Operación anulada');
          if (done) await app.refresh();
        },
        child: Text(label),
      );

  Future<void> _return(BuildContext context, List<DbRow> items) async {
    final qty = <String, int>{};
    final reason = TextEditingController();
    String? method;
    final open = items.where((i) => (i['quantity'] as int) > (i['returned_qty'] as int)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Devolución'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final i in open)
                  Row(children: [
                    Expanded(child: Text(i['product_name'] as String)),
                    IconButton(
                        onPressed: (qty[i['id']] ?? 0) > 0
                            ? () => set(() => qty[i['id'] as String] = qty[i['id']]! - 1)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline)),
                    Text('${qty[i['id']] ?? 0}'),
                    IconButton(
                        onPressed: (qty[i['id']] ?? 0) < (i['quantity'] as int) - (i['returned_qty'] as int)
                            ? () => set(() => qty[i['id'] as String] = (qty[i['id']] ?? 0) + 1)
                            : null,
                        icon: const Icon(Icons.add_circle_outline)),
                  ]),
                MethodField(value: method, onChanged: (v) => set(() => method = v)),
                gap,
                TextField(controller: reason, decoration: const InputDecoration(labelText: 'Motivo')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Devolver')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final chosen = [
      for (final e in qty.entries)
        if (e.value > 0) {'sale_item_id': e.key, 'quantity': e.value}
    ];
    if (chosen.isEmpty || method == null || reason.text.trim().isEmpty) {
      return showMessage(context, 'Indica unidades, método y motivo', error: true);
    }
    final app = AppScope.of(context);
    final done = await attempt(
        context,
        () => app.repo.call('return_sale', {
              'p_request': uuidV4(), 'p_sale': entry.sourceId, 'p_method': method,
              'p_reason': reason.text.trim(), 'p_items': chosen,
            }),
        'Devolución registrada');
    if (done) await app.refresh();
  }
}
