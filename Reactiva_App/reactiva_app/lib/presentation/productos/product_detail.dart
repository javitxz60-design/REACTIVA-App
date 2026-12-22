import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../registros/compra_form.dart';
import '../widgets/common.dart';
import 'product_form.dart';
import 'productos_screen.dart';

const movementLabels = {
  'initial': 'Existencia inicial', 'purchase': 'Compra', 'purchase_void': 'Compra anulada',
  'sale': 'Venta', 'sale_void': 'Venta anulada', 'return': 'Devolución', 'adjustment': 'Ajuste',
};

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final String productId;

  Future<void> _adjust(BuildContext context, Product p) async {
    final qty = TextEditingController();
    final reason = TextEditingController();
    var mode = 'loss';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Ajustar inventario'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                value: mode,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'loss', child: Text('Daño o pérdida (resta)')),
                  DropdownMenuItem(value: 'less', child: Text('Conteo: hay menos')),
                  DropdownMenuItem(value: 'more', child: Text('Conteo: hay más')),
                ],
                onChanged: (v) => set(() => mode = v!),
              ),
              const SizedBox(height: 12),
              TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Unidades')),
              const SizedBox(height: 12),
              TextField(controller: reason, decoration: const InputDecoration(labelText: 'Motivo')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Aplicar')),
          ],
        ),
      ),
    );
    if (accepted != true || !context.mounted) return;
    final n = int.tryParse(qty.text) ?? 0;
    if (n <= 0 || reason.text.trim().isEmpty) {
      return showMessage(context, 'Indica unidades y motivo', error: true);
    }
    final app = AppScope.of(context);
    final ok = await attempt(
        context,
        () => app.repo.call('adjust_stock', {
              'p_request': uuidV4(),
              'p_product': p.id,
              'p_delta': mode == 'more' ? n : -n,
              'p_reason': reason.text.trim(),
              'p_is_loss': mode == 'loss',
            }),
        'Inventario ajustado');
    if (ok) await app.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final matches = app.products.where((p) => p.id == productId);
    if (matches.isEmpty) return const Scaffold(body: EmptyState('Producto no encontrado'));
    final p = matches.first;
    final category = app.productCategories.where((c) => c.id == p.categoryId).map((c) => c.name).join();
    return Scaffold(
      appBar: AppBar(title: Text(p.name), actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => ProductFormScreen(product: p))),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          child: Column(children: [
            if (p.imagePath != null) ProductThumb(p, size: 160),
            ValueRow('Categoría', category.isEmpty ? 'Sin categoría' : category),
            if (p.description.isNotEmpty) ValueRow('Descripción', p.description),
            ValueRow('Precio de compra (promedio)', Money.format((p.cost * 100).round())),
            ValueRow('Precio de venta', Money.format(p.price)),
            ValueRow('Stock disponible', '${p.stock}', bold: true, color: p.lowStock ? AppColors.expense : null),
            ValueRow('Stock mínimo', '${p.minStock}'),
            ValueRow('Estado', p.active ? 'Activo' : 'Inactivo'),
          ]),
        ),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: p.active
                  ? () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => CompraScreen(initial: p)))
                  : null,
              child: const Text('Comprar'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: OutlinedButton(onPressed: () => _adjust(context, p), child: const Text('Ajustar stock'))),
        ]),
        TextButton(
          onPressed: () async {
            if (!await confirm(context, p.active ? 'Desactivar producto' : 'Activar producto', p.name)) return;
            if (!context.mounted) return;
            final ok = await attempt(
                context,
                () => app.repo.call('save_product', {
                      'p_id': p.id, 'p_name': p.name, 'p_category': p.categoryId,
                      'p_description': p.description, 'p_cost': p.cost, 'p_price': money(p.price),
                      'p_stock': p.stock, 'p_min_stock': p.minStock, 'p_image': p.imagePath,
                      'p_active': !p.active,
                    }),
                'Producto actualizado');
            if (ok) await app.refresh();
          },
          child: Text(p.active ? 'Desactivar producto' : 'Activar producto'),
        ),
        const SectionTitle('Movimientos de inventario'),
        Loader<List<DbRow>>(
          deps: '${app.version}',
          load: () => app.repo.productMovements(p.id),
          builder: (_, rows) => AppCard(
            child: Column(children: [
              if (rows.isEmpty) const EmptyState('Sin movimientos'),
              for (final m in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(movementLabels[m['type']]!),
                  subtitle: Text([
                    fmtDateTime(DateTime.parse(m['created_at'] as String)),
                    'Quedan ${m['stock_after']}',
                    if ((m['note'] as String).isNotEmpty) m['note'] as String,
                  ].join(' · ')),
                  trailing: Text(
                    '${(m['quantity'] as int) > 0 ? '+' : ''}${m['quantity']}',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: (m['quantity'] as int) > 0 ? AppColors.positive : AppColors.expense),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
