// lib/services/product_audit_service.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/movement_audit_entry.dart';

/// Filtros de la auditoría general de una organización.
class AuditLogFilter {
  final String organizationId;
  final String? userId;
  final String? productId;
  final String? warehouseId;
  final AuditOperation? operation;
  final String search;
  final DateTime? from;
  final DateTime? toExclusive;

  const AuditLogFilter({
    required this.organizationId,
    this.userId,
    this.productId,
    this.warehouseId,
    this.operation,
    this.search = '',
    this.from,
    this.toExclusive,
  });
}

/// Historial de movimientos de un producto. Solo lectura.
class ProductAuditService {
  final SupabaseClient _client;

  ProductAuditService(this._client);

  /// [toExclusive]: límite superior exclusivo (ej. día siguiente a las 00:00).
  Future<List<MovementAuditEntry>> getHistory({
    required String productId,
    String? warehouseId,
    DateTime? from,
    DateTime? toExclusive,
  }) async {
    final response = await _client.rpc(
      'get_product_movement_history',
      params: {
        'p_product_id': productId,
        'p_warehouse_id': warehouseId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': toExclusive?.toUtc().toIso8601String(),
      },
    );

    return (response as List)
        .map((row) =>
        MovementAuditEntry.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  // ---------------------------------------------------------------------
  // AUDITORÍA GENERAL (toda la organización)
  // ---------------------------------------------------------------------

  Future<List<MovementAuditEntry>> getAuditLog(
      AuditLogFilter filter, {
        int limit = 100,
        int offset = 0,
      }) async {
    final response = await _client.rpc(
      'get_movement_audit_log',
      params: {
        'p_organization_id': filter.organizationId,
        'p_user_id': filter.userId,
        'p_product_id': filter.productId,
        'p_search': filter.search.isEmpty ? null : filter.search,
        'p_warehouse_id': filter.warehouseId,
        'p_operation': filter.operation?.name,
        'p_from': filter.from?.toUtc().toIso8601String(),
        'p_to': filter.toExclusive?.toUtc().toIso8601String(),
        'p_limit': limit,
        'p_offset': offset,
      },
    );

    return (response as List)
        .map((row) =>
        MovementAuditEntry.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Descarga todas las páginas (hasta [maxRows]) para exportar.
  Future<({List<MovementAuditEntry> rows, bool truncated})> fetchAllAuditLog(
      AuditLogFilter filter, {
        int maxRows = 10000,
      }) async {
    const pageSize = 500;
    final rows = <MovementAuditEntry>[];

    while (rows.length < maxRows) {
      final chunk = await getAuditLog(
        filter,
        limit: pageSize,
        offset: rows.length,
      );

      rows.addAll(chunk);

      if (chunk.length < pageSize) {
        return (rows: rows, truncated: false);
      }
    }

    return (rows: rows, truncated: true);
  }

  // ---------------------------------------------------------------------
  // CSV
  // ---------------------------------------------------------------------

  static String buildCsv(
      List<MovementAuditEntry> rows, {
        bool includeProduct = false,
      }) {
    final header = [
      'Fecha y hora',
      'Usuario',
      'Operación',
      if (includeProduct) 'Producto',
      if (includeProduct) 'SKU',
      'Cantidad',
      'Ubicación',
      'Estado',
      'Justificación',
      'ID movimiento',
    ];

    final buffer = StringBuffer()
      ..write(header.map(_cell).join(','))
      ..write('\r\n');

    for (final r in rows) {
      buffer
        ..write([
          _cell(r.formattedDateTime),
          _cell(r.userName),
          _cell(r.operation.label),
          if (includeProduct) _cell(r.productName ?? ''),
          if (includeProduct) _cell(r.productSku ?? ''),
          _number(r.signedQuantity),
          _cell(r.location),
          _cell(r.statusLabel),
          _cell(r.notes),
          _cell(r.id),
        ].join(','))
        ..write('\r\n');
    }

    return buffer.toString();
  }

  static String _number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// Escapa comillas y neutraliza fórmulas de Excel (=, +, -, @) en texto
  /// escrito por usuarios.
  static String _cell(String value) {
    var s = value;

    if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) {
      s = "'$s";
    }

    return '"${s.replaceAll('"', '""')}"';
  }
}