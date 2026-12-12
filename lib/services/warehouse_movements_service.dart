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
        .select('organization_id, role, status')
        .eq('id', userId)
        .single();

    if (profile['status']?.toString() != 'active') {
      throw Exception('Usuario inactivo');
    }

    final profileOrganizationId = profile['organization_id']?.toString();

    final role = profile['role']?.toString();

    if (profileOrganizationId == null) {
      throw Exception(
        'El usuario no tiene organización asignada',
      );
    }

    String targetOrganizationId = profileOrganizationId;

    if (role == 'sysadmin') {
      if (organizationId != null) {
        targetOrganizationId = organizationId;
      }

      final response = await _supabase
          .from('warehouses')
          .select('id, name, location')
          .eq('organization_id', targetOrganizationId)
          .eq('is_active', true)
          .order('name');

      return List<Map<String, dynamic>>.from(response);
    }

    if (role != 'almacenero' && role != 'jefe_planta') {
      throw Exception('Rol no autorizado');
    }

    if (organizationId != null && organizationId != profileOrganizationId) {
      throw Exception(
        'No tienes permisos para esta organización',
      );
    }

    // Consultar el almacén asignado mediante RPC.
    final response = await _supabase.rpc(
      'get_my_warehouse',
    );

    final assignments = List<Map<String, dynamic>>.from(response as List);

    return assignments
        .where((warehouse) =>
    warehouse['organization_id']?.toString() ==
        profileOrganizationId)
        .map((warehouse) => <String, dynamic>{
      'id': warehouse['warehouse_id'],
      'name': warehouse['warehouse_name'],
      'location': null,
    })
        .toList();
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

    final profileOrganizationId = profile['organization_id']?.toString();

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
        .select('id, sku, name, category_id, unit_code')
        .eq('organization_id', targetOrganizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> getCategories({
    String? organizationId,
  }) async {
    final products = await getProducts(
      organizationId: organizationId,
    );

    final categoryIds = products
        .map((product) => product['category_id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (categoryIds.isEmpty) {
      return [];
    }

    final response = await _supabase
        .from('categories')
        .select('id, name')
        .inFilter('id', categoryIds)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  // Clientes activos de la organización (para ventas / devoluciones).
  Future<List<Map<String, dynamic>>> getCustomers({
    required String organizationId,
  }) async {
    final response = await _supabase
        .from('customers')
        .select('id, name')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  // Proveedores activos de la organización (para compras / devoluciones).
  Future<List<Map<String, dynamic>>> getSuppliers({
    required String organizationId,
  }) async {
    final response = await _supabase
        .from('suppliers')
        .select('id, name')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  /// Stock actual de un producto en un almacén (0 si aún no tiene registro).
  Future<double> getStock({
    required String warehouseId,
    required String productId,
  }) async {
    final data = await _supabase
        .from('inventory')
        .select('amount')
        .eq('warehouse_id', warehouseId)
        .eq('product_id', productId)
        .maybeSingle();

    return (data?['amount'] as num?)?.toDouble() ?? 0;
  }

  /// Movimiento de un solo producto (RPC original, se conserva).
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

  /// Movimiento con uno o varios productos, subtipo, cliente/proveedor
  /// y razón. [items]: [{'product_id': ..., 'quantity': ...}]
  Future<String> registerMovementGroup({
    required String warehouseId,
    required String movementType,
    required List<Map<String, dynamic>> items,
    String? subtype,
    String? customerId,
    String? supplierId,
    String? reason,
    String? organizationId,
  }) async {
    final response = await _supabase.rpc(
      'register_warehouse_movement_group',
      params: {
        'p_warehouse_id': warehouseId,
        'p_movement_type': movementType,
        'p_items': items,
        'p_subtype': subtype,
        'p_customer_id': customerId,
        'p_supplier_id': supplierId,
        'p_reason': reason,
        'p_organization_id': organizationId,
      },
    );

    if (response == null) {
      throw Exception('No se recibió el ID del movimiento');
    }

    return response.toString();
  }
}