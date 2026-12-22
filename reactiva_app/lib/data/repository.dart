import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../core/request_key.dart';
import '../models/models.dart';

typedef DbRow = Map<String, dynamic>;

/// Única puerta de acceso a Supabase.
class Repository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<bool> isMember() async => await _db.rpc('is_member') == true;

  // ---------- Catálogos ----------
  Future<List<DbRow>> table(String name, {String order = 'name'}) async =>
      await _db.from(name).select().order(order, ascending: true);

  Future<ClinicSettings> settings() async =>
      ClinicSettings.fromMap(await _db.from('app_settings').select().single());

  Future<void> saveSettings(DbRow values) => _db.from('app_settings').update(values).eq('id', true);

  Future<void> saveCatalog(String table, String? id, DbRow values) async {
    if (id == null) {
      await _db.from(table).insert(values);
    } else {
      await _db.from(table).update(values).eq('id', id);
    }
  }

  // ---------- Libro y resúmenes ----------
  Future<List<LedgerEntry>> ledger(DateSpan span) async {
    const page = 1000;
    final out = <LedgerEntry>[];
    for (var start = 0;; start += page) {
      final rows = await _db
          .from('financial_transactions')
          .select()
          .gte('occurred_at', span.from.toIso8601String())
          .lt('occurred_at', span.to.toIso8601String())
          .order('occurred_at', ascending: false)
          .order('id')
          .range(start, start + page - 1);
      out.addAll(rows.map(LedgerEntry.fromMap));
      if (rows.length < page) return out;
    }
  }

  Future<List<LedgerEntry>> latest([int n = 5]) async {
    final rows = await _db
        .from('financial_transactions')
        .select()
        .order('created_at', ascending: false)
        .limit(n);
    return rows.map(LedgerEntry.fromMap).toList();
  }

  Future<List<Breakdown>> breakdown(String function, DateSpan span) async {
    final rows = await _db.rpc(function, params: {
      'p_from': span.from.toIso8601String(),
      'p_to': span.to.toIso8601String(),
    }) as List;
    return rows.map((e) => Breakdown.fromMap(e as DbRow)).toList();
  }

  Future<List<MonthPoint>> monthly(DateTime from) async {
    final rows = await _db.rpc('monthly_summary', params: {'p_from': from.toIso8601String()}) as List;
    return rows.map((e) => MonthPoint.fromMap(e as DbRow)).toList();
  }

  // ---------- Operaciones (atómicas en el servidor) ----------
  Future<void> call(String function, DbRow params) async {
    await _db.rpc(function, params: params);
  }

  // ---------- Detalles ----------
  Future<DbRow> detail(String kind, String id) async {
    switch (kind) {
      case 'service':
        return await _db
            .from('service_transactions')
            .select('*, payment_methods(name), service_transaction_items(*)')
            .eq('id', id)
            .single();
      case 'sale':
        return await _db
            .from('sales')
            .select('*, payment_methods(name), sale_items(*), sale_returns(*)')
            .eq('id', id)
            .single();
      case 'return':
        return await _db
            .from('sale_returns')
            .select('*, payment_methods(name), sale_return_items(*, sale_items(product_name))')
            .eq('id', id)
            .single();
      case 'expense':
        return await _db
            .from('expenses')
            .select('*, payment_methods(name), expense_categories(name)')
            .eq('id', id)
            .single();
      case 'purchase':
        return await _db
            .from('inventory_purchases')
            .select('*, payment_methods(name), inventory_purchase_items(*)')
            .eq('id', id)
            .single();
      default:
        return await _db.from('inventory_movements').select('*, products(name)').eq('id', id).single();
    }
  }

  Future<List<DbRow>> productMovements(String productId) async => await _db
      .from('inventory_movements')
      .select()
      .eq('product_id', productId)
      .order('created_at', ascending: false)
      .limit(100);

  // ---------- Archivos ----------
  Future<String> upload(String bucket, Uint8List bytes) async {
    final path = '${uuidV4()}.jpg';
    await _db.storage.from(bucket).uploadBinary(path, bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  final _urls = <String, Future<String>>{};
  Future<String> fileUrl(String bucket, String path) => _urls.putIfAbsent(
      '$bucket/$path', () => _db.storage.from(bucket).createSignedUrl(path, 60 * 60 * 12));
}

/// Parámetros en el formato que esperan las funciones SQL.
double money(int cents) => Money.toDb(cents);

String friendlyError(Object e) {
  if (e is PostgrestException) {
    if (e.code == '23505') return 'Ya existe un registro con ese nombre.';
    return e.message;
  }
  if (e is AuthException) return 'Clave incorrecta o cuenta no disponible.';
  if (e is StorageException) return 'No se pudo guardar el archivo: ${e.message}';
  return 'Sin conexión o error inesperado. Revisa internet y vuelve a intentar.';
}
