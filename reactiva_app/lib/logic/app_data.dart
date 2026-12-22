import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/repository.dart';
import '../models/models.dart';

/// Estado compartido: catálogos y una "versión" que cambia cuando cambian los datos,
/// en este teléfono o en otro (Supabase Realtime).
class AppData extends ChangeNotifier {
  final repo = Repository();

  List<ServiceItem> services = [];
  List<Product> products = [];
  List<Named> methods = [], productCategories = [], expenseCategories = [];
  ClinicSettings? settings;
  int version = 0;
  String? error;
  bool loading = true;

  RealtimeChannel? _channel;
  Timer? _debounce;
  bool _disposed = false;

  List<Product> get lowStock => products.where((p) => p.lowStock).toList();

  Future<void> start() async {
    var channel = Supabase.instance.client.channel('reactiva-cambios');
    for (final t in [
      'financial_transactions', 'products', 'services', 'payment_methods',
      'product_categories', 'expense_categories', 'app_settings',
    ]) {
      channel = channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: t,
          callback: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 500), refresh);
          });
    }
    _channel = channel..subscribe();
    await refresh();
  }

  Future<void> refresh() async {
    try {
      final r = await Future.wait([
        repo.table('services'),
        repo.table('products'),
        repo.table('payment_methods', order: 'created_at'),
        repo.table('product_categories'),
        repo.table('expense_categories'),
      ]);
      final s = await repo.settings();
      services = r[0].map(ServiceItem.fromMap).toList();
      products = r[1].map(Product.fromMap).toList();
      methods = r[2].map(Named.fromMap).toList();
      productCategories = r[3].map(Named.fromMap).toList();
      expenseCategories = r[4].map(Named.fromMap).toList();
      settings = s;
      error = null;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    version++;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    final c = _channel;
    if (c != null) Supabase.instance.client.removeChannel(c);
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppData> {
  const AppScope({super.key, required AppData data, required super.child}) : super(notifier: data);
  static AppData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
