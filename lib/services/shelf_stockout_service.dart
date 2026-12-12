import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shelf_models.dart';

/// Reportes de quiebre visual en anaquel.
/// Nunca escribe en inventory ni inventory_movements.
class ShelfStockoutService {
  final SupabaseClient _client;

  ShelfStockoutService(this._client);

  Future<String> report({
    required String storeId,
    required String productId,
    String? notes,
  }) async {
    final response = await _client.rpc(
      'report_shelf_stockout',
      params: {
        'p_store_id': storeId,
        'p_product_id': productId,
        'p_notes': notes,
      },
    );

    if (response == null) {
      throw Exception('No se recibió el ID del reporte.');
    }

    return response.toString();
  }

  Future<List<ShelfStockoutReport>> list({
    required StockoutStatus status,
    String? storeId,
  }) async {
    var query = _client
        .from('shelf_stockout_reports')
        .select(
      '*, products(name, sku), stores(name), '
          'reporter:profiles!shelf_stockout_reports_reported_by_fkey(full_name)',
    )
        .eq('status', status == StockoutStatus.pending ? 'pending' : 'attended');

    if (storeId != null) query = query.eq('store_id', storeId);

    final data = await query.order('created_at', ascending: false);

    return data
        .map<ShelfStockoutReport>((row) => ShelfStockoutReport.fromMap(row))
        .toList();
  }

  Future<int> countPending({String? storeId}) async {
    var query = _client
        .from('shelf_stockout_reports')
        .select('id')
        .eq('status', 'pending');

    if (storeId != null) query = query.eq('store_id', storeId);

    final data = await query;

    return (data as List).length;
  }

  Future<void> attend(String reportId) async {
    await _client.rpc(
      'attend_shelf_stockout',
      params: {'p_report_id': reportId},
    );
  }

  static String friendlyError(Object e) {
    if (e is PostgrestException) return e.message;
    return e.toString();
  }
}