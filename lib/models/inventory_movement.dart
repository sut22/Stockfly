enum MovementType {
  entry,
  exit,
  waste,
}

enum MovementStatus {
  pending,
  confirmed,
}

class InventoryMovement {
  final String id;
  final String organizationId;
  final String productId;
  final String createdBy;
  final MovementType type;
  final double quantity;
  final MovementStatus status;
  final String? notes;
  final DateTime createdAt;

  const InventoryMovement({
    required this.id,
    required this.organizationId,
    required this.productId,
    required this.createdBy,
    required this.type,
    required this.quantity,
    required this.status,
    required this.createdAt,
    this.notes,
  });

  factory InventoryMovement.fromMap(
      Map<String, dynamic> map,
      ) {
    return InventoryMovement(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String,
      productId: map['product_id'] as String,
      createdBy: map['created_by'] as String,
      type: _movementTypeFromString(
        map['movement_type'] as String,
      ),
      quantity: (map['quantity'] as num).toDouble(),
      status: _statusFromString(
        map['status'] as String,
      ),
      notes: map['notes'] as String?,
      createdAt: DateTime.parse(
        map['created_at'] as String,
      ),
    );
  }

  static MovementType _movementTypeFromString(
      String value,
      ) {
    switch (value) {
      case 'entry':
        return MovementType.entry;
      case 'exit':
        return MovementType.exit;
      case 'waste':
        return MovementType.waste;
      default:
        throw ArgumentError(
          'Tipo de movimiento no válido: $value',
        );
    }
  }

  static MovementStatus _statusFromString(
      String value,
      ) {
    switch (value) {
      case 'pending':
        return MovementStatus.pending;
      case 'confirmed':
        return MovementStatus.confirmed;
      default:
        throw ArgumentError(
          'Estado de movimiento no válido: $value',
        );
    }
  }
}