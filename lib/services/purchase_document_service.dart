import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'purchase_document_parser.dart';
import 'warehouse_movements_service.dart';

class PurchaseDocumentService {
  final SupabaseClient _client = Supabase.instance.client;

  final PurchaseDocumentParser _parser = PurchaseDocumentParser();

  final WarehouseMovementsService _warehouseService =
      WarehouseMovementsService();

  static const String bucketName = 'PurchaseDocuments';

  // ==========================================
  // EXTRAER DOCUMENTO
  // ==========================================

  Map<String, dynamic> parseDocument({
    required Uint8List bytes,
    required String fileName,
  }) {
    return _parser.parseDocument(bytes: bytes, fileName: fileName);
  }

  // ==========================================
  // NORMALIZAR TEXTO
  // ==========================================

  String _normalizeText(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // ==========================================
  // CONVERTIR RESPUESTA JSON
  // ==========================================

  Map<String, dynamic> _asMap(dynamic response) {
    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }

    if (response is List && response.length == 1 && response.first is Map) {
      return Map<String, dynamic>.from(response.first as Map);
    }

    throw const FormatException('Supabase devolvió una respuesta inesperada.');
  }

  // ==========================================
  // OBTENER ALMACENES
  // ==========================================

  Future<List<Map<String, dynamic>>> getWarehouses() async {
    final response = await _warehouseService.getWarehouses();

    return response.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  // ==========================================
  // RESOLVER ALMACÉN POR NOMBRE
  // ==========================================

  Future<String> resolveWarehouseId(String warehouseName) async {
    final warehouses = await getWarehouses();

    final normalizedName = _normalizeText(warehouseName);

    final matches = warehouses.where((warehouse) {
      final name = warehouse['name']?.toString() ?? '';

      return _normalizeText(name) == normalizedName;
    }).toList();

    if (matches.isEmpty) {
      throw Exception('No se encontró el almacén "$warehouseName".');
    }

    if (matches.length > 1) {
      throw Exception(
        'Existe más de un almacén con el nombre '
        '"$warehouseName". Selecciona uno manualmente.',
      );
    }

    final id = matches.first['id']?.toString();

    if (id == null || id.isEmpty) {
      throw Exception('El almacén no tiene un identificador válido.');
    }

    return id;
  }

  // ==========================================
  // OBTENER PROVEEDORES ACTIVOS
  // ==========================================

  Future<List<Map<String, dynamic>>> getSuppliers() async {
    final response = await _client
        .from('suppliers')
        .select('id, name, ruc')
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  // ==========================================
  // OBTENER CATÁLOGO DE PRODUCTOS
  // ==========================================

  Future<List<Map<String, dynamic>>> getProducts() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión.');
    }

    final profile = await _client
        .from('profiles')
        .select('organization_id')
        .eq('id', user.id)
        .single();

    final organizationId = profile['organization_id'];

    if (organizationId == null) {
      throw Exception('El usuario no tiene una organización asignada.');
    }

    final response = await _client
        .from('products')
        .select('id, name, sku, barcode, unit_code')
        .eq('organization_id', organizationId)
        .eq('is_active', true)
        .order('name');

    return List<Map<String, dynamic>>.from(response);
  }

  // ==========================================
  // REGISTRAR DOCUMENTO IMPORTADO
  // ==========================================

  Future<Map<String, dynamic>> importDocument({
    required Uint8List bytes,
    required String fileName,
    String? warehouseId,
  }) async {
    // 1. Verificar sesión

    if (_client.auth.currentUser == null) {
      throw Exception('Debes iniciar sesión para importar documentos.');
    }

    // 2. Extraer información

    final parsed = parseDocument(bytes: bytes, fileName: fileName);

    // 3. Identificar formato

    final extension = fileName.split('.').last.toLowerCase();

    final String sourceFormat;
    final String extractionMethod;

    switch (extension) {
      case 'xlsx':
        sourceFormat = 'xlsx';
        extractionMethod = 'excel';
        break;

      case 'pdf':
        sourceFormat = 'pdf';
        extractionMethod = 'pdf_text';
        break;

      default:
        throw const FormatException('Formato de documento no compatible.');
    }

    // 4. Resolver almacén

    final resolvedWarehouseId =
        warehouseId ??
        await resolveWarehouseId(parsed['warehouse_name'].toString());

    // 5. Preparar payload

    final payload = Map<String, dynamic>.from(parsed);

    payload.remove('warehouse_name');

    payload['warehouse_id'] = resolvedWarehouseId;

    // 6. Registrar documento en Supabase

    final response = await _client.rpc(
      'import_purchase_document',
      params: {
        'p_payload': payload,
        'p_source_format': sourceFormat,
        'p_extraction_method': extractionMethod,
        'p_original_file_name': fileName,
      },
    );

    final imported = _asMap(response);

    final documentId = imported['document_id']?.toString();

    final filePath = imported['file_path']?.toString();

    if (documentId == null || documentId.isEmpty) {
      throw Exception('No se recibió el identificador del documento.');
    }

    // 7. Guardar documento original

    if (filePath == null || filePath.isEmpty) {
      throw PurchaseDocumentImportException(
        documentId: documentId,
        message: 'No se recibió la ruta del archivo.',
      );
    }

    try {
      await uploadOriginalFile(
        filePath: filePath,
        bytes: bytes,
        fileName: fileName,
      );
    } catch (error) {
      throw PurchaseDocumentImportException(
        documentId: documentId,
        filePath: filePath,
        message:
            'El documento fue registrado, pero no se '
            'pudo guardar el archivo original.',
        cause: error,
      );
    }

    // 8. Recuperar detalle completo

    try {
      return await getDocumentDetail(documentId);
    } catch (error) {
      throw PurchaseDocumentImportException(
        documentId: documentId,
        filePath: filePath,
        message:
            'El documento fue importado, pero no se '
            'pudo recuperar su detalle.',
        cause: error,
      );
    }
  }

  // ==========================================
  // SUBIR ARCHIVO ORIGINAL
  // ==========================================

  Future<void> uploadOriginalFile({
    required String filePath,
    required Uint8List bytes,
    required String fileName,
  }) async {
    _parser.validateFile(bytes);

    final extension = fileName.split('.').last.toLowerCase();

    final String contentType;

    switch (extension) {
      case 'xlsx':
        contentType =
            'application/vnd.openxmlformats-'
            'officedocument.spreadsheetml.sheet';
        break;

      case 'pdf':
        contentType = 'application/pdf';
        break;

      default:
        throw const FormatException('Formato de archivo no permitido.');
    }

    await _client.storage
        .from(bucketName)
        .uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
  }

  // ==========================================
  // RECUPERAR DOCUMENTO
  // ==========================================
  // ==========================================
  // LISTAR DOCUMENTOS PENDIENTES DE REVISIÓN
  // ==========================================

  Future<List<Map<String, dynamic>>> getPendingDocuments() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión.');
    }

    final profile = await _client
        .from('profiles')
        .select('organization_id')
        .eq('id', user.id)
        .single();

    final organizationId = profile['organization_id'];

    if (organizationId == null) {
      throw Exception('No tienes una organización asignada.');
    }

    final response = await _client
        .from('purchase_documents')
        .select(
          'id, document_number, document_type, '
          'supplier_name, supplier_ruc, issue_date, '
          'document_total, status, source_format, '
          'original_file_name, updated_at',
        )
        .eq('organization_id', organizationId)
        .inFilter('status', ['imported', 'needs_review', 'validated'])
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(response);
  }

  // ==========================================
  // BUSCAR DOCUMENTO PREVIAMENTE IMPORTADO
  // ==========================================

  Future<Map<String, dynamic>?> findExistingDocument(
    Map<String, dynamic> payload,
  ) async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw Exception('Debes iniciar sesión.');
    }

    final profile = await _client
        .from('profiles')
        .select('organization_id')
        .eq('id', user.id)
        .single();

    final supplier = Map<String, dynamic>.from(payload['supplier'] as Map);

    final response = await _client
        .from('purchase_documents')
        .select('id')
        .eq('organization_id', profile['organization_id'])
        .eq('supplier_ruc', supplier['ruc'].toString().trim())
        .eq(
          'document_type',
          payload['document_type'].toString().trim().toUpperCase(),
        )
        .eq(
          'document_number',
          payload['document_number'].toString().trim().toUpperCase(),
        )
        .maybeSingle();

    if (response == null) return null;

    return getDocumentDetail(response['id'].toString());
  }

  Future<Map<String, dynamic>> getDocumentDetail(String documentId) async {
    final response = await _client.rpc(
      'get_purchase_document_detail',
      params: {'p_document_id': documentId},
    );

    return _asMap(response);
  }

  // ==========================================
  // ACTUALIZAR CABECERA DEL DOCUMENTO
  // ==========================================

  Future<Map<String, dynamic>> updateDocumentHeader({
    required String documentId,
    required String expectedUpdatedAt,
    required String supplierId,
    required String warehouseId,
    required String documentType,
    required String documentNumber,
    required String issueDate,
    required double documentTotal,
    String? notes,
  }) async {
    await _client.rpc(
      'update_purchase_document_header',
      params: {
        'p_document_id': documentId,
        'p_expected_updated_at': expectedUpdatedAt,
        'p_supplier_id': supplierId,
        'p_warehouse_id': warehouseId,
        'p_document_type': documentType,
        'p_document_number': documentNumber,
        'p_issue_date': issueDate,
        'p_document_total': documentTotal,
        'p_notes': notes,
      },
    );

    return getDocumentDetail(documentId);
  }

  // ==========================================
  // ACTUALIZAR PRODUCTO DEL DOCUMENTO
  // ==========================================

  Future<Map<String, dynamic>> updateDocumentItem({
    required String documentId,
    required String itemId,
    required String expectedUpdatedAt,
    required String productId,
    required double quantity,
    required double unitCost,
    required String supplierSku,
    required bool productConfirmed,
    required bool supplierConfirmed,
    required bool supplierSkuConfirmed,
  }) async {
    if (!quantity.isFinite || quantity <= 0) {
      throw const FormatException('La cantidad debe ser mayor a cero.');
    }

    if (!unitCost.isFinite || unitCost < 0) {
      throw const FormatException('El costo unitario no es válido.');
    }

    await _client.rpc(
      'update_purchase_document_item',
      params: {
        'p_document_id': documentId,
        'p_item_id': itemId,
        'p_expected_updated_at': expectedUpdatedAt,
        'p_product_id': productId,
        'p_quantity': quantity,
        'p_unit_cost': unitCost,
        'p_supplier_sku': supplierSku.trim(),
        'p_product_confirmed': productConfirmed,
        'p_supplier_confirmed': supplierConfirmed,
        'p_supplier_sku_confirmed': supplierSkuConfirmed,
      },
    );

    return getDocumentDetail(documentId);
  }

  // ==========================================
  // VALIDAR DOCUMENTO COMPLETO
  // ==========================================

  Future<Map<String, dynamic>> validateDocument({
    required String documentId,
    required String expectedUpdatedAt,
    required bool totalConfirmed,
  }) async {
    await _client.rpc(
      'validate_purchase_document',
      params: {
        'p_document_id': documentId,
        'p_expected_updated_at': expectedUpdatedAt,
        'p_total_confirmed': totalConfirmed,
      },
    );

    return getDocumentDetail(documentId);
  }

  // ==========================================
  // CONVERTIR DOCUMENTO EN ORDEN DE COMPRA
  // ==========================================

  Future<Map<String, dynamic>> convertToPurchaseOrder({
    required String documentId,
    required String expectedUpdatedAt,
  }) async {
    final response = await _client.rpc(
      'convert_purchase_document_to_order',
      params: {
        'p_document_id': documentId,
        'p_expected_updated_at': expectedUpdatedAt,
      },
    );

    final result = _asMap(response);

    final purchaseOrderId = result['purchase_order_id']?.toString();

    if (purchaseOrderId == null || purchaseOrderId.isEmpty) {
      throw Exception('No se recibió el identificador de la orden.');
    }

    return result;
  }

  // ==========================================
  // GENERAR URL TEMPORAL DEL DOCUMENTO
  // ==========================================

  Future<String> getDocumentUrl(String filePath) async {
    return await _client.storage
        .from(bucketName)
        .createSignedUrl(filePath, 300);
  }

  // ==========================================
  // DESCARGAR DOCUMENTO ORIGINAL
  // ==========================================

  Future<Uint8List> downloadOriginalFile(String filePath) async {
    return await _client.storage.from(bucketName).download(filePath);
  }
}

// ==========================================
// ERROR DE IMPORTACIÓN PARCIAL
// ==========================================

class PurchaseDocumentImportException implements Exception {
  final String documentId;
  final String? filePath;
  final String message;
  final Object? cause;

  const PurchaseDocumentImportException({
    required this.documentId,
    required this.message,
    this.filePath,
    this.cause,
  });

  @override
  String toString() {
    return message;
  }
}
