import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shelf_models.dart';

/// Tiendas, precios por tienda y consulta de anaquel.
/// La RLS ya limita qué tiendas ve cada rol (admin: todas; resto: la suya).
class StoreService {
  final SupabaseClient _client;

  StoreService(this._client);

  Future<List<Store>> listStores() async {
    final data = await _client
        .from('stores')
        .select()
        .eq('is_active', true)
        .order('name');

    return data.map<Store>((row) => Store.fromMap(row)).toList();
  }

  /// Almacenes activos (id, name, organization_id) para vincular una tienda.
  Future<List<Map<String, dynamic>>> listWarehouses() async {
    final data = await _client
        .from('warehouses')
        .select('id, name, organization_id')
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(data);
  }

  Future<void> createStore({
    required String organizationId,
    required String warehouseId,
    required String name,
    String? address,
  }) async {
    final cleanAddress = address?.trim();

    await _client.from('stores').insert({
      'organization_id': organizationId,
      'warehouse_id': warehouseId,
      'name': name.trim(),
      'address':
      (cleanAddress == null || cleanAddress.isEmpty) ? null : cleanAddress,
    });
  }

  /// Productos de la tienda con precio y existencias teóricas (solo lectura).
  Future<List<ShelfProduct>> getShelfProducts(String storeId) async {
    final response = await _client.rpc(
      'get_store_shelf_products',
      params: {'p_store_id': storeId},
    );

    return (response as List)
        .map((row) => ShelfProduct.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<void> setPrice({
    required String storeId,
    required String productId,
    required double price,
  }) async {
    await _client.from('store_prices').upsert(
      {
        'store_id': storeId,
        'product_id': productId,
        'sale_price': price,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'store_id,product_id',
    );
  }

  static String friendlyError(Object e) {
    if (e is PostgrestException) return e.message;
    return e.toString();
  }

  /// 23505 = unique_violation
  static bool isUniqueViolation(Object error) {
    return error is PostgrestException && error.code == '23505';
  }
}