class InventoryItem {
  final int id;
  final String organizationId;
  final String productId;
  final double amount;
  final bool isActive;
  final double? alertThreshold;
  final double? idealAmount;
  final String warehouseId;

  InventoryItem({
    required this.id,
    required this.organizationId,
    required this.productId,
    required this.amount,
    required this.isActive,
    this.alertThreshold,
    this.idealAmount,
    required this.warehouseId,
  });

  factory InventoryItem.fromMap(Map<String, dynamic> map) {
    return InventoryItem(
      id: map['id'] is int ? map['id'] : int.parse(map['id'].toString()),
      organizationId: map['organization_id'] ?? '',
      productId: map['product_id'] ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      isActive: map['is_active'] ?? false,
      alertThreshold: (map['alert_threshold'] as num?)?.toDouble(),
      idealAmount: (map['ideal_amount'] as num?)?.toDouble(),
      warehouseId: map['warehouse_id'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'organization_id': organizationId,
      'product_id': productId,
      'amount': amount,
      'is_active': isActive,
      'alert_threshold': alertThreshold,
      'ideal_amount': idealAmount,
      'warehouse_id': warehouseId,
    };
  }
}