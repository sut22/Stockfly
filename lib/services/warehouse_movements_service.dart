
import 'package:supabase_flutter/supabase_flutter.dart';

class WarehouseMovementsService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> getWarehouses() async {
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
      throw Exception('El usuario no tiene organización asignada');
    }

    final response = await _supabase
        .from('warehouses')
        .select('id, name, location')
        .eq('organization_id', organizationId)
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
      throw Exception('El usuario no tiene organización asignada');
    }

    final response = await _supabase
        .from('products')
        .select('id, sku, name')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<String> registerMovement({
    required String productId,
    required String warehouseId,
    required String movementType,
    required double quantity,
    String? notes,
  }) async {
    final response = await _supabase.rpc(
      'register_warehouse_movement',
      params: {
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_movement_type': movementType,
        'p_quantity': quantity,
        'p_notes': notes,
      },
    );

    if (response == null) {
      throw Exception('No se recibió el ID del movimiento');
    }

    return response.toString();
  }
}
