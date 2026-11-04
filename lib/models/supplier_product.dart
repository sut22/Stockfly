/// Producto del catálogo de un proveedor (producto interno + costo pactado).
class SupplierProduct {
  final String id;
  final String supplierId;
  final String organizationId;
  final String productId;
  final String productName;
  final String productSku;
  final String unitCode;
  final double unitCost;
  final String supplierSku;
  final bool isActive;

  const SupplierProduct({
    required this.id,
    required this.supplierId,
    required this.organizationId,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.unitCode,
    required this.unitCost,
    required this.supplierSku,
    required this.isActive,
  });

  factory SupplierProduct.fromMap(Map<String, dynamic> map) {
    final product = map['products'];
    final p = product is Map ? product : const {};

    return SupplierProduct(
      id: map['id'] as String,
      supplierId: map['supplier_id'] as String,
      organizationId: map['organization_id'] as String,
      productId: map['product_id'] as String,
      productName: p['name']?.toString() ?? 'Producto',
      productSku: p['sku']?.toString() ?? '',
      unitCode: p['unit_code']?.toString() ?? '',
      unitCost: (map['unit_cost'] as num).toDouble(),
      supplierSku: map['supplier_sku'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}