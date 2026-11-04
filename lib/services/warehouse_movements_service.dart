
import 'package:supabase_flutter/supabase_flutter.dart';

class WarehouseMovementsService {
  final SupabaseClient _supabase = Supabase.instance.client;


  Future<List<Map<String, dynamic>>> getWarehouses({
    String? organizationId,
  }) async {
    final userId = _supabase.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('Debes iniciar sesión');
    }

    final profile = await _supabase
        .from('profiles')
        .select('organization_id, role')
        .eq('id', userId)
        .single();

    final profileOrganizationId =
    profile['organization_id']?.toString();

    final role = profile['role']?.toString();

    if (profileOrganizationId == null) {
      throw Exception('El usuario no tiene organización asignada');
    }

    String targetOrganizationId = profileOrganizationId;

    if (role == 'sysadmin' && organizationId != null) {
      targetOrganizationId = organizationId;
    } else if (organizationId != null &&
        organizationId != profileOrganizationId) {
      throw Exception('No tienes permisos para esta organización');
    }

    final response = await _supabase
        .from('warehouses')
        .select('id, name, location')
        .eq('organization_id', targetOrganizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> getProducts({
    String? organizationId,
  }) async {
    final userId = _supabase.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('Debes iniciar sesión');
    }

    final profile = await _supabase
        .from('profiles')
        .select('organization_id, role')
        .eq('id', userId)
        .single();

    final profileOrganizationId =
    profile['organization_id']?.toString();

    final role = profile['role']?.toString();

    if (profileOrganizationId == null) {
      throw Exception('El usuario no tiene organización asignada');
    }

    String targetOrganizationId = profileOrganizationId;

    if (role == 'sysadmin' && organizationId != null) {
      targetOrganizationId = organizationId;
    } else if (organizationId != null &&
        organizationId != profileOrganizationId) {
      throw Exception('No tienes permisos para esta organización');
    }

    final response = await _supabase
        .from('products')
        .select('id, sku, name, category_id')
        .eq('organization_id', targetOrganizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> getCategories({
    String? organizationId,
  }) async {
    // Obtener los productos de la organización seleccionada.
    final products = await getProducts(
      organizationId: organizationId,
    );

    // Extraer los IDs de categorías sin duplicados.
    final categoryIds = products
        .map((product) => product['category_id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    // Si no existen productos con categoría, devolver lista vacía.
    if (categoryIds.isEmpty) {
      return [];
    }

    // Consultar únicamente las categorías utilizadas.
    final response = await _supabase
        .from('categories')
        .select('id, name')
        .inFilter('id', categoryIds)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<String> registerMovement({
    required String productId,
    required String warehouseId,
    required String movementType,
    required double quantity,
    String? notes,
    String? organizationId,
  }) async {
    final response = await _supabase.rpc(
      'register_warehouse_movement',
      params: {
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_movement_type': movementType,
        'p_quantity': quantity,
        'p_notes': notes,
        'p_organization_id': organizationId,
      },
    );

    if (response == null) {
      throw Exception('No se recibió el ID del movimiento');
    }

    return response.toString();
  }

}
