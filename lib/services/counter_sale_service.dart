import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/sale.dart';

class CounterSaleService {
  final SupabaseClient _client;

  CounterSaleService(this._client);

  Future<List<PosProduct>> getProducts(String storeId) async {
    final response = await _client.rpc(
      'get_pos_products',
      params: {'p_store_id': storeId},
    );

    return (response as List)
        .map((r) => PosProduct.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// Devuelve el id de la venta.
  Future<String> registerSale({
    required String storeId,
    required List<Map<String, dynamic>> items,
    required SalePayment payment,
    required String docType,
    double? amountReceived,
    String? customerDoc,
    String? customerName,
    String? notes,
  }) async {
    final response = await _client.rpc(
      'register_counter_sale',
      params: {
        'p_store_id': storeId,
        'p_items': items,
        'p_payment_method': payment.value,
        'p_amount_received': amountReceived,
        'p_doc_type': docType,
        'p_customer_doc_number': customerDoc,
        'p_customer_name': customerName,
        'p_notes': notes,
      },
    );

    final map = Map<String, dynamic>.from(response as Map);
    return map['sale_id'].toString();
  }

  /// Comprobante con detalle, cantidades devueltas e historial de devoluciones.
  Future<SaleReceipt> getReceipt(String saleId) async {
    final data = await _client.rpc(
      'get_sale_detail',
      params: {'p_sale_id': saleId},
    );

    return SaleReceipt.fromMap(Map<String, dynamic>.from(data as Map));
  }

  /// [toExclusive]: límite superior exclusivo (día siguiente a las 00:00).
  Future<List<SaleSummary>> getHistory({
    required String storeId,
    DateTime? from,
    DateTime? toExclusive,
    String? search,
    String? status,
    int limit = 50,
    int offset = 0,
  }) async {
    final response = await _client.rpc(
      'get_sales_history',
      params: {
        'p_store_id': storeId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': toExclusive?.toUtc().toIso8601String(),
        'p_search': (search == null || search.isEmpty) ? null : search,
        'p_status': status,
        'p_limit': limit,
        'p_offset': offset,
      },
    );

    return (response as List)
        .map((r) => SaleSummary.fromMap(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// [items] null = anular la venta completa.
  /// Con items: [{sale_item_id, quantity}] = devolución parcial.
  /// Devuelve el total reembolsado.
  Future<double> processReturn({
    required String saleId,
    required String reason,
    List<Map<String, dynamic>>? items,
  }) async {
    final response = await _client.rpc(
      'process_sale_return',
      params: {
        'p_sale_id': saleId,
        'p_items': items,
        'p_reason': reason,
      },
    );

    final map = Map<String, dynamic>.from(response as Map);
    return (map['refund_total'] as num?)?.toDouble() ?? 0;
  }

  static String friendlyError(Object e) =>
      e is PostgrestException ? e.message : e.toString();

  static bool isInsufficientStock(Object e) =>
      e is PostgrestException && e.message.contains('Stock insuficiente');
}