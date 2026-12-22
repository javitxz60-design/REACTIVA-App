import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../core/money.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../registros/compra_form.dart';
import '../widgets/common.dart';
import 'product_detail.dart';
import 'product_form.dart';

class ProductThumb extends StatelessWidget {
  const ProductThumb(this.product, {super.key, this.size = 52});
  final Product product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size, height: size, color: AppColors.background,
      child: const Icon(Icons.inventory_2_outlined, color: AppColors.muted),
    );
    final path = product.imagePath;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: path == null
          ? placeholder
          : FutureBuilder<String>(
              future: AppScope.of(context).repo.fileUrl('product-images', path),
              builder: (_, s) => s.data == null
                  ? placeholder
                  : Image.network(s.data!, width: size, height: size, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => placeholder),
            ),
    );
  }
}

class ProductosScreen extends StatefulWidget {
  const ProductosScreen({super.key});
  @override
  State<ProductosScreen> createState() => _ProductosScreenState();
}

class _ProductosScreenState extends State<ProductosScreen> {
  String _query = '';
  bool _lowOnly = false, _inactive = false;

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = app.products
        .where((p) =>
            (_inactive || p.active) &&
            (!_lowOnly || p.lowStock) &&
            p.name.toLowerCase().contains(_query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Productos'), actions: [
        IconButton(
            tooltip: 'Compra de mercadería',
            icon: const Icon(Icons.local_shipping_outlined),
            onPressed: () => _open(const CompraScreen())),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-product',
        onPressed: () => _open(const ProductFormScreen()),
        icon: const Icon(Icons.add),
        label: const Text('Producto'),
      ),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
          TextField(
            decoration: const InputDecoration(hintText: 'Buscar producto', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _query = v.toLowerCase()),
          ),
          Wrap(spacing: 8, children: [
            FilterChip(
                label: Text('Stock bajo (${app.lowStock.length})'),
                selected: _lowOnly,
                onSelected: (v) => setState(() => _lowOnly = v)),
            FilterChip(
                label: const Text('Ver inactivos'),
                selected: _inactive,
                onSelected: (v) => setState(() => _inactive = v)),
          ]),
          const SizedBox(height: 8),
          if (list.isEmpty) const EmptyState('No hay productos para mostrar'),
          for (final p in list)
            AppCard(
              padding: const EdgeInsets.all(12),
              onTap: () => _open(ProductDetailScreen(productId: p.id)),
              child: Row(children: [
                ProductThumb(p),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('Compra ${Money.format((p.cost * 100).round())} · Venta ${Money.format(p.price)}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    if (!p.active) const Text('Inactivo', style: TextStyle(color: AppColors.muted)),
                  ]),
                ),
                Column(children: [
                  Text('${p.stock}',
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800,
                          color: p.lowStock ? AppColors.expense : AppColors.text)),
                  Text(p.lowStock ? 'Bajo' : 'en stock',
                      style: TextStyle(fontSize: 11, color: p.lowStock ? AppColors.expense : AppColors.muted)),
                ]),
              ]),
            ),
        ]),
      ),
    );
  }
}
