import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../registros/form_fields.dart';
import '../registros/gasto_form.dart' show pickPhoto;
import '../widgets/common.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});
  final Product? product;
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.product?.id ?? uuidV4();
  late final _name = TextEditingController(text: widget.product?.name);
  late final _description = TextEditingController(text: widget.product?.description);
  late final _cost = TextEditingController(text: widget.product?.cost.toStringAsFixed(2));
  late final _price = TextEditingController(
      text: widget.product == null ? '' : Money.plain(widget.product!.price));
  late final _stock = TextEditingController(text: '${widget.product?.stock ?? 0}');
  late final _min = TextEditingController(text: '${widget.product?.minStock ?? 0}');
  late String? _category = widget.product?.categoryId;
  late String? _image = widget.product?.imagePath;
  late bool _active = widget.product?.active ?? true;
  Uint8List? _photo;

  String? _integer(String? v) =>
      (int.tryParse(v ?? '') ?? -1) >= 0 ? null : 'Número entero, 0 o más';

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final app = AppScope.of(context);
    final price = Money.parse(_price.text)!;
    // Si no se tocó el costo, se conserva el promedio con sus 4 decimales.
    final old = widget.product;
    final double cost = old != null && _cost.text == old.cost.toStringAsFixed(2)
        ? old.cost
        : money(Money.parse(_cost.text) ?? 0);
    final ok = await attempt(context, () async {
      if (_photo != null) {
        _image = await app.repo.upload('product-images', _photo!);
        _photo = null;
      }
      await app.repo.call('save_product', {
        'p_id': _id,
        'p_name': _name.text.trim(),
        'p_category': _category,
        'p_description': _description.text.trim(),
        'p_cost': cost,
        'p_price': money(price),
        'p_stock': int.parse(_stock.text),
        'p_min_stock': int.parse(_min.text),
        'p_image': _image,
        'p_active': _active,
      });
    }, 'Producto guardado');
    if (!ok || !mounted) return;
    await app.refresh();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = AppScope.of(context)
        .productCategories
        .where((c) => c.active || c.id == _category)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.product == null ? 'Nuevo producto' : 'Editar producto')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null),
              gap,
              DropdownButtonFormField<String>(
                value: categories.any((c) => c.id == _category) ? _category : null,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [for (final c in categories) DropdownMenuItem(value: c.id, child: Text(c.name))],
                onChanged: (v) => _category = v,
              ),
              gap,
              TextFormField(controller: _description, maxLines: 2, decoration: const InputDecoration(labelText: 'Descripción')),
              gap,
              MoneyField(controller: _cost, label: 'Costo de adquisición'),
              gap,
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Precio de venta', prefixText: r'$ '),
                validator: (v) => Money.parse(v ?? '') == null ? 'Escribe un precio válido' : null,
              ),
              gap,
              TextFormField(
                controller: _stock,
                enabled: widget.product == null,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: widget.product == null ? 'Stock inicial' : 'Stock (cambia con compras o ajustes)'),
                validator: _integer,
              ),
              gap,
              TextFormField(
                  controller: _min,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Stock mínimo'),
                  validator: _integer),
              SwitchListTile(
                  title: const Text('Producto activo'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v)),
              OutlinedButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(_photo != null || _image != null ? 'Imagen adjunta (cambiar)' : 'Agregar imagen'),
                onPressed: () async {
                  final b = await pickPhoto(context);
                  if (b != null && mounted) setState(() => _photo = b);
                },
              ),
              gap,
              BusyButton(label: 'Guardar producto', onPressed: _save),
            ]),
          ),
        ),
      ),
    );
  }
}
