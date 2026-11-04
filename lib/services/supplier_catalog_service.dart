import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/supplier_product.dart';

class SupplierCatalogService {
  final SupabaseClient _client;

  SupplierCatalogService(this._client);

  /// Catálogo activo del proveedor, ordenado por nombre de producto.
  Future<List<SupplierProduct>> list(String supplierId) async {
    final data = await _client
        .from('supplier_products')
        .select(
      'id, supplier_id, organization_id, product_id, unit_cost, '
          'supplier_sku, is_active, products(name, sku, unit_code)',
    )
        .eq('supplier_id', supplierId)
        .eq('is_active', true);

    final items = data
        .map<SupplierProduct>((row) => SupplierProduct.fromMap(row))
        .toList();

    items.sort(
          (a, b) =>
          a.productName.toLowerCase().compareTo(b.productName.toLowerCase()),
    );

    return items;
  }

  /// Productos activos de la organización que todavía no están en el catálogo.
  Future<List<Map<String, dynamic>>> listAvailableProducts({
    required String organizationId,
    required Set<String> excludeProductIds,
  }) async {
    final data = await _client
        .from('products')
        .select('id, sku, name, unit_code')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(data)
        .where((p) => !excludeProductIds.contains(p['id'].toString()))
        .toList();
  }

  /// Agrega (o reactiva, si estaba quitado) un producto en el catálogo.
  Future<void> add({
    required String organizationId,
    required String supplierId,
    required String productId,
    required double unitCost,
    String? supplierSku,
  }) async {
    await _client.from('supplier_products').upsert(
      {
        'organization_id': organizationId,
        'supplier_id': supplierId,
        'product_id': productId,
        'unit_cost': unitCost,
        'supplier_sku': _nullIfEmpty(supplierSku),
        'is_active': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'supplier_id,product_id',
    );
  }

  Future<void> update({
    required String id,
    required double unitCost,
    String? supplierSku,
  }) async {
    final updated = await _client
        .from('supplier_products')
        .update({
      'unit_cost': unitCost,
      'supplier_sku': _nullIfEmpty(supplierSku),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    })
        .eq('id', id)
        .select('id');

    if (updated.isEmpty) {
      throw Exception('No se pudo actualizar (permisos).');
    }
  }

  /// Quita el producto del catálogo (borrado lógico).
  Future<void> remove(String id) async {
    final updated = await _client
        .from('supplier_products')
        .update({
      'is_active': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    })
        .eq('id', id)
        .select('id');

    if (updated.isEmpty) {
      throw Exception('No se pudo quitar el producto (permisos).');
    }
  }

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}