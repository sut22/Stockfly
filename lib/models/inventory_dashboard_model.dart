double _number(dynamic value) {
  if (value is num) return value.toDouble();

  final parsed = double.tryParse(value.toString());

  if (parsed == null || !parsed.isFinite) {
    throw const FormatException('Valor numérico inválido');
  }

  return parsed;
}

double? _nullableNumber(dynamic value) {
  return value == null ? null : _number(value);
}

int _integer(dynamic value) {
  return _number(value).toInt();
}

Map<String, dynamic> _map(dynamic value) {
  return Map<String, dynamic>.from(value as Map);
}

// ============================================
// DASHBOARD GENERAL
// ============================================

class InventoryDashboard {
  final String organizationId;
  final String currency;
  final DateTime generatedAt;

  final DashboardPeriod period;
  final InventoryHistory history;
  final InventorySummary summary;

  final List<ProductSalesRanking> salesRanking;
  final List<ProductTurnover> turnoverRanking;
  final List<ProductValuation> valuationDetails;

  const InventoryDashboard({
    required this.organizationId,
    required this.currency,
    required this.generatedAt,
    required this.period,
    required this.history,
    required this.summary,
    required this.salesRanking,
    required this.turnoverRanking,
    required this.valuationDetails,
  });

  factory InventoryDashboard.fromJson(Map<String, dynamic> json) {
    return InventoryDashboard(
      organizationId: json['organization_id'] as String,
      currency: json['currency'] as String,
      generatedAt: DateTime.parse(json['generated_at'] as String),
      period: DashboardPeriod.fromJson(_map(json['period'])),
      history: InventoryHistory.fromJson(_map(json['history'])),
      summary: InventorySummary.fromJson(_map(json['summary'])),
      salesRanking: (json['sales_ranking'] as List)
          .map((item) => ProductSalesRanking.fromJson(_map(item)))
          .toList(),
      turnoverRanking: (json['turnover_ranking'] as List)
          .map((item) => ProductTurnover.fromJson(_map(item)))
          .toList(),
      valuationDetails: (json['valuation_details'] as List)
          .map((item) => ProductValuation.fromJson(_map(item)))
          .toList(),
    );
  }
}

// ============================================
// PERÍODO DEL REPORTE
// ============================================

class DashboardPeriod {
  final DateTime startDate;
  final DateTime endDate;
  final DateTime effectiveEnd;
  final String timezone;

  const DashboardPeriod({
    required this.startDate,
    required this.endDate,
    required this.effectiveEnd,
    required this.timezone,
  });

  factory DashboardPeriod.fromJson(Map<String, dynamic> json) {
    return DashboardPeriod(
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      effectiveEnd: DateTime.parse(json['effective_end'] as String),
      timezone: json['timezone'] as String,
    );
  }
}

// ============================================
// HISTORIAL DE INVENTARIO
// ============================================

class InventoryHistory {
  final bool isComplete;
  final DateTime? availableFrom;

  const InventoryHistory({
    required this.isComplete,
    required this.availableFrom,
  });

  factory InventoryHistory.fromJson(Map<String, dynamic> json) {
    return InventoryHistory(
      isComplete: json['is_complete'] == true,
      availableFrom: DateTime.tryParse(
        json['available_from']?.toString() ?? '',
      ),
    );
  }
}

// ============================================
// RESUMEN DE INVENTARIO
// ============================================

class InventorySummary {
  final int totalProducts;
  final int productsWithStock;
  final int productsWithoutStock;
  final int negativeStockProducts;

  final int productsWithCost;
  final int productsWithoutCost;

  final int valuedProducts;
  final int unvaluedProducts;

  final double? totalInventoryValue;
  final double? costCoveragePercentage;
  final double? valuationCoveragePercentage;

  final bool isValuationComplete;

  const InventorySummary({
    required this.totalProducts,
    required this.productsWithStock,
    required this.productsWithoutStock,
    required this.negativeStockProducts,
    required this.productsWithCost,
    required this.productsWithoutCost,
    required this.valuedProducts,
    required this.unvaluedProducts,
    required this.totalInventoryValue,
    required this.costCoveragePercentage,
    required this.valuationCoveragePercentage,
    required this.isValuationComplete,
  });

  factory InventorySummary.fromJson(Map<String, dynamic> json) {
    return InventorySummary(
      totalProducts: _integer(json['total_products']),
      productsWithStock: _integer(json['products_with_stock']),
      productsWithoutStock: _integer(json['products_without_stock']),
      negativeStockProducts: _integer(json['negative_stock_products']),
      productsWithCost: _integer(json['products_with_cost']),
      productsWithoutCost: _integer(json['products_without_cost']),
      valuedProducts: _integer(json['valued_products']),
      unvaluedProducts: _integer(json['unvalued_products']),
      totalInventoryValue: _nullableNumber(json['total_inventory_value']),
      costCoveragePercentage: _nullableNumber(json['cost_coverage_percentage']),
      valuationCoveragePercentage: _nullableNumber(
        json['valuation_coverage_percentage'],
      ),
      isValuationComplete: json['is_valuation_complete'] == true,
    );
  }
}

// ============================================
// RANKING DE VENTAS
// ============================================

class ProductSalesRanking {
  final String productId;
  final String productName;
  final String sku;
  final String unitCode;

  final double grossSales;
  final double returnedQuantity;
  final double netSales;
  final double appNetSales;
  final double onlineNetSales;

  const ProductSalesRanking({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitCode,
    required this.grossSales,
    required this.returnedQuantity,
    required this.netSales,
    required this.appNetSales,
    required this.onlineNetSales,
  });

  factory ProductSalesRanking.fromJson(Map<String, dynamic> json) {
    return ProductSalesRanking(
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      sku: json['sku'] as String,
      unitCode: json['unit_code'] as String,
      grossSales: _number(json['gross_sales']),
      returnedQuantity: _number(json['returned_quantity']),
      netSales: _number(json['net_sales']),
      appNetSales: _number(json['app_net_sales']),
      onlineNetSales: _number(json['online_net_sales']),
    );
  }
}

// ============================================
// ROTACIÓN DE INVENTARIO
// ============================================

class ProductTurnover {
  final String productId;
  final String productName;
  final String sku;
  final String unitCode;

  final double netSales;
  final double currentStock;

  final double? averageStock;
  final double? turnoverRate;
  final double? acquisitionCost;
  final double? inventoryValue;

  final bool historyComplete;
  final String rotationStatus;

  const ProductTurnover({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitCode,
    required this.netSales,
    required this.currentStock,
    required this.averageStock,
    required this.turnoverRate,
    required this.acquisitionCost,
    required this.inventoryValue,
    required this.historyComplete,
    required this.rotationStatus,
  });

  bool get hasCalculatedRotation => historyComplete && turnoverRate != null;

  factory ProductTurnover.fromJson(Map<String, dynamic> json) {
    return ProductTurnover(
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      sku: json['sku'] as String,
      unitCode: json['unit_code'] as String,
      netSales: _number(json['net_sales']),
      currentStock: _number(json['current_stock']),
      averageStock: _nullableNumber(json['average_stock']),
      turnoverRate: _nullableNumber(json['turnover_rate']),
      acquisitionCost: _nullableNumber(json['acquisition_cost']),
      inventoryValue: _nullableNumber(json['inventory_value']),
      historyComplete: json['history_complete'] == true,
      rotationStatus: json['rotation_status'] as String,
    );
  }
}

// ============================================
// VALORIZACIÓN DE INVENTARIO
// ============================================

class ProductValuation {
  final String productId;
  final String productName;
  final String sku;
  final String unitCode;

  final String? barcode;
  final String? photoPath;
  final String? categoryId;

  final double currentStock;
  final int warehouseCount;

  final double? acquisitionCost;
  final double? inventoryValue;

  final String? lastSupplierId;
  final DateTime? lastPurchaseAt;

  final bool hasAcquisitionCost;
  final String valuationStatus;

  const ProductValuation({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitCode,
    required this.barcode,
    required this.photoPath,
    required this.categoryId,
    required this.currentStock,
    required this.warehouseCount,
    required this.acquisitionCost,
    required this.inventoryValue,
    required this.lastSupplierId,
    required this.lastPurchaseAt,
    required this.hasAcquisitionCost,
    required this.valuationStatus,
  });

  factory ProductValuation.fromJson(Map<String, dynamic> json) {
    return ProductValuation(
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      sku: json['sku'] as String,
      unitCode: json['unit_code'] as String,
      barcode: json['barcode']?.toString(),
      photoPath: json['photo_path']?.toString(),
      categoryId: json['category_id']?.toString(),
      currentStock: _number(json['current_stock']),
      warehouseCount: _integer(json['warehouse_count']),
      acquisitionCost: _nullableNumber(json['acquisition_cost']),
      inventoryValue: _nullableNumber(json['inventory_value']),
      lastSupplierId: json['last_supplier_id']?.toString(),
      lastPurchaseAt: DateTime.tryParse(
        json['last_purchase_at']?.toString() ?? '',
      ),
      hasAcquisitionCost: json['has_acquisition_cost'] == true,
      valuationStatus: json['valuation_status'] as String,
    );
  }
}
