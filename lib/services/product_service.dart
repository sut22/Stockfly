import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/product.dart';

class ProductService {
  final SupabaseClient _client;

  ProductService(this._client);

  // LECTURA

  Future<List<Product>> listProducts() async {
    final userId = _client.auth.currentUser?.id;

    if (userId == null) {
      throw Exception('Debes iniciar sesión.');
    }

    final profile = await _client
        .from('profiles')
        .select('organization_id, role')
        .eq('id', userId)
        .single();

    final organizationId = profile['organization_id'] as String?;
    final role = profile['role'] as String?;

    if (role == 'sysadmin') {
      final data = await _client
          .from('products')
          .select()
          .eq('is_active', true)
          .order('name');

      return data
          .map<Product>((item) => Product.fromMap(item))
          .toList();
    }

    if (organizationId == null) {
      throw Exception('El usuario no tiene organización asignada.');
    }

    final data = await _client
        .from('products')
        .select()
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return data
        .map<Product>((item) => Product.fromMap(item))
        .toList();
  }

  Future<List<ProductCategory>> listCategories() async {
    final data = await _client
        .from('categories')
        .select()
        .order('name');

    return data
        .map<ProductCategory>((item) => ProductCategory.fromMap(item))
        .toList();
  }

  Future<List<ProductUnit>> listUnits() async {
    final data = await _client
        .from('units')
        .select()
        .order('name');

    return data
        .map<ProductUnit>((item) => ProductUnit.fromMap(item))
        .toList();
  }

  // VALIDACIONES

  Future<bool> skuExists({
    required String organizationId,
    required String sku,
  }) async {
    final data = await _client
        .from('products')
        .select('id')
        .eq('organization_id', organizationId)
        .eq('sku', sku.trim().toUpperCase())
        .limit(1);

    return data.isNotEmpty;
  }

  // PRODUCTOS

  Future<void> deleteProducts(List<String> ids) async {
    if (ids.isEmpty) return;

    final updated = await _client
        .from('products')
        .update({
      'is_active': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    })
        .inFilter('id', ids)
        .select('id');

    // Si la RLS bloquea el UPDATE, Supabase no da error: simplemente no
    // actualiza filas. Lo detectamos aquí.
    if (updated.length != ids.length) {
      throw Exception('No se pudieron eliminar todos los productos (permisos).');
    }
  }

  // VARIANTES

  /// SKUs existentes de la organización que empiezan con alguno de los
  /// prefijos. Los prefijos solo contienen A-Z, 0-9 y "-", por eso es
  /// seguro armarlos dentro de .or().
  Future<List<String>> skusWithPrefixes(
      String organizationId,
      List<String> prefixes,
      ) async {
    if (prefixes.isEmpty) return [];

    final filter = prefixes.map((p) => 'sku.ilike.$p-%').join(',');

    final data = await _client
        .from('products')
        .select('sku')
        .eq('organization_id', organizationId)
        .or(filter);

    return data.map<String>((r) => r['sku'] as String).toList();
  }

  /// De la lista recibida, devuelve los SKU que ya existen.
  Future<Set<String>> existingSkus(
      String organizationId,
      List<String> skus,
      ) async {
    if (skus.isEmpty) return {};

    final data = await _client
        .from('products')
        .select('sku')
        .eq('organization_id', organizationId)
        .inFilter('sku', skus);

    return data
        .map<String>((r) => (r['sku'] as String).toUpperCase())
        .toSet();
  }

  /// De la lista recibida, devuelve los códigos de barras que ya existen.
  Future<Set<String>> existingBarcodes(List<String> codes) async {
    if (codes.isEmpty) return {};

    final data = await _client
        .from('products')
        .select('barcode')
        .inFilter('barcode', codes);

    return data.map<String>((r) => r['barcode'] as String).toSet();
  }

  Future<bool> groupNameExists(String organizationId, String name) async {
    // Escapa los comodines de ilike para comparar el nombre literal.
    final escaped = name
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');

    final data = await _client
        .from('product_groups')
        .select('id')
        .eq('organization_id', organizationId)
        .ilike('name', escaped)
        .limit(1);

    return data.isNotEmpty;
  }

  /// Crea el grupo y todas sus variantes en una sola transacción (RPC).
  Future<String> createVariants({
    required String organizationId,
    required String name,
    required String categoryId,
    required String unitCode,
    required List<String> axes,
    required List<Map<String, dynamic>> variants,
  }) async {
    final result = await _client.rpc('create_product_variants', params: {
      'p_organization_id': organizationId,
      'p_name': name,
      'p_category_id': categoryId,
      'p_unit_code': unitCode,
      'p_axes': axes,
      'p_variants': variants,
    });

    return result as String;
  }

  Future<void> createProduct({
    required String organizationId,
    required String sku,
    required String name,
    required String categoryId,
    required String unitCode,
    String? photoPath ,
    String? barcode,
    Map<String, String> customFields = const {},
  }) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('No hay una sesión activa.');
    }

    final cleanBarcode = barcode?.trim();

    await _client.from('products').insert({
      'organization_id': organizationId,
      'sku': sku.trim().toUpperCase(),
      'name': name.trim(),
      'barcode':
      (cleanBarcode == null || cleanBarcode.isEmpty) ? null : cleanBarcode,
      'category_id': categoryId,
      'unit_code': unitCode,
      'custom_fields': customFields,
      'created_by': user.id,
      'is_active': true,
      'photo_path': photoPath ,
    });
  }

  /// Actualiza un producto existente por su ID, sin insertar otra fila.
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
    final cleanBarcode = barcode?.trim();

    await _client.from('products').update({
      'organization_id': organizationId,
      'sku': sku.trim().toUpperCase(),
      'name': name.trim(),
      'barcode': (cleanBarcode == null || cleanBarcode.isEmpty)
          ? null
          : cleanBarcode,
      'category_id': categoryId,
      'unit_code': unitCode,
      'custom_fields': customFields,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  // CATEGORÍAS

  Future<void> createCategory({
    required String name,
    required String? organizationId,
  }) async {
    await _client.from('categories').insert({
      'name': name.trim(),
      'organization_id': organizationId,
    });
  }

  Future<void> renameCategory({
    required String id,
    required String name,
  }) async {
    await _client
        .from('categories')
        .update({'name': name.trim()})
        .eq('id', id);
  }

  Future<void> deleteCategory(String id) async {
    await _client.from('categories').delete().eq('id', id);
  }

  // CAMPOS PERSONALIZADOS

  Future<List<ProductFieldDefinition>> listFieldDefinitions() async {
    final definitions = await _client
        .from('product_field_definitions')
        .select()
        .order('created_at')
        .order('id');

    final options = await _client
        .from('product_field_options')
        .select()
        .order('value');

    final byField = <String, List<ProductFieldOption>>{};

    for (final row in options) {
      final option = ProductFieldOption.fromMap(row);
      byField.putIfAbsent(option.fieldId, () => []).add(option);
    }

    return definitions
        .map<ProductFieldDefinition>(
          (row) => ProductFieldDefinition.fromMap(
        row,
        byField[row['id'] as String] ?? const [],
      ),
    )
        .toList();
  }

  Future<void> createFieldDefinition({
    required String organizationId,
    required String label,
    required bool isRequired,
    required bool includeInSku,
    String? categoryId,
  }) async {
    await _client.from('product_field_definitions').insert({
      'organization_id': organizationId,
      'key': _slugify(label),
      'label': label.trim(),
      'is_required': isRequired,
      'include_in_sku': includeInSku,
      'category_id': categoryId,
    });
  }

  Future<void> updateFieldDefinition({
    required String id,
    String? label,
    bool? isRequired,
    bool? includeInSku,
    bool? isActive,
    String? photoPath ,
  }) async {
    final updates = <String, dynamic>{};

    if (label != null) updates['label'] = label.trim();
    if (isRequired != null) updates['is_required'] = isRequired;
    if (includeInSku != null) updates['include_in_sku'] = includeInSku;
    if (isActive != null) updates['is_active'] = isActive;
    if ( photoPath != null ) updates['photo_path'] = photoPath ;

    if (updates.isEmpty) return;

    await _client
        .from('product_field_definitions')
        .update(updates)
        .eq('id', id);
  }

  Future<void> addFieldOption({
    required String fieldId,
    required String value,
  }) async {
    await _client.from('product_field_options').insert({
      'field_id': fieldId,
      'value': value.trim(),
    });
  }

  Future<void> setFieldOptionActive({
    required String id,
    required bool isActive,
  }) async {
    await _client
        .from('product_field_options')
        .update({'is_active': isActive})
        .eq('id', id);
  }

  static String _slugify(String label) {
    final parts = label
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) => _clean(word).toLowerCase())
        .where((word) => word.isNotEmpty)
        .toList();

    return parts.isEmpty ? 'campo' : parts.join('_');
  }

  // GENERACIÓN DE SKU  →  CAT-[CAMPOS...]-NOM-UND-###

  Future<String> generateSku({
    required String organizationId,
    required String categoryName,
    required String productName,
    required String unitCode,
    List<String> extraValues = const [],
  }) async {
    final prefix = buildSkuPrefix(
      categoryName: categoryName,
      productName: productName,
      unitCode: unitCode,
      extraValues: extraValues,
    );

    // El prefijo solo contiene A-Z, 0-9 y "-"
    final data = await _client
        .from('products')
        .select('sku')
        .eq('organization_id', organizationId)
        .ilike('sku', '$prefix-%');

    final pattern = RegExp(
      '^${RegExp.escape(prefix)}-(\\d+)\$',
      caseSensitive: false,
    );

    var max = 0;

    for (final row in data) {
      final match = pattern.firstMatch(row['sku'] as String? ?? '');

      if (match != null) {
        final number = int.tryParse(match.group(1)!) ?? 0;
        if (number > max) max = number;
      }
    }

    return '$prefix-${(max + 1).toString().padLeft(3, '0')}';
  }

  static String buildSkuPrefix({
    required String categoryName,
    required String productName,
    required String unitCode,
    List<String> extraValues = const [],
  }) {
    final parts = <String>[_categoryPart(categoryName)];

    for (final value in extraValues) {
      final segment = _segment(value);
      if (segment.isNotEmpty) parts.add(segment);
    }

    parts.add(_namePart(productName));
    parts.add(_unitPart(unitCode));

    return parts.join('-');
  }

  /// Categoría: primeras 3 letras. "Abarrotes" → ABA
  static String _categoryPart(String category) {
    final clean = _clean(category);
    if (clean.isEmpty) return 'GEN';
    return clean.length > 3 ? clean.substring(0, 3) : clean;
  }

  /// Campo personalizado: primeras 3 letras. "Gloria" → GLO
  static String _segment(String value) {
    final clean = _clean(value);
    return clean.length > 3 ? clean.substring(0, 3) : clean;
  }

  /// Nombre: 3 primeras letras de la primera palabra sin números.
  /// "Arroz 1kg" → ARR, "1kg arroz" → ARR
  static String _namePart(String name) {
    final words = name.trim().split(RegExp(r'\s+'));

    for (final word in words) {
      final clean = _clean(word);

      if (clean.isNotEmpty && !RegExp(r'[0-9]').hasMatch(clean)) {
        return clean.length > 3 ? clean.substring(0, 3) : clean;
      }
    }

    final fallback = _clean(name);
    if (fallback.isEmpty) return 'PRD';
    return fallback.length > 3 ? fallback.substring(0, 3) : fallback;
  }

  /// Unidad: si tiene hasta 3 letras se usa tal cual (KG);
  /// si no, primera letra + consonantes. UNIDAD → UND, CAJA → CJ
  static String _unitPart(String code) {
    final clean = _clean(code);

    if (clean.isEmpty) return 'UND';
    if (clean.length <= 3) return clean;

    final buffer = StringBuffer(clean[0]);

    for (var i = 1; i < clean.length && buffer.length < 3; i++) {
      if (!'AEIOU'.contains(clean[i])) {
        buffer.write(clean[i]);
      }
    }

    return buffer.toString();
  }

  /// Quita tildes, pasa a mayúsculas y deja solo A-Z y 0-9.
  static String _clean(String value) {
    const from = 'ÁÀÂÄáàâäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÖóòôöÚÙÛÜúùûüÑñ';
    const to = 'AAAAaaaaEEEEeeeeIIIIiiiiOOOOooooUUUUuuuuNn';

    final buffer = StringBuffer();

    for (final char in value.split('')) {
      final index = from.indexOf(char);
      buffer.write(index >= 0 ? to[index] : char);
    }

    return buffer
        .toString()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  // ERRORES

  /// 23505 = unique_violation
  static bool isUniqueViolation(Object error) {
    return error is PostgrestException && error.code == '23505';
  }

  /// 23503 = foreign_key_violation
  static bool isForeignKeyViolation(Object error) {
    return error is PostgrestException && error.code == '23503';
  }

  static bool errorMentions(Object error, String text) {
    return error is PostgrestException &&
        error.message.toLowerCase().contains(text.toLowerCase());
  }
}