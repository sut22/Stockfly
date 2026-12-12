import 'inventory_movement.dart';

/// Con qué tercero se relaciona un subtipo.
enum SubtypePartner { none, customer, supplier }

class MovementSubtype {
  final String code;
  final String label;
  final MovementType type;
  final SubtypePartner partner;

  /// Si es true, la razón del movimiento es obligatoria.
  final bool reasonRequired;

  const MovementSubtype({
    required this.code,
    required this.label,
    required this.type,
    this.partner = SubtypePartner.none,
    this.reasonRequired = false,
  });
}

class MovementCatalog {
  MovementCatalog._();

  // Los códigos deben coincidir con el CHECK de movement_groups en SQL.
  static const List<MovementSubtype> subtypes = [
    // ENTRADAS
    MovementSubtype(
      code: 'purchase',
      label: 'Compra',
      type: MovementType.entry,
      partner: SubtypePartner.supplier,
    ),
    MovementSubtype(
      code: 'customer_return',
      label: 'Devolución de cliente',
      type: MovementType.entry,
      partner: SubtypePartner.customer,
    ),
    MovementSubtype(
      code: 'transfer_in',
      label: 'Transferencia recibida',
      type: MovementType.entry,
    ),
    MovementSubtype(
      code: 'entry_other',
      label: 'Otro',
      type: MovementType.entry,
      reasonRequired: true,
    ),

    // SALIDAS
    MovementSubtype(
      code: 'sale',
      label: 'Venta',
      type: MovementType.exit,
      partner: SubtypePartner.customer,
    ),
    MovementSubtype(
      code: 'supplier_return',
      label: 'Devolución a proveedor',
      type: MovementType.exit,
      partner: SubtypePartner.supplier,
    ),
    MovementSubtype(
      code: 'transfer_out',
      label: 'Transferencia enviada',
      type: MovementType.exit,
    ),
    MovementSubtype(
      code: 'exit_other',
      label: 'Otro',
      type: MovementType.exit,
      reasonRequired: true,
    ),

    // MERMAS (la razón es obligatoria siempre, ver reasonRequired())
    MovementSubtype(
      code: 'expiration',
      label: 'Vencimiento',
      type: MovementType.waste,
    ),
    MovementSubtype(
      code: 'damage',
      label: 'Daño',
      type: MovementType.waste,
    ),
    MovementSubtype(
      code: 'theft_loss',
      label: 'Robo / Pérdida',
      type: MovementType.waste,
    ),
    MovementSubtype(
      code: 'waste_other',
      label: 'Otro',
      type: MovementType.waste,
    ),
  ];

  static List<MovementSubtype> forType(MovementType type) =>
      subtypes.where((s) => s.type == type).toList();

  static MovementSubtype? byCode(String? code) {
    if (code == null) return null;
    for (final s in subtypes) {
      if (s.code == code) return s;
    }
    return null;
  }

  /// Merma y conteo manual siempre exigen razón; el resto depende del subtipo.
  /// Para cambiar las reglas, edita solo este método.
  static bool reasonRequired(MovementType type, MovementSubtype? subtype) {
    if (type == MovementType.waste || type == MovementType.override) {
      return true;
    }
    return subtype?.reasonRequired ?? false;
  }

  static bool hasSubtypes(MovementType type) => type != MovementType.override;

  /// Valor que espera la base de datos.
  static String typeValue(MovementType type) {
    switch (type) {
      case MovementType.entry:
        return 'entry';
      case MovementType.exit:
        return 'exit';
      case MovementType.waste:
        return 'waste';
      case MovementType.override:
        return 'override';
    }
  }

  static String typeLabel(MovementType type) {
    switch (type) {
      case MovementType.entry:
        return 'Entrada';
      case MovementType.exit:
        return 'Salida';
      case MovementType.waste:
        return 'Merma';
      case MovementType.override:
        return 'Conteo manual';
    }
  }
}