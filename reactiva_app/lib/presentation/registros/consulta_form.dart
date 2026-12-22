import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/request_key.dart';
import '../../data/repository.dart';
import '../../logic/app_data.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import 'form_fields.dart';

class ConsultaForm extends StatefulWidget {
  const ConsultaForm({super.key, this.onSaved});
  final VoidCallback? onSaved;
  @override
  State<ConsultaForm> createState() => _ConsultaFormState();
}

class _Line {
  _Line(this.service) : price = TextEditingController(text: Money.plain(service.price));
  final ServiceItem service;
  final TextEditingController price;
  int quantity = 1;
  int get total => (Money.parse(price.text) ?? 0) * quantity;
}

class _ConsultaFormState extends State<ConsultaForm> with AutomaticKeepAliveClientMixin {
  final _patient = TextEditingController();
  final _discount = TextEditingController();
  final _notes = TextEditingController();
  final _lines = <_Line>[];
  final _key = RequestKey();
  DateTime _date = today();
  String? _method;

  @override
  bool get wantKeepAlive => true;

  int get _subtotal => _lines.fold(0, (a, l) => a + l.total);

  Future<void> _save() async {
    final app = AppScope.of(context);
    final discount = _discount.text.trim().isEmpty ? 0 : Money.parse(_discount.text);
    String? problem;
    if (_lines.isEmpty) {
      problem = 'Agrega al menos un servicio';
    } else if (_lines.any((l) => Money.parse(l.price.text) == null)) {
      problem = 'Revisa los precios';
    } else if (discount == null || discount > _subtotal) {
      problem = 'El descuento no es válido';
    } else if (_method == null) {
      problem = 'Selecciona un método de pago';
    }
    if (problem != null) return showMessage(context, problem, error: true);
    final total = _subtotal - discount!;
    if (!await confirm(context, 'Guardar consulta', 'Total a registrar: ${Money.format(total)}')) return;
    if (!mounted) return;

    final params = <String, dynamic>{
      'p_method': _method,
      'p_patient': _patient.text.trim(),
      'p_discount': money(discount),
      'p_notes': _notes.text.trim(),
      'p_items': [
        for (final l in _lines)
          {'service_id': l.service.id, 'quantity': l.quantity, 'unit_price': money(Money.parse(l.price.text)!)}
      ],
    };
    final request = _key.forPayload([params, _date.toIso8601String()]);
    final ok = await attempt(
        context,
        () => app.repo.call('register_service',
            {...params, 'p_request': request, 'p_at': instantFor(_date).toIso8601String()}),
        'Consulta registrada');
    if (!ok || !mounted) return;
    app.refresh();
    setState(() {
      _lines.clear();
      _patient.clear();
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
    final services = AppScope.of(context).services.where((s) => s.active).toList();
    final discount = Money.parse(_discount.text) ?? 0;
    return ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _patient, decoration: const InputDecoration(labelText: 'Paciente (opcional)')),
      gap,
      for (final l in _lines)
        AppCard(
          key: ObjectKey(l),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(l.service.name, style: const TextStyle(fontWeight: FontWeight.w700))),
              IconButton(onPressed: () => setState(() => _lines.remove(l)), icon: const Icon(Icons.close)),
            ]),
            Row(children: [
              Expanded(child: MoneyField(controller: l.price, label: 'Precio', onChanged: () => setState(() {}))),
              IconButton(
                  onPressed: l.quantity > 1 ? () => setState(() => l.quantity--) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('${l.quantity}'),
              IconButton(onPressed: () => setState(() => l.quantity++), icon: const Icon(Icons.add_circle_outline)),
            ]),
          ]),
        ),
      OutlinedButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('Agregar servicio'),
        onPressed: () async {
          final s = await pickFrom<ServiceItem>(context, services, (s) => s.name, (s) => Money.format(s.price));
          if (s != null && mounted) setState(() => _lines.add(_Line(s)));
        },
      ),
      gap,
      MoneyField(controller: _discount, label: 'Descuento', onChanged: () => setState(() {})),
      gap,
      DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
      gap,
      MethodField(value: _method, onChanged: (v) => setState(() => _method = v)),
      gap,
      TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Observaciones')),
      gap,
      ValueRow('Total', Money.format(_subtotal - discount), bold: true),
      gap,
      BusyButton(label: 'Guardar consulta', onPressed: _save),
    ]);
  }
}
