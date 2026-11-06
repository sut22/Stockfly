
import 'package:supabase_flutter/supabase_flutter.dart';

class InventorySummaryService {
  final SupabaseClient _client;

  InventorySummaryService(this._client);

  Future<List<Map<String, dynamic>>> getSummaryByCategory({
    String? organizationId,
    String? warehouseId,
  }) async {
    final response = await _client.rpc(
      'get_inventory_summary_by_category',
      params: {
        'p_organization_id': organizationId,
        'p_warehouse_id': warehouseId,
      },
    );

    return List<Map<String, dynamic>>.from(response);
  }




}
