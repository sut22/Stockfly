
import 'package:stockfly/models/inventory_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class InventoryService {
  final SupabaseClient _client;

  InventoryService(this._client);

  Future<List<InventoryItem>> getAvailableProducts({
    required String organizationId,
    required String warehouseId,
  }) async {
    final response = await _client.rpc(
      'get_available_products',
      params: {
        'p_organization_id': organizationId,
        'p_warehouse_id': warehouseId,
      },
    );

    // Map the raw JSON list into your Dart model class
    final List<dynamic> data = response as List<dynamic>;
    return data.map((json) => InventoryItem.fromMap(json)).toList();
  }



  /// Updates or inserts the inventory threshold and ideal amount for a product in a warehouse.
  Future<void> updateInventorySettings({
    required String organizationId,
    required String warehouseId,
    required String productId,
    required double idealAmount,
    required double alertThreshold,
  }) async {
    try {
      await _client.from('inventory').upsert(
        {
          'organization_id': organizationId,
          'warehouse_id': warehouseId,
          'product_id': productId,
          'ideal_amount': idealAmount,
          'alert_threshold': alertThreshold,
          // 'updated_at': DateTime.now().toIso8601String(), // Optional: if you have a timestamp column
        },
        onConflict: 'organization_id, warehouse_id, product_id', // Adjust to match your table's unique constraint / primary key
      );
    } catch (e) {
      throw Exception('Error updating inventory settings: $e');
    }
  }

  Future<void> saveOverride({
    required String organizationId,
    required String warehouseId,
    required String productId,
    required double newAmount,
    String? description,
    required int disputeId, required String reason,
  }) async {
    try {
      await _client.rpc(
        'override_inventory_count_warehouse',
        params: {
          'p_organization_id': organizationId,
          'p_warehouse_id': warehouseId,
          'p_product_id': productId,
          'p_new_amount': newAmount,
          'p_reason': description,
        },
      );
    } catch (e) {
      throw Exception('Error updating inventory count: $e');
    }

    await approveDispute ( disputeId ) ;
  }

  Future<void> approveDispute(int disputeId) async {
    try {
      await _client.rpc(
        'approve_dispute',
        params: {'dispute_id': disputeId},
      );
    } catch (e) {
      throw Exception('Error approving dispute: $e');
    }
  }



  Future<void> saveManualCount({
    required String organizationId,
    required String warehouseId,
    required String productId,
    required double newAmount,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'create_manual_count_entry',
        params: {
          'p_organization_id': organizationId,
          'p_warehouse_id': warehouseId,
          'p_product_id': productId,
          'p_counted_amount': newAmount,
          'p_reason': reason,
        },
      );
    } catch (e) {
      throw Exception('Error updating inventory count: $e');
    }
  }



  Future<int> getCountDisputesResume({
    required String organizationId,
    required String warehouseId,
  }) async {
    try {
      int output = await _client.rpc(
        'get_count_dispute_resume',
        params: {
          'p_organization_id': organizationId,
          'p_warehouse_id': warehouseId,
        },
      );
      return output ;
    } catch (e) {
      throw Exception('Error updating inventory count: $e');
    }
  }

}
