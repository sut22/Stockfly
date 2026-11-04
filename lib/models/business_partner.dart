enum PartnerType {
  supplier,
  customer,
}

extension PartnerTypeExtension on PartnerType {
  /// Tabla de Supabase.
  String get table => this == PartnerType.supplier ? 'suppliers' : 'customers';

  String get singular =>
      this == PartnerType.supplier ? 'proveedor' : 'cliente';

  String get plural =>
      this == PartnerType.supplier ? 'proveedores' : 'clientes';

  String get pluralTitle =>
      this == PartnerType.supplier ? 'Proveedores' : 'Clientes';
}

/// Proveedor o cliente. "name" guarda la razón social.
class BusinessPartner {
  final String id;
  final String? organizationId;
  final String ruc;
  final String name;
  final String email;
  final String phone;
  final bool isActive;

  const BusinessPartner({
    required this.id,
    required this.organizationId,
    required this.ruc,
    required this.name,
    required this.email,
    required this.phone,
    required this.isActive,
  });

  factory BusinessPartner.fromMap(Map<String, dynamic> map) {
    return BusinessPartner(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String?,
      ruc: map['ruc'] as String? ?? '',
      name: map['name'] as String? ?? '',
      email: map['contact_email'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}