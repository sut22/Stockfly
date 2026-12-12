enum MovementType {
  entry,
  exit,
  waste,
  override,
}

enum MovementStatus {
  pending,
  confirmed,
}

class InventoryMovement {
  final String id;
  final String organizationId;
  final String productId;
  final String? warehouseId;
  final String createdBy;
  final MovementType type;
  final double quantity;
  final MovementStatus status;

  /// Razón del movimiento (columna "notes").
  final String? notes;
  final DateTime createdAt;

  /// Movimientos con varios productos comparten el mismo groupId.
  final String? groupId;
  final String? subtypeCode;
  final String? customerName;
  final String? supplierName;

  const InventoryMovement({
    required this.id,
    required this.organizationId,
    required this.productId,
    this.warehouseId,
    required this.createdBy,
    required this.type,
    required this.quantity,
    required this.status,
    required this.createdAt,
    this.notes,
    this.groupId,
    this.subtypeCode,
    this.customerName,
    this.supplierName,
  });

  factory InventoryMovement.fromMap(
      Map<String, dynamic> map,
      ) {
    // Datos de la cabecera (si el movimiento pertenece a un grupo).
    final group = map['movement_groups'] is Map
        ? map['movement_groups'] as Map
        : const {};
    final customer =
    group['customers'] is Map ? group['customers'] as Map : const {};
    final supplier =
    group['suppliers'] is Map ? group['suppliers'] as Map : const {};

    return InventoryMovement(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String,
      productId: map['product_id'] as String,
      warehouseId: map['warehouse_id'] as String?,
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
      groupId: map['group_id'] as String?,
      subtypeCode: group['movement_subtype'] as String?,
      customerName: customer['name']?.toString(),
      supplierName: supplier['name']?.toString(),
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
      case 'override':
        return MovementType.override;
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

  // 20:05 | Lun 24 May 2026  (hora local del dispositivo)
  static String GetDateComplete(DateTime createAt) {
    final local = createAt.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    const weekdayNames = ["Lun", "Mar", "Mie", "Jue", "Vie", "Sab", "Dom"];
    const monthNames = [
      "Ene", "Feb", "Mar", "Abr", "May", "Jun",
      "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"
    ];

    // 20:05 | Lun 24 May 2026
    return '${two(d.hour)}:${two(d.minute)} | '
        '${weekdayNames[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]} ${d.year}';
  }

  /// dd/MM/yyyy HH:mm:ss en hora local (para auditoría).
  static String GetDateExact(DateTime createAt) {
    final d = createAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');

    return '${two(d.day)}/${two(d.month)}/${d.year} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  static String GetDateDay(DateTime createAt) {
    final localDate = createAt.toLocal();

    final int weekday = localDate.weekday;
    final int month = localDate.month;
    final int dayNumber = localDate.day;
    final int year = localDate.year;

    List<String> weekdayNames = [
      "", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"
    ];
    List<String> monthNames = [
      "", "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto",
      "Septiembre", "Octubre", "Noviembre", "Diciembre"
    ];

    return '${weekdayNames[weekday]} $dayNumber de ${monthNames[month]}, $year';
  }
}