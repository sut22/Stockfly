import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/inventory_movement.dart';

class InventoryMovementService {
  final SupabaseClient _client;

  InventoryMovementService(this._client);

  Future<List<InventoryMovement>> listMovements() async {
    final data = await _client
        .from('inventory_movements')
        .select()
        .order('created_at', ascending: false);

    return data
        .map<InventoryMovement>(
          (item) => InventoryMovement.fromMap(item),
    )
        .toList();
  }

  Future<void> createMovement({
    required String organizationId,
    required String productId,
    required MovementType type,
    required double quantity,
    String? notes,
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception(
        'No hay una sesión activa.',
      );
    }

    await _client.from('inventory_movements').insert({
      'organization_id': organizationId,
      'product_id': productId,
      'created_by': user.id,
      'movement_type': _typeValue(type),
      'quantity': quantity,
      'status': 'pending',
      'notes': notes?.trim().isEmpty == true
          ? null
          : notes?.trim(),
    });
  }

  Future < void > confirmMovement ( String movementId ) async {
    await _client
        .from ( 'inventory_movements' )
        .update ( { 'status': 'confirmed' } )
        .eq ( 'id', movementId ) ;
  }

  static String _typeValue(MovementType type) {
    switch (type) {
      case MovementType.entry:
        return 'entry';
      case MovementType.exit:
        return 'exit';
      case MovementType.waste:
        return 'waste';
    }
  }
}