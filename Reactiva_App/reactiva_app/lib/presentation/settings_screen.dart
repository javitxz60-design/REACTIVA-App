import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/money.dart';
import '../data/repository.dart';
import '../logic/app_data.dart';
import '../models/models.dart';
import 'registros/form_fields.dart';
import 'widgets/common.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, VoidCallback onTap) => AppCard(
          padding: const EdgeInsets.all(4),
          child: ListTile(leading: Icon(icon), title: Text(label), trailing: const Icon(Icons.chevron_right), onTap: onTap),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        item(Icons.business_outlined, 'Datos del consultorio y reportes', () => _open(context, const _ClinicForm())),
        item(Icons.healing_outlined, 'Servicios', () => _open(context, const _Catalog('services', 'Servicios'))),
        item(Icons.category_outlined, 'Categorías de productos',
            () => _open(context, const _Catalog('product_categories', 'Categorías de productos'))),
        item(Icons.sell_outlined, 'Categorías de gastos',
            () => _open(context, const _Catalog('expense_categories', 'Categorías de gastos'))),
        item(Icons.credit_card_outlined, 'Métodos de pago',
            () => _open(context, const _Catalog('payment_methods', 'Métodos de pago'))),
        item(Icons.logout, 'Cerrar sesión en este teléfono', () async {
          if (await confirm(context, 'Cerrar sesión', 'Necesitarás la clave para volver a entrar.')) {
            await Supabase.instance.client.auth.signOut();
          }
        }),
      ]),
    );
  }
}

class _Catalog extends StatelessWidget {
  const _Catalog(this.table, this.title);
  final String table, title;

  List<Named> _items(AppData a) => switch (table) {
        'services' => a.services,
        'product_categories' => a.productCategories,
        'expense_categories' => a.expenseCategories,
        _ => a.methods,
      };

  Future<void> _edit(BuildContext context, Named? item) async {
    final s = item is ServiceItem ? item : null;
    final name = TextEditingController(text: item?.name);
    final price = TextEditingController(text: s == null ? '' : Money.plain(s.price));
    final description = TextEditingController(text: s?.description);
    var active = item?.active ?? true;
    final isService = table == 'services';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(item == null ? 'Agregar' : 'Editar'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nombre')),
              if (isService) ...[
                gap,
                MoneyField(controller: price, label: 'Precio predeterminado'),
                gap,
                TextField(controller: description, decoration: const InputDecoration(labelText: 'Descripción')),
              ],
              SwitchListTile(title: const Text('Activo'), value: active, onChanged: (v) => set(() => active = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final cents = price.text.trim().isEmpty ? 0 : Money.parse(price.text);
    if (name.text.trim().isEmpty || cents == null) {
      return showMessage(context, 'Revisa el nombre y el precio', error: true);
    }
    final app = AppScope.of(context);
    final saved = await attempt(
        context,
        () => app.repo.saveCatalog(table, item?.id, {
              'name': name.text.trim(),
              'active': active,
              if (isService) 'default_price': money(cents),
              if (isService) 'description': description.text.trim(),
            }),
        'Guardado');
    if (saved) await app.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items(AppScope.of(context));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton:
          FloatingActionButton(onPressed: () => _edit(context, null), child: const Icon(Icons.add)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
        for (final i in items)
          AppCard(
            padding: const EdgeInsets.all(4),
            child: ListTile(
              title: Text(i.name),
              subtitle: Text([
                if (i is ServiceItem) Money.format(i.price),
                i.active ? 'Activo' : 'Inactivo',
              ].join(' · ')),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _edit(context, i),
            ),
          ),
      ]),
    );
  }
}

class _ClinicForm extends StatefulWidget {
  const _ClinicForm();
  @override
  State<_ClinicForm> createState() => _ClinicFormState();
}

class _ClinicFormState extends State<_ClinicForm> {
  final _c = <String, TextEditingController>{};
  static const _labels = {
    'clinic_name': 'Nombre del consultorio', 'tax_id': 'RUC', 'address': 'Dirección',
    'phone': 'Teléfono', 'email': 'Correo', 'report_footer': 'Pie de los reportes',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isNotEmpty) return;
    final s = AppScope.of(context).settings;
    final values = [s?.name, s?.taxId, s?.address, s?.phone, s?.email, s?.footer];
    var i = 0;
    for (final key in _labels.keys) {
      _c[key] = TextEditingController(text: values[i++]);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Datos del consultorio')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final e in _labels.entries) ...[
            TextField(controller: _c[e.key], decoration: InputDecoration(labelText: e.value)),
            gap,
          ],
          BusyButton(
            label: 'Guardar',
            onPressed: () async {
              final app = AppScope.of(context);
              final ok = await attempt(context,
                  () => app.repo.saveSettings({for (final e in _c.entries) e.key: e.value.text.trim()}), 'Guardado');
              if (ok) await app.refresh();
            },
          ),
        ]),
      );
}
