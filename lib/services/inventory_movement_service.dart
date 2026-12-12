import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/inventory_movement.dart';

class InventoryMovementService {
  final SupabaseClient _client;

  InventoryMovementService(this._client);

  // ============================================================
  // CONSULTAR HISTORIAL DE MOVIMIENTOS
  // ============================================================

  Future<List<InventoryMovement>> listMovements() async {
    final response = await _client
        .from('inventory_movements')
        .select(
      '*, movement_groups(movement_subtype, customer_id, supplier_id, '
          'customers(name), suppliers(name))',
    )
        .order('created_at', ascending: false);

    return response
        .map((movement) => InventoryMovement.fromMap(movement))
        .toList();
  }

  // ============================================================
  // OBTENER NOMBRES DE ALMACENES
  // ============================================================

  Future<Map<String, String>> getWarehouseNames() async {
    final response = await _client
        .from('warehouses')
        .select('id, name');

    return Map<String, String>.fromEntries(
      response.map(
            (warehouse) => MapEntry(
          warehouse['id'] as String,
          warehouse['name'] as String,
        ),
      ),
    );
  }

  // ============================================================
  // QUIÉN REALIZÓ EL MOVIMIENTO
  // Solo sysadmin y jefe de planta reciben datos (lo valida el RPC).
  // ============================================================

  Future<Map<String, String>> getCreatorNames(Iterable<String> userIds) async {
    final ids = userIds.toSet().toList();

    if (ids.isEmpty) return {};

    final response = await _client.rpc(
      'get_movement_creator_names',
      params: {'p_user_ids': ids},
    );

    return {
      for (final row in (response as List))
        row['user_id'].toString(): row['full_name']?.toString() ?? '',
    };
  }
}