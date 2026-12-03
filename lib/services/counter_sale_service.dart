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

  Future<SaleReceipt> getReceipt(String saleId) async {
    final data = await _client
        .from('sales')
        .select('*, sale_items(*), stores(name, address, issuer_name, issuer_ruc)')
        .eq('id', saleId)
        .single();

    return SaleReceipt.fromMap(data);
  }

  static String friendlyError(Object e) =>
      e is PostgrestException ? e.message : e.toString();

  static bool isInsufficientStock(Object e) =>
      e is PostgrestException && e.message.contains('Stock insuficiente');
}