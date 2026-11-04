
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
        .select()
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
}
