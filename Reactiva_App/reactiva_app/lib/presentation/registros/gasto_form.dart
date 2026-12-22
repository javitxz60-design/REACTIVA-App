import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/theme.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../widgets/common.dart';
import 'compra_form.dart';
import 'form_fields.dart';

/// Con [expense] (fila existente) corrige: anula la anterior y crea una nueva.
class GastoForm extends StatefulWidget {
  const GastoForm({super.key, this.onSaved, this.expense});
  final VoidCallback? onSaved;
  final DbRow? expense;
  @override
  State<GastoForm> createState() => _GastoFormState();
}

Future<Uint8List?> pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(c, ImageSource.camera)),
        ListTile(
            leading: const Icon(Icons.photo_outlined),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(c, ImageSource.gallery)),
      ]),
    ),
  );
  if (source == null) return null;
  final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80);
  return file?.readAsBytes();
}

class _GastoFormState extends State<GastoForm> with AutomaticKeepAliveClientMixin {
  final _concept = TextEditingController();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _key = RequestKey();
  DateTime _date = today();
  String? _method, _category, _receipt;
  Uint8List? _photo;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    if (e != null) {
      _concept.text = e['concept'] as String;
      _amount.text = Money.plain(Money.fromDb(e['amount']));
      _description.text = (e['description'] ?? '') as String;
      _method = e['payment_method_id'] as String;
      _category = e['category_id'] as String;
      _receipt = e['receipt_path'] as String?;
      final d = wall(DateTime.parse(e['occurred_at'] as String));
      _date = DateTime(d.year, d.month, d.day);
    }
  }

  Future<void> _save() async {
    final app = AppScope.of(context);
    final amount = Money.parse(_amount.text);
    if (_concept.text.trim().isEmpty || amount == null || amount == 0 || _category == null || _method == null) {
      return showMessage(context, 'Completa concepto, categoría, valor y método de pago', error: true);
    }
    if (!await confirm(context, 'Guardar gasto', '${_concept.text.trim()}: ${Money.format(amount)}')) return;
    if (!mounted) return;
    final ok = await attempt(context, () async {
      if (_photo != null) {
        _receipt = await app.repo.upload('receipts', _photo!);
        _photo = null;
      }
      final params = <String, dynamic>{
        'p_method': _method,
        'p_category': _category,
        'p_concept': _concept.text.trim(),
        'p_amount': money(amount),
        'p_description': _description.text.trim(),
        'p_receipt': _receipt,
      };
      final request = _key.forPayload([params, _date.toIso8601String()]);
      // Al corregir sin cambiar la fecha se conserva la hora original.
      final old = widget.expense;
      var at = instantFor(_date).toIso8601String();
      if (old != null) {
        final d = wall(DateTime.parse(old['occurred_at'] as String));
        if (DateTime(d.year, d.month, d.day) == _date) at = old['occurred_at'] as String;
      }
      await app.repo.call(old == null ? 'register_expense' : 'correct_expense',
          {...params, 'p_request': request, 'p_at': at, if (old != null) 'p_id': old['id']});
    }, 'Gasto guardado');
    if (!ok || !mounted) return;
    app.refresh();
    setState(() {
      _concept.clear();
      _amount.clear();
      _description.clear();
      _receipt = null;
      _date = today();
      _key.reset();
    });
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final categories = AppScope.of(context)
        .expenseCategories
        .where((c) => c.active || c.id == _category)
        .toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (widget.expense == null)
        AppCard(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const CompraScreen())),
          child: const Row(children: [
            Icon(Icons.local_shipping_outlined, color: AppColors.purple),
            SizedBox(width: 12),
            Expanded(child: Text('¿Compraste mercadería para vender?\nRegístrala aquí para sumar stock.')),
            Icon(Icons.chevron_right),
          ]),
        ),
      TextField(controller: _concept, decoration: const InputDecoration(labelText: 'Concepto')),
      gap,
      DropdownButtonFormField<String>(
        key: ValueKey('category-$_category'),
        value: categories.any((c) => c.id == _category) ? _category : null,
        decoration: const InputDecoration(labelText: 'Categoría'),
        items: [for (final c in categories) DropdownMenuItem(value: c.id, child: Text(c.name))],
        onChanged: (v) => setState(() => _category = v),
      ),
      gap,
      MoneyField(controller: _amount, label: 'Valor'),
      gap,
      DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
      gap,
      MethodField(value: _method, onChanged: (v) => setState(() => _method = v)),
      gap,
      TextField(controller: _description, maxLines: 2, decoration: const InputDecoration(labelText: 'Descripción')),
      gap,
      OutlinedButton.icon(
        icon: const Icon(Icons.receipt_long_outlined),
        label: Text(_photo != null || _receipt != null ? 'Comprobante adjunto (cambiar)' : 'Adjuntar comprobante'),
        onPressed: () async {
          final b = await pickPhoto(context);
          if (b != null && mounted) setState(() => _photo = b);
        },
      ),
      gap,
      BusyButton(label: 'Guardar gasto', onPressed: _save),
    ]);
  }
}
