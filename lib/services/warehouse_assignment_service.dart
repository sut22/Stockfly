import 'package:supabase_flutter/supabase_flutter.dart';

/// Asignación de almacén a usuarios (tabla user_warehouses, vía RPC).
class WarehouseAssignmentService {
  final SupabaseClient _client;

  WarehouseAssignmentService(this._client);

  /// userId -> warehouseId (el primero, igual que get_my_warehouse en la app).
  Future<Map<String, String>> listAssignments() async {
    final response = await _client.rpc('list_user_warehouses');

    final result = <String, String>{};

    for (final row in (response as List)) {
      result.putIfAbsent(
        row['user_id'].toString(),
            () => row['warehouse_id'].toString(),
      );
    }

    return result;
  }

  /// [warehouseId] null = quitar el almacén del usuario.
  Future<void> setWarehouse({
    required String userId,
    String? warehouseId,
  }) async {
    await _client.rpc(
      'set_user_warehouse',
      params: {
        'p_user_id': userId,
        'p_warehouse_id': warehouseId,
      },
    );
  }
}