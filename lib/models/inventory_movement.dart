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
  final String? notes;
  final DateTime createdAt;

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
  });

  factory InventoryMovement.fromMap(
      Map<String, dynamic> map,
      ) {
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
      case 'override' :
          return MovementType.override ;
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

  static String GetDateComplete ( DateTime createAt )
  {
    final int weekday = createAt.weekday ;
    final int month = createAt.month ;
    final int dayNumber = createAt.day ;
    final int hour = createAt.hour ;
    final int minute = createAt.minute ;
    final int year = createAt.year ;

    List < String > weekdayNames = [ "Lun" , "Mar" , "Mie" , "Jue" , "Vie" , "Sab" , "Dom" ] ;
    List < String > monthNames = [ "Ene" , "Feb" , "Mar" , "Abr" , "May" , "Jun" , "Jul" , "Ago" , "Sep" , "Oct" , "Nov" , "Dic" ] ;

    //  20:50 | Lun 24 May 2026
    return '${ hour }:${ minute } | ${ weekdayNames [ weekday - 1 ] } ${ dayNumber } ${ monthNames [ month - 1 ] } ${ year }' ;
  }

  static String GetDateDay(DateTime createAt) {
    // Convert the UTC database time to the user's local device timezone
    final localDate = createAt.toLocal();

    final int weekday = localDate.weekday;
    final int month = localDate.month;
    final int dayNumber = localDate.day; // Removed the hazardous - 1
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