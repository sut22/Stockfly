class ProductCategory {
  final String id;
  final String name;

  /// null = categoría global (visible para todas las organizaciones).
  final String? organizationId;

  const ProductCategory({
    required this.id,
    required this.name,
    this.organizationId,
  });

  bool get isGlobal => organizationId == null;

  factory ProductCategory.fromMap(Map<String, dynamic> map) {
    return ProductCategory(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      organizationId: map['organization_id'] as String?,
    );
  }
}

class ProductUnit {
  final String code;
  final String name;

  const ProductUnit({
    required this.code,
    required this.name,
  });

  factory ProductUnit.fromMap(Map<String, dynamic> map) {
    return ProductUnit(
      code: map['code'] as String,
      name: map['name'] as String? ?? '',
    );
  }
}

/// Opción de una lista desplegable personalizada (ej. "Gloria").
class ProductFieldOption {
  final String id;
  final String fieldId;
  final String value;
  final bool isActive;

  const ProductFieldOption({
    required this.id,
    required this.fieldId,
    required this.value,
    required this.isActive,
  });

  factory ProductFieldOption.fromMap(Map<String, dynamic> map) {
    return ProductFieldOption(
      id: map['id'] as String,
      fieldId: map['field_id'] as String,
      value: map['value'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? true,
    );
  }
}

/// Campo personalizado definido por una organización (ej. "Marca").
/// Siempre es una lista desplegable.
class ProductFieldDefinition {
  final String id;
  final String organizationId;

  /// Identificador estable guardado en products.custom_fields (ej. "marca").
  final String key;
  final String label;
  final bool isRequired;
  final bool includeInSku;
  final bool isActive;
  final List<ProductFieldOption> options;

  /// null = el campo aplica a todas las categorías.
  final String? categoryId;

  const ProductFieldDefinition({
    required this.id,
    required this.organizationId,
    required this.key,
    required this.label,
    required this.isRequired,
    required this.includeInSku,
    required this.isActive,
    required this.options,
    this.categoryId,
  });

  factory ProductFieldDefinition.fromMap(
      Map<String, dynamic> map,
      List<ProductFieldOption> options,
      ) {
    return ProductFieldDefinition(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String,
      key: map['key'] as String,
      label: map['label'] as String? ?? '',
      isRequired: map['is_required'] as bool? ?? false,
      includeInSku: map['include_in_sku'] as bool? ?? false,
      isActive: map['is_active'] as bool? ?? true,
      options: options,
      categoryId: map['category_id'] as String?,
    );
  }
}

class Product {
  final String id;
  final String organizationId;
  final String sku;
  final String? barcode;
  final String name;
  final String? categoryId;
  final String unitCode;
  final bool isActive;
  final DateTime? createdAt;

  /// Valores de campos personalizados: {clave_del_campo: valor}.
  final Map<String, String> customFields;

  const Product({
    required this.id,
    required this.organizationId,
    required this.sku,
    required this.name,
    required this.unitCode,
    this.barcode,
    this.categoryId,
    this.isActive = true,
    this.createdAt,
    this.customFields = const {},
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    final createdAt = map['created_at'] as String?;

    final custom = <String, String>{};
    final raw = map['custom_fields'];

    if (raw is Map) {
      raw.forEach((key, value) {
        if (value != null && value.toString().isNotEmpty) {
          custom[key.toString()] = value.toString();
        }
      });
    }

    return Product(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String,
      sku: map['sku'] as String? ?? '',
      barcode: map['barcode'] as String?,
      name: map['name'] as String? ?? '',
      categoryId: map['category_id'] as String?,
      unitCode: map['unit_code'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? true,
      createdAt: createdAt == null ? null : DateTime.parse(createdAt),
      customFields: custom,
    );
  }
}