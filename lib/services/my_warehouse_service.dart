
import 'package:supabase_flutter/supabase_flutter.dart';

class MyWarehouseService {
  final SupabaseClient _client;

  MyWarehouseService(this._client);

  Future<Map<String, dynamic>?> getMyWarehouse() async {
    final response = await _client.rpc(
      'get_my_warehouse',
    );

    final warehouses =
    List<Map<String, dynamic>>.from(response);

    if (warehouses.isEmpty) {
      return null;
    }

    return warehouses.first;
  }
}
