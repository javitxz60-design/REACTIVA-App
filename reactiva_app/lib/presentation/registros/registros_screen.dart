import 'package:flutter/material.dart';

import 'consulta_form.dart';
import 'gasto_form.dart';
import 'venta_form.dart';

class RegistrosScreen extends StatelessWidget {
  const RegistrosScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Registros'),
            bottom: const TabBar(tabs: [
              Tab(icon: Icon(Icons.healing_outlined), text: 'Consultas'),
              Tab(icon: Icon(Icons.shopping_bag_outlined), text: 'Ventas'),
              Tab(icon: Icon(Icons.payments_outlined), text: 'Gastos'),
            ]),
          ),
          body: const TabBarView(children: [ConsultaForm(), VentaForm(), GastoForm()]),
        ),
      );
}

/// Los accesos rápidos abren el mismo formulario en pantalla completa.
class FormPage extends StatelessWidget {
  const FormPage.service({super.key}) : kind = 0;
  const FormPage.sale({super.key}) : kind = 1;
  const FormPage.expense({super.key}) : kind = 2;
  final int kind;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    return Scaffold(
      appBar: AppBar(title: Text(['Registrar consulta', 'Registrar venta', 'Registrar gasto'][kind])),
      body: SafeArea(
        child: switch (kind) {
          0 => ConsultaForm(onSaved: close),
          1 => VentaForm(onSaved: close),
          _ => GastoForm(onSaved: close),
        },
      ),
    );
  }
}
