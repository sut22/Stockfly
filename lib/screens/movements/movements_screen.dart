import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../models/movement_catalog.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_movement_service.dart';
import '../warehouse_movements/warehouse_movements_screen.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen({super.key});

  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends State<MovementsScreen> {
  late Future<_MovementData> _dataFuture;
  final _supabaseClient = Supabase.instance.client;

  // Filtros
  DateTimeRange? _range;
  MovementType? _typeFilter;
  String? _warehouseFilter;

  bool get _hasFilters =>
      _range != null || _typeFilter != null || _warehouseFilter != null;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  // ---------------------------------------------------------------------
  // CARGA
  // ---------------------------------------------------------------------

  Future<_MovementData> _loadData() async {
    final movementService = context.read<InventoryMovementService>();
    final role = context.read<AuthProvider>().profile?.role;
    final canSeeCreator = role == AppRole.sysadmin || role == AppRole.jefePlanta;

    final movements = await movementService.listMovements();

    final productsData = await _supabaseClient
        .from('products')
        .select('id, sku, name, unit_code')
        .order('name');

    final products = <String, ProductInfo>{};

    for (final item in productsData) {
      products[item['id'] as String] = ProductInfo(
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      );
    }

    final warehouses = await movementService.getWarehouseNames();

    // Solo sysadmin y jefe de planta ven quién hizo el movimiento.
    var creators = <String, String>{};

    if (canSeeCreator) {
      try {
        creators = await movementService
            .getCreatorNames(movements.map((m) => m.createdBy));
      } catch (_) {
        // No es crítico: el detalle mostrará "—".
      }
    }

    return _MovementData(
      movements: movements,
      products: products,
      warehouses: warehouses,
      creators: creators,
      canSeeCreator: canSeeCreator,
    );
  }

  void _reload() {
    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      setState(() {
        _dataFuture = _loadData();
      });
    });
  }

  // ---------------------------------------------------------------------
  // FILTROS
  // ---------------------------------------------------------------------

  List<InventoryMovement> _applyFilters(List<InventoryMovement> all) {
    final range = _range;

    return all.where((m) {
      if (_typeFilter != null && m.type != _typeFilter) return false;

      if (_warehouseFilter != null && m.warehouseId != _warehouseFilter) {
        return false;
      }

      if (range != null) {
        final d = m.createdAt.toLocal();
        final start =
        DateTime(range.start.year, range.start.month, range.start.day);
        final end = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
        ).add(const Duration(days: 1));

        if (d.isBefore(start) || !d.isBefore(end)) return false;
      }

      return true;
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _range = null;
      _typeFilter = null;
      _warehouseFilter = null;
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: _range,
    );

    if (picked != null && mounted) {
      setState(() => _range = picked);
    }
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _fmtDay(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

  String _rangeLabel() {
    final r = _range;
    if (r == null) return 'Filtrar por fecha';
    if (r.start == r.end) return _fmtDay(r.start);
    return '${_fmtDay(r.start)} – ${_fmtDay(r.end)}';
  }

  Widget _buildFilters(_MovementData data) {
    final showWarehouse = data.warehouses.length > 1;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _rangeLabel(),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.navy,
                    alignment: Alignment.centerLeft,
                  ),
                ),
              ),
              if (_range != null)
                IconButton(
                  tooltip: 'Quitar fecha',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _range = null),
                ),
            ],
          ),
          if (showWarehouse) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: ValueKey('wh-filter-$_warehouseFilter'),
              initialValue: _warehouseFilter,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Almacén',
                prefixIcon: Icon(Icons.warehouse_outlined),
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todos los almacenes'),
                ),
                for (final entry in data.warehouses.entries)
                  DropdownMenuItem<String?>(
                    value: entry.key,
                    child: Text(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _warehouseFilter = v),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Todos'),
                    selected: _typeFilter == null,
                    onSelected: (_) => setState(() => _typeFilter = null),
                  ),
                ),
                for (final type in MovementType.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        _movementIcon(type),
                        size: 16,
                        color: _movementColor(type),
                      ),
                      label: Text(MovementCatalog.typeLabel(type)),
                      selected: _typeFilter == type,
                      onSelected: (_) => setState(() => _typeFilter = type),
                    ),
                  ),
              ],
            ),
          ),
          if (_hasFilters)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Limpiar filtros'),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // AGRUPACIÓN
  // ---------------------------------------------------------------------

  /// Los movimientos con el mismo groupId se muestran como una sola tarjeta.
  List<_MovementEntry> _buildEntries(List<InventoryMovement> list) {
    final byGroup = <String, _MovementEntry>{};
    final result = <_MovementEntry>[];

    for (final m in list) {
      final groupId = m.groupId;

      if (groupId == null) {
        result.add(_MovementEntry([m]));
        continue;
      }

      final existing = byGroup[groupId];

      if (existing == null) {
        final entry = _MovementEntry([m]);
        byGroup[groupId] = entry;
        result.add(entry);
      } else {
        existing.items.add(m);
      }
    }

    return result;
  }

  Map<String, List<_MovementEntry>> _groupByDate(List<_MovementEntry> entries) {
    final output = <String, List<_MovementEntry>>{};

    for (final entry in entries) {
      final key = InventoryMovement.GetDateDay(entry.first.createdAt);
      output.putIfAbsent(key, () => []).add(entry);
    }

    return output;
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;
    final canManage =
        profile?.role == AppRole.almacenero || profile?.role == AppRole.sysadmin;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Movimientos recientes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      floatingActionButton: canManage ? _newMovementFloatingButton() : null,
      body: FutureBuilder<_MovementData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) return _snapshotErrorBuilder(snapshot);

          final data = snapshot.data;

          if (data == null || data.movements.isEmpty) {
            return _snapshotEmptyBuilder();
          }

          final filtered = _applyFilters(data.movements);
          final entries = _buildEntries(filtered);
          final grouped = _groupByDate(entries);
          final keys = grouped.keys.toList();

          return Column(
            children: [
              _buildFilters(data),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${entries.length} movimiento(s)',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _dataFuture;
                  },
                  child: entries.isEmpty
                      ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 100),
                      Icon(Icons.search_off,
                          size: 56, color: AppTheme.navy),
                      SizedBox(height: 12),
                      Center(
                        child: Text(
                          'No hay movimientos con esos filtros.',
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  )
                      : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: keys.length,
                    itemBuilder: (context, index) {
                      final dateString = keys[index];

                      return _buildDateExpansionTile(
                        dateString,
                        grouped[dateString]!,
                        data,
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  FloatingActionButton _newMovementFloatingButton() {
    return FloatingActionButton.extended(
      onPressed: () async {
        final result = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (context) => const WarehouseMovementsScreen(),
          ),
        );

        if (!mounted) return;

        if (result == true) {
          _reload();
        }
      },
      backgroundColor: AppTheme.navy,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: const Text('Nuevo movimiento'),
    );
  }

  Center _snapshotErrorBuilder(AsyncSnapshot<_MovementData> snapshot) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'No se pudieron cargar los movimientos.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('${snapshot.error}', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _reload,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Center _snapshotEmptyBuilder() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 64, color: AppTheme.navy),
            SizedBox(height: 16),
            Text(
              'No hay movimientos registrados.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'Los movimientos de inventario aparecerán aquí.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateExpansionTile(
      String dateStr,
      List<_MovementEntry> dayEntries,
      _MovementData data,
      ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          title: Text(
            dateStr,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppTheme.navy,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.navy.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${dayEntries.length}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  for (final entry in dayEntries)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _buildMovementCard(entry, data),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMovementCard(_MovementEntry entry, _MovementData data) {
    final first = entry.first;
    final color = _movementColor(first.type);
    final subtype = MovementCatalog.byCode(first.subtypeCode);

    final warehouseName = first.warehouseId == null
        ? 'Sin almacén'
        : data.warehouses[first.warehouseId] ?? 'Almacén no disponible';

    final partner = _partnerLine(first);
    final reason = first.notes?.trim() ?? '';

    final title = subtype == null
        ? MovementCatalog.typeLabel(first.type)
        : '${MovementCatalog.typeLabel(first.type)} · ${subtype.label}';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showDetail(entry, data),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_movementIcon(first.type), color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.navy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            InventoryMovement.GetDateComplete(first.createdAt),
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _statusChip(first.status),
                    Icon(Icons.chevron_right, color: Colors.grey.shade400),
                  ],
                ),
                const SizedBox(height: 10),

                // Productos (hasta 3 líneas)
                for (final m in entry.items.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _product(data, m.productId).name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '${_fmtQty(m.quantity)} '
                              '${_product(data, m.productId).unitCode}',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                if (entry.items.length > 3)
                  Text(
                    '+ ${entry.items.length - 3} producto(s) más',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),

                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.warehouse_outlined,
                        size: 16, color: Colors.grey.shade700),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        warehouseName,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (partner != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(partner.icon, size: 16, color: Colors.grey.shade700),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${partner.label}: ${partner.name}',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                // Razón del movimiento (resaltada)
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _reasonBox(reason, color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // DETALLE (un toque sobre la tarjeta)
  // ---------------------------------------------------------------------

  void _showDetail(_MovementEntry entry, _MovementData data) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MovementDetailSheet(entry: entry, data: data),
    );
  }
}

// =========================================================================
// HOJA DE DETALLE
// =========================================================================

class _MovementDetailSheet extends StatelessWidget {
  final _MovementEntry entry;
  final _MovementData data;

  const _MovementDetailSheet({required this.entry, required this.data});

  @override
  Widget build(BuildContext context) {
    final first = entry.first;
    final color = _movementColor(first.type);
    final subtype = MovementCatalog.byCode(first.subtypeCode);
    final partner = _partnerLine(first);
    final reason = first.notes?.trim() ?? '';

    final warehouseName = first.warehouseId == null
        ? 'Sin almacén'
        : data.warehouses[first.warehouseId] ?? 'Almacén no disponible';

    final creatorName = data.creators[first.createdBy];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(_movementIcon(first.type), color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      MovementCatalog.typeLabel(first.type),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                    if (subtype != null)
                      Text(
                        subtype.label,
                        style: TextStyle(
                          fontSize: 15,
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              _statusChip(first.status),
            ],
          ),
          const SizedBox(height: 20),

          _infoRow(Icons.event_outlined, 'Fecha',
              InventoryMovement.GetDateComplete(first.createdAt)),
          _infoRow(Icons.warehouse_outlined, 'Almacén', warehouseName),
          if (data.canSeeCreator)
            _infoRow(
              Icons.person_outline,
              'Realizado por',
              (creatorName == null || creatorName.isEmpty) ? '—' : creatorName,
            ),
          if (partner != null)
            _infoRow(partner.icon, partner.label, partner.name),

          const SizedBox(height: 16),
          const Text(
            'Razón del movimiento',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 8),
          if (reason.isNotEmpty)
            _reasonBox(reason, color)
          else
            Text(
              'Sin razón registrada.',
              style: TextStyle(color: Colors.grey.shade600),
            ),

          const SizedBox(height: 20),
          Text(
            'Productos (${entry.items.length})',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 8),
          for (final m in entry.items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _product(data, m.productId).name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'SKU: ${_product(data, m.productId).sku}',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${_fmtQty(m.quantity)} ${_product(data, m.productId).unitCode}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// HELPERS COMPARTIDOS
// =========================================================================

class _PartnerLine {
  final IconData icon;
  final String label;
  final String name;

  const _PartnerLine(this.icon, this.label, this.name);
}

_PartnerLine? _partnerLine(InventoryMovement m) {
  final customer = m.customerName;
  final supplier = m.supplierName;

  if (customer != null && customer.isNotEmpty) {
    return _PartnerLine(Icons.storefront_outlined, 'Cliente', customer);
  }

  if (supplier != null && supplier.isNotEmpty) {
    return _PartnerLine(Icons.local_shipping_outlined, 'Proveedor', supplier);
  }

  return null;
}

ProductInfo _product(_MovementData data, String id) {
  return data.products[id] ??
      ProductInfo(id: id, sku: '', name: 'Producto no disponible', unitCode: '');
}

String _fmtQty(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

Widget _reasonBox(String reason, Color color) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      border: Border(left: BorderSide(color: color, width: 4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RAZÓN DEL MOVIMIENTO',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: color,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(reason),
      ],
    ),
  );
}

Widget _statusChip(MovementStatus status) {
  final confirmed = status == MovementStatus.confirmed;
  final base = confirmed ? Colors.green : Colors.orange;

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: base.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      confirmed ? 'Confirmado' : 'Pendiente',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: confirmed ? Colors.green.shade700 : Colors.orange.shade700,
      ),
    ),
  );
}

IconData _movementIcon(MovementType type) {
  switch (type) {
    case MovementType.entry:
      return Icons.arrow_downward_rounded;
    case MovementType.exit:
      return Icons.arrow_upward_rounded;
    case MovementType.waste:
      return Icons.delete_outline_rounded;
    case MovementType.override:
      return Icons.refresh;
  }
}

Color _movementColor(MovementType type) {
  switch (type) {
    case MovementType.entry:
      return Colors.green;
    case MovementType.exit:
      return Colors.orange;
    case MovementType.waste:
      return Colors.red;
    case MovementType.override:
      return Colors.purple;
  }
}

// ============================================================
// DATOS
// ============================================================

/// Una o varias filas de inventory_movements que comparten group_id.
class _MovementEntry {
  final List<InventoryMovement> items;

  _MovementEntry(this.items);

  InventoryMovement get first => items.first;
}

class _MovementData {
  final List<InventoryMovement> movements;
  final Map<String, ProductInfo> products;
  final Map<String, String> warehouses;

  /// userId -> nombre. Vacío si el rol no puede ver al autor.
  final Map<String, String> creators;
  final bool canSeeCreator;

  const _MovementData({
    required this.movements,
    required this.products,
    required this.warehouses,
    required this.creators,
    required this.canSeeCreator,
  });
}

class ProductInfo {
  final String id;
  final String sku;
  final String name;
  final String unitCode;

  const ProductInfo({
    required this.id,
    required this.sku,
    required this.name,
    required this.unitCode,
  });

  @override
  bool operator ==(Object other) {
    return other is ProductInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class OrganizationInfo {
  final String id;
  final String name;

  const OrganizationInfo({
    required this.id,
    required this.name,
  });

  @override
  bool operator ==(Object other) {
    return other is OrganizationInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}