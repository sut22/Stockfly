/// Tienda (sala de ventas). Su stock sale del almacén vinculado.
class Store {
  final String id;
  final String organizationId;
  final String warehouseId;
  final String name;
  final String address;
  final bool isActive;

  const Store({
    required this.id,
    required this.organizationId,
    required this.warehouseId,
    required this.name,
    required this.address,
    required this.isActive,
  });

  factory Store.fromMap(Map<String, dynamic> map) {
    return Store(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String,
      warehouseId: map['warehouse_id'] as String,
      name: map['name'] as String? ?? '',
      address: map['address'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}

/// Fila de la consulta de anaquel (solo lectura).
class ShelfProduct {
  final String productId;
  final String sku;
  final String name;
  final String? categoryId;
  final String unitCode;
  final String? barcode;

  /// null = la tienda no tiene precio cargado para este producto.
  final double? salePrice;

  /// Existencias teóricas (inventory del almacén vinculado).
  final double stock;
  final bool hasPendingReport;

  const ShelfProduct({
    required this.productId,
    required this.sku,
    required this.name,
    required this.unitCode,
    required this.stock,
    required this.hasPendingReport,
    this.categoryId,
    this.barcode,
    this.salePrice,
  });

  factory ShelfProduct.fromMap(Map<String, dynamic> map) {
    return ShelfProduct(
      productId: map['product_id'] as String,
      sku: map['sku'] as String? ?? '',
      name: map['name'] as String? ?? '',
      categoryId: map['category_id'] as String?,
      unitCode: map['unit_code'] as String? ?? '',
      barcode: map['barcode'] as String?,
      salePrice: (map['sale_price'] as num?)?.toDouble(),
      stock: (map['stock'] as num?)?.toDouble() ?? 0,
      hasPendingReport: map['has_pending_report'] as bool? ?? false,
    );
  }
}

enum StockoutStatus { pending, attended }

class ShelfStockoutReport {
  final String id;
  final String storeId;
  final String storeName;
  final String productId;
  final String productName;
  final String productSku;
  final String reporterName;
  final String? notes;
  final StockoutStatus status;
  final DateTime createdAt;

  const ShelfStockoutReport({
    required this.id,
    required this.storeId,
    required this.storeName,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.reporterName,
    required this.status,
    required this.createdAt,
    this.notes,
  });

  factory ShelfStockoutReport.fromMap(Map<String, dynamic> map) {
    final product = map['products'] is Map ? map['products'] as Map : const {};
    final store = map['stores'] is Map ? map['stores'] as Map : const {};
    final reporter = map['reporter'] is Map ? map['reporter'] as Map : const {};

    return ShelfStockoutReport(
      id: map['id'] as String,
      storeId: map['store_id'] as String,
      storeName: store['name']?.toString() ?? 'Tienda',
      productId: map['product_id'] as String,
      productName: product['name']?.toString() ?? 'Producto',
      productSku: product['sku']?.toString() ?? '',
      reporterName: reporter['full_name']?.toString() ?? '',
      notes: map['notes'] as String?,
      status: map['status'] == 'attended'
          ? StockoutStatus.attended
          : StockoutStatus.pending,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    );
  }
}