// lib/models/movement_audit_entry.dart

enum AuditOperation { purchase, sale, entry, exit, waste, adjustment }

extension AuditOperationExtension on AuditOperation {
  String get label {
    switch (this) {
      case AuditOperation.purchase:
        return 'Compra';
      case AuditOperation.sale:
        return 'Venta';
      case AuditOperation.entry:
        return 'Entrada';
      case AuditOperation.exit:
        return 'Salida';
      case AuditOperation.waste:
        return 'Merma';
      case AuditOperation.adjustment:
        return 'Ajuste';
    }
  }

  static AuditOperation parse(String value) {
    return AuditOperation.values.firstWhere(
          (o) => o.name == value,
      orElse: () => AuditOperation.adjustment,
    );
  }
}

/// Fila inmutable del historial de un producto.
class MovementAuditEntry {
  final String id;
  final DateTime createdAt; // hora local del dispositivo
  final AuditOperation operation;
  final double quantity;
  final String status;
  final String notes;
  final String? warehouseName;
  final String? storeName;
  final String userName;
  final String? userId;
  final String? productName;
  final String? productSku;

  const MovementAuditEntry({
    required this.id,
    required this.createdAt,
    required this.operation,
    required this.quantity,
    required this.status,
    required this.notes,
    required this.userName,
    this.warehouseName,
    this.storeName,
    this.userId,
    this.productName,
    this.productSku,
  });

  factory MovementAuditEntry.fromMap(Map<String, dynamic> map) {
    return MovementAuditEntry(
      id: map['id'].toString(),
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      operation: AuditOperationExtension.parse(
        map['operation'] as String? ?? '',
      ),
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? '',
      notes: (map['notes'] as String? ?? '').trim(),
      userName: map['user_name'] as String? ?? 'Usuario desconocido',
      warehouseName: map['warehouse_name'] as String?,
      storeName: map['store_name'] as String?,
      userId: map['user_id']?.toString(),
      productName: map['product_name'] as String?,
      productSku: map['product_sku'] as String?,
    );
  }

  /// Entradas/compras suman, salidas/ventas/mermas restan.
  /// En un ajuste se muestra la cantidad tal cual se registró.
  double get signedQuantity {
    switch (operation) {
      case AuditOperation.purchase:
      case AuditOperation.entry:
        return quantity;
      case AuditOperation.sale:
      case AuditOperation.exit:
      case AuditOperation.waste:
        return -quantity;
      case AuditOperation.adjustment:
        return quantity;
    }
  }

  /// Venta: ocurre en la tienda. Salida: sale del almacén y puede tener
  /// una tienda destino.
  String get location {
    if (operation == AuditOperation.sale) {
      return 'Tienda: ${storeName ?? '—'}';
    }
    if (storeName != null && warehouseName != null) {
      return 'Almacén: $warehouseName → Tienda: $storeName';
    }
    return warehouseName != null ? 'Almacén: $warehouseName' : 'Sin ubicación';
  }

  String get statusLabel => status == 'confirmed' ? 'Confirmado' : 'Pendiente';

  /// dd/MM/yyyy HH:mm:ss (hora local, con ceros).
  String get formattedDateTime => formatDateTime(createdAt);

  static String formatDateTime(DateTime date) {
    final d = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');

    return '${two(d.day)}/${two(d.month)}/${d.year} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }
}