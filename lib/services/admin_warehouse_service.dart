
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminWarehouseService {
  final SupabaseClient _client;

  AdminWarehouseService(this._client);

  Future<List<Map<String, dynamic>>> getWarehouseOptions() async {
    final response = await _client.rpc(
      'get_admin_warehouse_options',
    );

    return List<Map<String, dynamic>>.from(response);
  }
}
