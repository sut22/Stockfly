// lib/screens/audit/movement_audit_log_screen.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../models/movement_audit_entry.dart';
import '../../services/product_audit_service.dart';
import '../../services/profile_service.dart';
import '../../services/store_service.dart';
import 'audit_entry_card.dart';

/// Auditoría general (solo lectura) de los movimientos de una organización.
/// La organización se elige en el Inicio y llega por parámetro.
class MovementAuditLogScreen extends StatefulWidget {
  final String organizationId;
  final String? organizationName;

  /// Si se indica, inicia filtrado por ese almacén.
  final String? initialWarehouseId;

  const MovementAuditLogScreen({
    super.key,
    required this.organizationId,
    this.organizationName,
    this.initialWarehouseId,
  });

  @override
  State<MovementAuditLogScreen> createState() => _MovementAuditLogScreenState();
}

class _MovementAuditLogScreenState extends State<MovementAuditLogScreen> {
  static const int _pageSize = 100;

  late final ProductAuditService _service;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  List<MovementAuditEntry> _rows = [];
  List<AppProfile> _users = [];
  List<Map<String, dynamic>> _warehouses = [];

  String? _userId;
  String? _warehouseId;
  DateTimeRange? _range;
  AuditOperation? _operation;
  String _search = '';

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _exporting = false;
  String? _error;
  int _token = 0;

  @override
  void initState() {
    super.initState();

    _service = ProductAuditService(Supabase.instance.client);
    _warehouseId = widget.initialWarehouseId;

    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        _loadMore();
      }
    });

    _loadFilterOptions();
    _loadFirst();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // DATOS
  // ---------------------------------------------------------------------

  Future<void> _loadFilterOptions() async {
    final client = Supabase.instance.client;

    try {
      final profiles = await ProfileService(client).listProfiles();
      if (!mounted) return;

      setState(() {
        _users = profiles
            .where((p) => p.organizationId == widget.organizationId)
            .toList();
      });
    } catch (_) {
      // Solo alimenta el filtro; no es crítico.
    }

    try {
      final all = await StoreService(client).listWarehouses();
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

  AuditLogFilter _filter() {
    DateTime? from;
    DateTime? toExclusive;

    final range = _range;
    if (range != null) {
      from = DateTime(range.start.year, range.start.month, range.start.day);
      toExclusive = DateTime(range.end.year, range.end.month, range.end.day)
          .add(const Duration(days: 1));
    }

    return AuditLogFilter(
      organizationId: widget.organizationId,
      userId: _userId,
      warehouseId: _warehouseId,
      operation: _operation,
      search: _search,
      from: from,
      toExclusive: toExclusive,
    );
  }

  String _friendly(Object e) => e is PostgrestException ? e.message : '$e';

  Future<void> _loadFirst() async {
    final token = ++_token;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final page = await _service.getAuditLog(
        _filter(),
        limit: _pageSize,
        offset: 0,
      );

      if (!mounted || token != _token) return;

      setState(() {
        _rows = page;
        _hasMore = page.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;

      setState(() {
        _loading = false;
        _error = _friendly(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;

    final token = _token;
    setState(() => _loadingMore = true);

    try {
      final page = await _service.getAuditLog(
        _filter(),
        limit: _pageSize,
        offset: _rows.length,
      );

      if (!mounted || token != _token) return;

      setState(() {
        _rows = [..._rows, ...page];
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;

      setState(() => _loadingMore = false);
      _showMessage('No se pudieron cargar más movimientos: ${_friendly(e)}',
          color: AppTheme.red);
    }
  }

  /// Aplica un cambio de filtro y recarga desde la primera página.
  void _apply(VoidCallback change) {
    change();
    _loadFirst();
  }

  void _onSearchChanged(String value) {
    setState(() {}); // actualiza el botón de limpiar
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      _apply(() => _search = value.trim());
    });
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );

    if (picked == null || !mounted) return;
    _apply(() => _range = picked);
  }

  // ---------------------------------------------------------------------
  // EXPORTAR CSV (todas las páginas que cumplan los filtros)
  // ---------------------------------------------------------------------

  Future<void> _export() async {
    if (_rows.isEmpty) {
      _showMessage('No hay movimientos para exportar.');
      return;
    }

    setState(() => _exporting = true);

    try {
      final result = await _service.fetchAllAuditLog(_filter());
      final csv = ProductAuditService.buildCsv(
        result.rows,
        includeProduct: true,
      );

      final dir = await getTemporaryDirectory();

      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp = '${now.year}${two(now.month)}${two(now.day)}_'
          '${two(now.hour)}${two(now.minute)}';

      final file = File('${dir.path}/auditoria_movimientos_$stamp.csv');

      // BOM UTF-8 para que Excel lea bien las tildes y la ñ.
      await file.writeAsBytes(
        [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)],
        flush: true,
      );

      if (result.truncated) {
        _showMessage(
          'Se exportaron los primeros ${result.rows.length} movimientos. '
              'Acota los filtros para el resto.',
        );
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: 'Auditoría de movimientos',
        ),
      );
    } catch (e) {
      _showMessage('No se pudo exportar: ${_friendly(e)}',
          color: AppTheme.red);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  int get _activeFilters => [
    _userId != null,
    _warehouseId != null,
    _range != null,
    _operation != null,
  ].where((x) => x).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Auditoría de movimientos',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            if (widget.organizationName != null)
              Text(
                widget.organizationName!,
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
            onPressed: _loadFirst,
          ),
        ],
      ),
      body: Column(
        children: [
          _banner(),
          _searchField(),
          _filtersPanel(),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _banner() {
    return Container(
      width: double.infinity,
      color: AppTheme.navy.withValues(alpha: 0.06),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: const Row(
        children: [
          Icon(Icons.lock_outline, size: 18, color: AppTheme.navy),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Registro de solo lectura: los movimientos no se pueden '
                  'editar ni borrar.',
              style: TextStyle(fontSize: 13, color: AppTheme.navy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Buscar producto por nombre o SKU',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () {
              _searchController.clear();
              _debounce?.cancel();
              _apply(() => _search = '');
            },
          ),
        ),
      ),
    );
  }

  Widget _filtersPanel() {
    String two(int n) => n.toString().padLeft(2, '0');
    String d(DateTime x) => '${two(x.day)}/${two(x.month)}/${x.year}';

    final users = [..._users]..sort(
          (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
    );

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

    if (_warehouseId != null &&
        !_warehouses.any((w) => w['id'].toString() == _warehouseId)) {
      warehouseItems.add(
        DropdownMenuItem<String?>(
          value: _warehouseId,
          child: const Text('Almacén seleccionado'),
        ),
      );
    }

    final userItems = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(
        value: null,
        child: Text('Todos los usuarios'),
      ),
      for (final u in users)
        DropdownMenuItem<String?>(
          value: u.id,
          child: Text(
            u.fullName.isEmpty ? u.email : u.fullName,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    if (_userId != null && !users.any((u) => u.id == _userId)) {
      userItems.add(
        DropdownMenuItem<String?>(
          value: _userId,
          child: const Text('Usuario seleccionado'),
        ),
      );
    }

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        leading: const Icon(Icons.filter_list, color: AppTheme.navy),
        title: Text(
          _activeFilters == 0 ? 'Filtros' : 'Filtros ($_activeFilters activos)',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.navy,
          ),
        ),
        children: [
          DropdownButtonFormField<String?>(
            key: ValueKey('user-$_userId-${userItems.length}'),
            initialValue: _userId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Usuario',
              prefixIcon: Icon(Icons.person_outline),
            ),
            items: userItems,
            onChanged: (v) => _apply(() => _userId = v),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            key: ValueKey('wh-$_warehouseId-${warehouseItems.length}'),
            initialValue: _warehouseId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Almacén',
              prefixIcon: Icon(Icons.warehouse_outlined),
            ),
            items: warehouseItems,
            onChanged: (v) => _apply(() => _warehouseId = v),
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
                  onPressed: () => _apply(() => _range = null),
                ),
            ],
          ),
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
                    onSelected: (_) => _apply(() => _operation = null),
                  ),
                ),
                for (final op in AuditOperation.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(op.label),
                      selected: _operation == op,
                      onSelected: (_) => _apply(() => _operation = op),
                    ),
                  ),
              ],
            ),
          ),
          if (_activeFilters > 0)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _apply(() {
                  _userId = null;
                  _warehouseId = null;
                  _range = null;
                  _operation = null;
                }),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Limpiar filtros'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                'No se pudo cargar la auditoría.',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadFirst,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadFirst,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            Icon(Icons.manage_search, size: 64, color: AppTheme.navy),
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

    for (final e in _rows) {
      final day = InventoryMovement.GetDateDay(e.createdAt);

      if (day != lastDay) {
        items.add(day);
        lastDay = day;
      }

      items.add(e);
    }

    return RefreshIndicator(
      onRefresh: _loadFirst,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: items.length + 1,
        itemBuilder: (context, index) {
          if (index == items.length) return _footer();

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

          return AuditEntryCard(
            entry: item as MovementAuditEntry,
            showProduct: true,
          );
        },
      ),
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_hasMore) {
      return Center(
        child: TextButton(
          onPressed: _loadMore,
          child: const Text('Cargar más'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Text(
          'Fin del registro · ${_rows.length} movimientos',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      ),
    );
  }
}