
import 'package:supabase_flutter/supabase_flutter.dart';

class PurchaseOrdersService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> getPurchaseOrders() async {
    final response = await _supabase
        .from('purchase_orders')
        .select('''
          id,
          supplier_id,
          status,
          total_amount,
          notes,
          created_at,
          received_at
        ''')
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  Future<String> createPurchaseOrder({
    required String supplierId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    final response = await _supabase.rpc(
      'create_purchase_order',
      params: {
        'p_supplier_id': supplierId,
        'p_items': items,
        'p_notes': notes,
      },
    );

    if (response == null) {
      throw Exception('No se recibió el ID de la orden creada');
    }

    return response.toString();
  }

  Future<List<Map<String, dynamic>>> getSuppliers() async {
    final response = await _supabase
        .from('suppliers')
        .select('id, name')
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }


  Future<List<Map<String, dynamic>>> getProducts() async {
    final userId = _supabase.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('Debes iniciar sesión');
    }

    final profile = await _supabase
        .from('profiles')
        .select('organization_id')
        .eq('id', userId)
        .single();

    final organizationId = profile['organization_id'];

    if (organizationId == null) {
      throw Exception('El usuario no tiene una organización asignada');
    }

    final response = await _supabase
        .from('products')
        .select('id, sku, name')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<String> receivePurchaseOrder({
    required String orderId,
    required String warehouseId,
  }) async {
    final response = await _supabase.rpc(
      'receive_purchase_order',
      params: {
        'p_order_id': orderId,
        'p_warehouse_id': warehouseId,
      },
    );

    if (response == null) {
      throw Exception(
        'No se recibió la confirmación de recepción',
      );
    }

    return response.toString();
  }


}
