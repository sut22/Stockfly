// lib/screens/products/product_audit_screen.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_movement.dart';
import '../../models/movement_audit_entry.dart';
import '../../services/product_audit_service.dart';
import '../../services/store_service.dart';
import '../audit/audit_entry_card.dart';

/// Historial inmutable de movimientos de un producto (solo lectura).
class ProductAuditScreen extends StatefulWidget {
  final String productId;
  final String productName;
  final String productSku;
  final String organizationId;

  /// Si se indica, el historial inicia filtrado por ese almacén.
  final String? initialWarehouseId;

  const ProductAuditScreen({
    super.key,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.organizationId,
    this.initialWarehouseId,
  });

  @override
  State<ProductAuditScreen> createState() => _ProductAuditScreenState();
}

class _ProductAuditScreenState extends State<ProductAuditScreen> {
  late final ProductAuditService _service;
  late Future<List<MovementAuditEntry>> _future;

  List<MovementAuditEntry> _all = [];
  List<Map<String, dynamic>> _warehouses = [];

  String? _warehouseId;
  DateTimeRange? _range;
  AuditOperation? _operation;
  String? _userName;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();

    final client = Supabase.instance.client;
    _service = ProductAuditService(client);
    _warehouseId = widget.initialWarehouseId;
    _future = _load();
    _loadWarehouses();
  }

  Future<void> _loadWarehouses() async {
    try {
      final all = await StoreService(Supabase.instance.client).listWarehouses();
      if (!mounted) return;

      setState(() {
        _warehouses = all
            .where((w) =>
        w['organization_id']?.toString() == widget.organizationId)
            .toList();
      });
    } catch (_) {
      // Solo alimenta el filtro; no es crítico.
    }
  }

  Future<List<MovementAuditEntry>> _load() async {
    DateTime? from;
    DateTime? toExclusive;

    final range = _range;
    if (range != null) {
      from = DateTime(range.start.year, range.start.month, range.start.day);
      toExclusive = DateTime(range.end.year, range.end.month, range.end.day)
          .add(const Duration(days: 1));
    }

    final result = await _service.getHistory(
      productId: widget.productId,
      warehouseId: _warehouseId,
      from: from,
      toExclusive: toExclusive,
    );

    _all = result;

    if (_userName != null && !result.any((e) => e.userName == _userName)) {
      _userName = null;
    }

    return result;
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  List<MovementAuditEntry> get _filtered => _all.where((e) {
    final okOperation = _operation == null || e.operation == _operation;
    final okUser = _userName == null || e.userName == _userName;
    return okOperation && okUser;
  }).toList();

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _range,
    );

    if (picked == null || !mounted) return;

    _range = picked;
    _reload();
  }

  // ---------------------------------------------------------------------
  // EXPORTAR CSV
  // ---------------------------------------------------------------------

  Future<void> _export() async {
    final rows = _filtered;

    if (rows.isEmpty) {
      _showMessage('No hay movimientos para exportar.');
      return;
    }

    setState(() => _exporting = true);

    try {
      final csv = ProductAuditService.buildCsv(rows);
      final dir = await getTemporaryDirectory();

      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp = '${now.year}${two(now.month)}${two(now.day)}_'
          '${two(now.hour)}${two(now.minute)}';
      final safeSku =
      widget.productSku.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

      final file = File('${dir.path}/auditoria_${safeSku}_$stamp.csv');

      // BOM UTF-8 para que Excel lea bien las tildes y la ñ.
      await file.writeAsBytes(
        [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)],
        flush: true,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: 'Auditoría de movimientos - ${widget.productName}',
        ),
      );
    } catch (e) {
      _showMessage('No se pudo exportar: $e', color: AppTheme.red);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Historial de movimientos',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              widget.productName,
              style: const TextStyle(fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Exportar CSV',
            icon: _exporting
                ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.download_outlined),
            onPressed: _exporting ? null : _export,
          ),
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: Column(
        children: [
          _readOnlyBanner(),
          _filters(),
          Expanded(
            child: FutureBuilder<List<MovementAuditEntry>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return _errorView(snapshot.error!);
                }

                return _list();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _readOnlyBanner() {
    return Container(
      width: double.infinity,
      color: AppTheme.navy.withValues(alpha: 0.06),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 18, color: AppTheme.navy),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'SKU ${widget.productSku} · Registro de solo lectura: '
                  'los movimientos no se pueden editar ni borrar.',
              style: const TextStyle(fontSize: 13, color: AppTheme.navy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    final warehouseItems = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(
        value: null,
        child: Text('Todos los almacenes'),
      ),
      for (final w in _warehouses)
        DropdownMenuItem<String?>(
          value: w['id'].toString(),
          child: Text(w['name'].toString(), overflow: TextOverflow.ellipsis),
        ),
    ];

    // Evita el assert del dropdown mientras cargan los almacenes.
    if (_warehouseId != null &&
        !_warehouses.any((w) => w['id'].toString() == _warehouseId)) {
      warehouseItems.add(
        DropdownMenuItem<String?>(
          value: _warehouseId,
          child: const Text('Almacén seleccionado'),
        ),
      );
    }

    final users = _all.map((e) => e.userName).toSet().toList()..sort();

    String two(int n) => n.toString().padLeft(2, '0');
    String d(DateTime x) => '${two(x.day)}/${two(x.month)}/${x.year}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          DropdownButtonFormField<String?>(
            key: ValueKey('wh-$_warehouseId-${_warehouses.length}'),
            initialValue: _warehouseId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Almacén',
              prefixIcon: Icon(Icons.warehouse_outlined),
            ),
            items: warehouseItems,
            onChanged: (value) {
              _warehouseId = value;
              _reload();
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _range == null
                        ? 'Todas las fechas'
                        : '${d(_range!.start)} – ${d(_range!.end)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_range != null)
                IconButton(
                  tooltip: 'Quitar fechas',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _range = null;
                    _reload();
                  },
                ),
            ],
          ),
          if (users.length > 1) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              key: ValueKey('user-$_userName-${users.length}'),
              initialValue: _userName,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Usuario',
                prefixIcon: Icon(Icons.person_outline),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todos los usuarios'),
                ),
                for (final u in users)
                  DropdownMenuItem<String?>(
                    value: u,
                    child: Text(u, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _userName = value),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Todas'),
                    selected: _operation == null,
                    onSelected: (_) => setState(() => _operation = null),
                  ),
                ),
                for (final op in AuditOperation.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(op.label),
                      selected: _operation == op,
                      onSelected: (_) => setState(() => _operation = op),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorView(Object error) {
    final message = error is PostgrestException ? error.message : '$error';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'No se pudo cargar el historial.',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _reload, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }

  Widget _list() {
    final rows = _filtered;

    if (rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: () async {
          _reload();
          await _future;
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 100),
            Icon(Icons.history, size: 64, color: AppTheme.navy),
            SizedBox(height: 16),
            Center(
              child: Text(
                'No hay movimientos con estos filtros.',
                style: TextStyle(fontSize: 17),
              ),
            ),
          ],
        ),
      );
    }

    // Encabezado por día + movimientos.
    final items = <Object>[];
    String? lastDay;

    for (final e in rows) {
      final day = InventoryMovement.GetDateDay(e.createdAt);

      if (day != lastDay) {
        items.add(day);
        lastDay = day;
      }

      items.add(e);
    }

    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];

          if (item is String) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                item,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
            );
          }

          return AuditEntryCard(entry: item as MovementAuditEntry);
        },
      ),
    );
  }
}