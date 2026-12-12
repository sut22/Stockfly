import 'package:supabase_flutter/supabase_flutter.dart';

class PurchaseOrdersService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Órdenes de compra. Si se indica [warehouseId], solo las de ese almacén.
  Future<List<Map<String, dynamic>>> getPurchaseOrders({
    String? warehouseId,
  }) async {
    var query = _supabase.from('purchase_orders').select('''
          id,
          supplier_id,
          organization_id,
          warehouse_id,
          received_warehouse_id,
          status,
          total_amount,
          notes,
          created_at,
          received_at
        ''');

    // Las órdenes ya recibidas guardan su almacén en received_warehouse_id.
    if (warehouseId != null) {
      query = query.or(
        'received_warehouse_id.eq.$warehouseId,'
        'and(received_warehouse_id.is.null,'
        'warehouse_id.eq.$warehouseId)',
      );
    }

    final response = await query.order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  /// Detalle completo de una orden: cabecera, proveedor y productos.
  Future<Map<String, dynamic>> getPurchaseOrderDetail(String orderId) async {
    final order = await _supabase
        .from('purchase_orders')
        .select()
        .eq('id', orderId)
        .single();

    // PROVEEDOR
    Map<String, dynamic>? supplier;

    final supplierId = order['supplier_id']?.toString();

    if (supplierId != null) {
      supplier = await _supabase
          .from('suppliers')
          .select('id, name, ruc, contact_email, phone')
          .eq('id', supplierId)
          .maybeSingle();
    }

    // PRODUCTOS DE LA ORDEN
    final itemsResponse = await _supabase
        .from('purchase_order_items')
        .select(
          '*, products!purchase_order_items_product_id_fkey'
          '(name, sku, barcode, unit_code)',
        )
        .eq('purchase_order_id', orderId);

    final items = List<Map<String, dynamic>>.from(itemsResponse);

    // DOCUMENTO ORIGINAL IMPORTADO
    final sourceDocument = await _supabase
        .from('purchase_documents')
        .select(
          'id, document_number, document_type, '
          'source_format, original_file_name, '
          'file_path, issue_date, document_total, status',
        )
        .eq('purchase_order_id', orderId)
        .eq('organization_id', order['organization_id'])
        .eq('status', 'converted')
        .maybeSingle();

    return {
      'order': order,
      'supplier': supplier,
      'items': items,
      'source_document': sourceDocument,
    };
  }

  /// Cantidad de órdenes pendientes, opcionalmente filtradas por
  /// organización y/o almacén.
  Future<int> countPendingOrders({
    String? organizationId,
    String? warehouseId,
  }) async {
    var query = _supabase
        .from('purchase_orders')
        .select('id')
        .eq('status', 'pending');

    if (organizationId != null) {
      query = query.eq('organization_id', organizationId);
    }

    if (warehouseId != null) {
      query = query.eq('warehouse_id', warehouseId);
    }

    final response = await query;

    return (response as List).length;
  }

  Future<String> createPurchaseOrder({
    required String supplierId,
    required String warehouseId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    final response = await _supabase.rpc(
      'create_purchase_order',
      params: {
        'p_supplier_id': supplierId,
        'p_warehouse_id': warehouseId,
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

  /// Recibe la orden. El almacén lo define la propia orden; [warehouseId]
  /// solo es necesario en órdenes antiguas que no tienen almacén asignado.
  Future<String> receivePurchaseOrder({
    required String orderId,
    String? warehouseId,
  }) async {
    final response = await _supabase.rpc(
      'receive_purchase_order',
      params: {'p_order_id': orderId, 'p_warehouse_id': ?warehouseId},
    );

    if (response == null) {
      throw Exception('No se recibió la confirmación de recepción');
    }

    return response.toString();
  }
}
