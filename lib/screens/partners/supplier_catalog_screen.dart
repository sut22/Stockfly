import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/business_partner.dart';
import '../../models/supplier_product.dart';
import '../../providers/auth_provider.dart';
import '../../services/purchase_orders_service.dart';
import '../../services/supplier_catalog_service.dart';
import '../../services/warehouse_movements_service.dart';
import '../purchase_orders/purchase_orders_screen.dart';

String _fmtQty(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

double? _parseNumber(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Catálogo de productos de un proveedor.
/// Desde aquí se registran productos y se genera la orden de compra.
class SupplierCatalogScreen extends StatefulWidget {
  final BusinessPartner supplier;

  const SupplierCatalogScreen({super.key, required this.supplier});

  @override
  State<SupplierCatalogScreen> createState() => _SupplierCatalogScreenState();
}

class _SupplierCatalogScreenState extends State<SupplierCatalogScreen> {
  late final SupplierCatalogService _service;
  final PurchaseOrdersService _ordersService = PurchaseOrdersService();
  late Future<List<SupplierProduct>> _future;

  final _searchController = TextEditingController();
  String _query = '';

  List<SupplierProduct> _items = [];

  /// id del item del catálogo -> cantidad a pedir.
  final Map<String, double> _qty = {};
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _service = SupplierCatalogService(Supabase.instance.client);
    _future = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<SupplierProduct>> _load() async {
    final items = await _service.list(widget.supplier.id);
    _items = items;
    _qty.removeWhere((id, _) => !items.any((i) => i.id == id));
    return items;
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  void _showMessage(String message, {Color? color, SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color, action: action),
    );
  }

  // ---------------------------------------------------------------------
  // CATÁLOGO
  // ---------------------------------------------------------------------

  Future<void> _addProduct() async {
    final organizationId = widget.supplier.organizationId;

    if (organizationId == null) {
      _showMessage('Este proveedor no tiene organización asignada.');
      return;
    }

    List<Map<String, dynamic>> available;

    try {
      available = await _service.listAvailableProducts(
        organizationId: organizationId,
        excludeProductIds: _items.map((i) => i.productId).toSet(),
      );
    } catch (e) {
      _showMessage('No se pudieron cargar los productos: $e');
      return;
    }

    if (!mounted) return;

    if (available.isEmpty) {
      _showMessage('No hay más productos disponibles para agregar.');
      return;
    }

    final result = await showDialog<_CatalogFormResult>(
      context: context,
      builder: (_) => _CatalogItemDialog(available: available),
    );

    if (result == null || !mounted) return;

    try {
      await _service.add(
        organizationId: organizationId,
        supplierId: widget.supplier.id,
        productId: result.productId!,
        unitCost: result.unitCost,
        supplierSku: result.supplierSku,
      );
      _showMessage('Producto agregado al catálogo.', color: AppTheme.green);
      _reload();
    } catch (e) {
      _showMessage('No se pudo agregar: $e', color: AppTheme.red);
    }
  }

  Future<void> _editProduct(SupplierProduct item) async {
    final result = await showDialog<_CatalogFormResult>(
      context: context,
      builder: (_) => _CatalogItemDialog(existing: item),
    );

    if (result == null || !mounted) return;

    try {
      await _service.update(
        id: item.id,
        unitCost: result.unitCost,
        supplierSku: result.supplierSku,
      );
      _showMessage('Producto actualizado.', color: AppTheme.green);
      _reload();
    } catch (e) {
      _showMessage('No se pudo actualizar: $e', color: AppTheme.red);
    }
  }

  Future<void> _removeProduct(SupplierProduct item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar del catálogo'),
        content: Text(
          '¿Quitar "${item.productName}" del catálogo de '
              '${widget.supplier.name}?\n\n'
              'El producto sigue existiendo en tu inventario.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _service.remove(item.id);
      _showMessage('Producto quitado del catálogo.');
      _reload();
    } catch (e) {
      _showMessage('No se pudo quitar: $e', color: AppTheme.red);
    }
  }

  // ---------------------------------------------------------------------
  // ORDEN DE COMPRA
  // ---------------------------------------------------------------------

  List<SupplierProduct> get _selected =>
      _items.where((i) => (_qty[i.id] ?? 0) > 0).toList();

  double get _total => _selected.fold<double>(
    0,
        (sum, i) => sum + (_qty[i.id] ?? 0) * i.unitCost,
  );

  Future<void> _createOrder() async {
    final selected = _selected;
    if (_creating || selected.isEmpty) return;

    final total = _total;

    // Almacenes donde se puede recibir esta orden.
    List<Map<String, dynamic>> warehouses;

    try {
      warehouses = await WarehouseMovementsService().getWarehouses(
        organizationId: widget.supplier.organizationId,
      );
    } catch (e) {
      _showMessage(
        'No se pudieron cargar los almacenes: $e',
        color: AppTheme.red,
      );
      return;
    }

    if (!mounted) return;

    if (warehouses.isEmpty) {
      _showMessage('No hay un almacén disponible para esta orden.');
      return;
    }

    String? selectedWarehouseId =
    warehouses.length == 1 ? warehouses.first['id'].toString() : null;

    final warehouseId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('¿Generar orden de compra?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Proveedor: ${widget.supplier.name}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                for (final i in selected)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• ${i.productName}\n'
                          '   ${_fmtQty(_qty[i.id]!)} × S/ ${i.unitCost.toStringAsFixed(2)}'
                          ' = S/ ${(_qty[i.id]! * i.unitCost).toStringAsFixed(2)}',
                    ),
                  ),
                const Divider(height: 24),
                Text(
                  'Total: S/ ${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
                const SizedBox(height: 16),
                if (warehouses.length == 1)
                  Text(
                    'Almacén destino: ${warehouses.first['name']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: selectedWarehouseId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Almacén destino',
                      prefixIcon: Icon(Icons.warehouse_outlined),
                    ),
                    items: [
                      for (final w in warehouses)
                        DropdownMenuItem<String>(
                          value: w['id'].toString(),
                          child: Text(
                            w['name'].toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => selectedWarehouseId = value),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Revisar'),
            ),
            FilledButton(
              onPressed: selectedWarehouseId == null
                  ? null
                  : () => Navigator.pop(dialogContext, selectedWarehouseId),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );

    if (warehouseId == null || !mounted) return;

    setState(() => _creating = true);

    try {
      final orderId = await _ordersService.createPurchaseOrder(
        supplierId: widget.supplier.id,
        warehouseId: warehouseId,
        items: [
          for (final i in selected)
            <String, dynamic>{
              'product_id': i.productId,
              'quantity': _qty[i.id]!,
              'unit_cost': i.unitCost,
            },
        ],
        notes: 'Orden registrada desde el catálogo de ${widget.supplier.name}',
      );

      if (!mounted) return;

      setState(() {
        _qty.clear();
        _creating = false;
      });

      _showMessage(
        'Orden creada correctamente: ${orderId.substring(0, 8)}',
        color: AppTheme.green,
        action: SnackBarAction(
          label: 'Ver órdenes',
          textColor: Colors.white,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PurchaseOrdersScreen()),
            );
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      _showMessage('Error al registrar la orden: $e', color: AppTheme.red);
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider>().profile?.role;
    final canManage = role == AppRole.sysadmin || role == AppRole.jefePlanta;
    final selectedCount = _selected.length;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Catálogo de productos',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              widget.supplier.name,
              style: const TextStyle(fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      floatingActionButton: canManage && selectedCount == 0
          ? FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: _addProduct,
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      )
          : null,
      bottomNavigationBar: canManage && selectedCount > 0
          ? SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$selectedCount producto(s)',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    Text(
                      'S/ ${_total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _creating ? null : _createOrder,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _creating
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.receipt_long_outlined),
                label: Text(_creating ? 'Creando...' : 'Crear orden'),
              ),
            ],
          ),
        ),
      )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Buscar por producto, SKU o código del proveedor',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<SupplierProduct>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline,
                              size: 48, color: Colors.red),
                          const SizedBox(height: 12),
                          const Text(
                            'No se pudo cargar el catálogo.',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('${snapshot.error}',
                              textAlign: TextAlign.center),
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

                final q = _query.trim().toLowerCase();

                final items = (snapshot.data ?? []).where((i) {
                  return q.isEmpty ||
                      i.productName.toLowerCase().contains(q) ||
                      i.productSku.toLowerCase().contains(q) ||
                      i.supplierSku.toLowerCase().contains(q);
                }).toList();

                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 120),
                      const Icon(Icons.inventory_2_outlined,
                          size: 64, color: AppTheme.navy),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          q.isEmpty
                              ? 'Este proveedor aún no tiene productos.'
                              : 'Sin resultados.',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      if (q.isEmpty && canManage) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: Text(
                            'Usa "Agregar producto" para armar su catálogo.',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ],
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _future;
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final qty = _qty[item.id] ?? 0;

                      return _CatalogCard(
                        item: item,
                        qty: qty,
                        canManage: canManage,
                        onQtyChanged: (v) => setState(() {
                          if (v <= 0) {
                            _qty.remove(item.id);
                          } else {
                            _qty[item.id] = v;
                          }
                        }),
                        onEdit: () => _editProduct(item),
                        onRemove: () => _removeProduct(item),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// TARJETA
// =========================================================================

class _CatalogCard extends StatelessWidget {
  final SupplierProduct item;
  final double qty;
  final bool canManage;
  final ValueChanged<double> onQtyChanged;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _CatalogCard({
    required this.item,
    required this.qty,
    required this.canManage,
    required this.onQtyChanged,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final selected = qty > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: selected ? AppTheme.navy.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppTheme.navy : Colors.transparent,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('SKU: ${item.productSku}'),
                    if (item.supplierSku.isNotEmpty)
                      Text('Cód. proveedor: ${item.supplierSku}'),
                  ],
                ),
              ),
              if (canManage) ...[
                IconButton(
                  tooltip: 'Editar costo',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Quitar del catálogo',
                  icon: const Icon(Icons.delete_outline, color: AppTheme.red),
                  onPressed: onRemove,
                ),
              ] else
                const SizedBox(width: 8),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'S/ ${item.unitCost.toStringAsFixed(2)}'
                      '${item.unitCode.isEmpty ? '' : ' / ${item.unitCode}'}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ),
              if (canManage)
                if (!selected)
                  OutlinedButton.icon(
                    onPressed: () => onQtyChanged(1),
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: const Text('Pedir'),
                  )
                else
                  _QtyBox(value: qty, onChanged: onQtyChanged),
            ],
          ),
          if (selected)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Subtotal: S/ ${(qty * item.unitCost).toStringAsFixed(2)}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Selector de cantidad: botones − / + y escritura directa (admite decimales).
class _QtyBox extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _QtyBox({required this.value, required this.onChanged});

  @override
  State<_QtyBox> createState() => _QtyBoxState();
}

class _QtyBoxState extends State<_QtyBox> {
  late final TextEditingController _controller =
  TextEditingController(text: _fmtQty(widget.value));
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();

    _focus.addListener(() {
      if (_focus.hasFocus) {
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      } else {
        // Al salir del campo se restaura el valor válido.
        _controller.text = _fmtQty(widget.value);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _QtyBox oldWidget) {
    super.didUpdateWidget(oldWidget);

    final typed = _parseNumber(_controller.text);
    if (typed != widget.value && !_focus.hasFocus) {
      _controller.text = _fmtQty(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: () => widget.onChanged(widget.value - 1),
        ),
        SizedBox(
          width: 56,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontWeight: FontWeight.bold),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            ),
            onChanged: (text) {
              final v = _parseNumber(text);
              if (v != null && v > 0 && v.isFinite) widget.onChanged(v);
            },
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () => widget.onChanged(widget.value + 1),
        ),
      ],
    );
  }
}

// =========================================================================
// DIÁLOGO: AGREGAR / EDITAR PRODUCTO DEL CATÁLOGO
// =========================================================================

class _CatalogFormResult {
  final String? productId;
  final double unitCost;
  final String supplierSku;

  const _CatalogFormResult({
    required this.productId,
    required this.unitCost,
    required this.supplierSku,
  });
}

class _CatalogItemDialog extends StatefulWidget {
  /// Productos que se pueden agregar (solo al crear).
  final List<Map<String, dynamic>> available;

  /// Item a editar (producto fijo, solo se cambia costo y código).
  final SupplierProduct? existing;

  const _CatalogItemDialog({this.available = const [], this.existing});

  @override
  State<_CatalogItemDialog> createState() => _CatalogItemDialogState();
}

class _CatalogItemDialogState extends State<_CatalogItemDialog> {
  late final TextEditingController _costController = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.unitCost.toStringAsFixed(2),
  );
  late final TextEditingController _skuController =
  TextEditingController(text: widget.existing?.supplierSku ?? '');

  Map<String, dynamic>? _product;
  String? _error;

  bool get _isEditing => widget.existing != null;

  @override
  void dispose() {
    _costController.dispose();
    _skuController.dispose();
    super.dispose();
  }

  Future<void> _pickProduct() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ProductPickerSheet(products: widget.available),
    );

    if (picked != null && mounted) {
      setState(() {
        _product = picked;
        _error = null;
      });
    }
  }

  void _submit() {
    if (!_isEditing && _product == null) {
      setState(() => _error = 'Elige un producto.');
      return;
    }

    final cost = _parseNumber(_costController.text);

    if (cost == null || !cost.isFinite || cost < 0) {
      setState(() => _error = 'Ingresa un costo unitario válido.');
      return;
    }

    Navigator.pop(
      context,
      _CatalogFormResult(
        productId: _product?['id']?.toString(),
        unitCost: cost,
        supplierSku: _skuController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;

    return AlertDialog(
      title: Text(_isEditing ? 'Editar producto' : 'Agregar al catálogo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isEditing)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.inventory_2_outlined,
                    color: AppTheme.navy),
                title: Text(existing!.productName),
                subtitle: Text('SKU: ${existing.productSku}'),
              )
            else
              OutlinedButton.icon(
                onPressed: _pickProduct,
                icon: const Icon(Icons.search),
                label: Text(
                  _product == null
                      ? 'Elegir producto'
                      : '${_product!['name']} (${_product!['sku']})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: _costController,
              keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Costo unitario',
                hintText: 'Ej. 4.50',
                prefixText: 'S/ ',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _skuController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Código del proveedor (opcional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppTheme.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _ProductPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> products;

  const _ProductPickerSheet({required this.products});

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();

    final filtered = widget.products.where((p) {
      return q.isEmpty ||
          p['name'].toString().toLowerCase().contains(q) ||
          p['sku'].toString().toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Elegir producto',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o SKU',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('Sin resultados.'))
                  : ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final p = filtered[index];

                  return ListTile(
                    title: Text(p['name'].toString()),
                    subtitle: Text('SKU: ${p['sku']}'),
                    onTap: () => Navigator.pop(context, p),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}