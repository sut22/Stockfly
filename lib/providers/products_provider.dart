import 'package:flutter/foundation.dart';

import '../models/product.dart';
import '../services/product_service.dart';

class ProductsProvider extends ChangeNotifier {
  final ProductService service;

  ProductsProvider(this.service);

  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  List<ProductUnit> _units = [];
  List<ProductFieldDefinition> _fieldDefinitions = [];

  bool _isLoading = false;
  String? _error;

  List<Product> get products => _products;
  List<ProductCategory> get categories => _categories;
  List<ProductUnit> get units => _units;

  /// Todos los campos (activos e inactivos), en orden de creación.
  List<ProductFieldDefinition> get fieldDefinitions => _fieldDefinitions;

  bool get isLoading => _isLoading;
  String? get error => _error;

  String categoryName(String? id) {
    if (id == null) return 'Sin categoría';

    for (final category in _categories) {
      if (category.id == id) return category.name;
    }

    return 'Sin categoría';
  }

  String unitName(String code) {
    for (final unit in _units) {
      if (unit.code == code) return unit.name;
    }

    return code;
  }

  /// Campos activos de una organización, en orden de creación.
  /// Si el campo tiene categoría, solo aparece para esa categoría.
  /// Los campos sin categoría aparecen siempre.
  List<ProductFieldDefinition> activeFieldsFor(
    String? organizationId, {
    String? categoryId,
  }) {
    if (organizationId == null) return const [];

    return _fieldDefinitions
        .where(
          (f) =>
              f.isActive &&
              f.organizationId == organizationId &&
              (f.categoryId == null || f.categoryId == categoryId),
        )
        .toList();
  }

  List<String> customFieldLines(Product product) {
    final lines = <String>[];

    for (final field in _fieldDefinitions) {
      if (field.organizationId != product.organizationId) continue;

      final value = product.customFields[field.key];

      if (value != null && value.isNotEmpty) {
        lines.add('${field.label}: $value');
      }
    }

    return lines;
  }

  // CARGA DE DATOS

  Future<void> loadAll() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        service.listProducts(),
        service.listCategories(),
        service.listUnits(),
        service.listFieldDefinitions(),
      ]);

      _products = results[0] as List<Product>;
      _categories = results[1] as List<ProductCategory>;
      _units = results[2] as List<ProductUnit>;
      _fieldDefinitions = results[3] as List<ProductFieldDefinition>;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadCategories() async {
    try {
      _categories = await service.listCategories();
    } catch (e) {
      _error = e.toString();
    }

    notifyListeners();
  }

  Future<void> loadFieldDefinitions() async {
    try {
      _fieldDefinitions = await service.listFieldDefinitions();
    } catch (e) {
      _error = e.toString();
    }

    notifyListeners();
  }

  // PRODUCTOS

  /// Crea un nuevo producto y actualiza el listado.
  /// Lanza la excepción para que el formulario muestre el error concreto.
  Future<void> createProduct({
    required String organizationId,
    required String sku,
    required String name,
    required String categoryId,
    required String unitCode,
    String? photoPath,
    String? barcode,
    Map<String, String> customFields = const {},
  }) async {
    await service.createProduct(
      organizationId: organizationId,
      sku: sku,
      name: name,
      categoryId: categoryId,
      unitCode: unitCode,
      barcode: barcode,
      customFields: customFields,
      photoPath: photoPath,
    );

    await loadAll();
  }

  /// Actualiza un producto existente sin crear un duplicado.
  Future<void> updateProduct({
    required String id,
    required String organizationId,
    required String sku,
    required String name,
    required String categoryId,
    required String unitCode,
    String? barcode,
    Map<String, String> customFields = const {},
  }) async {
    await service.updateProduct(
      id: id,
      organizationId: organizationId,
      sku: sku,
      name: name,
      categoryId: categoryId,
      unitCode: unitCode,
      barcode: barcode,
      customFields: customFields,
    );

    await loadAll();
  }

  Future<void> deleteProducts(List<String> ids) async {
    await service.deleteProducts(ids);
    await loadAll();
  }

  // VARIANTES - HU-15

  /// Crea el grupo y todas sus variantes en una sola transacción.
  /// Lanza la excepción para que la pantalla muestre el error concreto.
  Future<void> createVariants({
    required String organizationId,
    required String name,
    required String categoryId,
    required String unitCode,
    required List<String> axes,
    required List<Map<String, dynamic>> variants,
  }) async {
    await service.createVariants(
      organizationId: organizationId,
      name: name,
      categoryId: categoryId,
      unitCode: unitCode,
      axes: axes,
      variants: variants,
    );

    await loadAll();
  }

  // CATEGORÍAS

  Future<void> createCategory({
    required String name,
    required String? organizationId,
  }) async {
    await service.createCategory(name: name, organizationId: organizationId);

    await loadCategories();
  }

  Future<void> renameCategory({
    required String id,
    required String name,
  }) async {
    await service.renameCategory(id: id, name: name);

    await loadCategories();
  }

  Future<void> deleteCategory(String id) async {
    await service.deleteCategory(id);
    await loadCategories();
  }

  // CAMPOS PERSONALIZADOS

  Future<void> createFieldDefinition({
    required String organizationId,
    required String label,
    required bool isRequired,
    required bool includeInSku,
    String? categoryId,
  }) async {
    await service.createFieldDefinition(
      organizationId: organizationId,
      label: label,
      isRequired: isRequired,
      includeInSku: includeInSku,
      categoryId: categoryId,
    );

    await loadFieldDefinitions();
  }

  Future<void> updateFieldDefinition({
    required String id,
    String? label,
    bool? isRequired,
    bool? includeInSku,
    bool? isActive,
  }) async {
    await service.updateFieldDefinition(
      id: id,
      label: label,
      isRequired: isRequired,
      includeInSku: includeInSku,
      isActive: isActive,
    );

    await loadFieldDefinitions();
  }

  Future<void> addFieldOption({
    required String fieldId,
    required String value,
  }) async {
    await service.addFieldOption(fieldId: fieldId, value: value);

    await loadFieldDefinitions();
  }

  Future<void> setFieldOptionActive({
    required String id,
    required bool isActive,
  }) async {
    await service.setFieldOptionActive(id: id, isActive: isActive);

    await loadFieldDefinitions();
  }
}
