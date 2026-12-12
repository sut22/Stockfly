import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_movement.dart';
import '../../models/movement_catalog.dart';
import '../../services/warehouse_movements_service.dart';

/// Producto agregado al movimiento antes de guardar.
class _DraftItem {
  final String productId;
  final String name;
  final String sku;
  final double quantity;

  const _DraftItem({
    required this.productId,
    required this.name,
    required this.sku,
    required this.quantity,
  });
}

/// Minúsculas y sin tildes, para buscar sin importar acentos.
String _normalize(String value) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';

  final buffer = StringBuffer();

  for (final ch in value.trim().toLowerCase().split('')) {
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }

  return buffer.toString();
}

class WarehouseMovementsScreen extends StatefulWidget {
  const WarehouseMovementsScreen({super.key});

  @override
  State<WarehouseMovementsScreen> createState() =>
      _WarehouseMovementsScreenState();
}

class _WarehouseMovementsScreenState extends State<WarehouseMovementsScreen> {
  final WarehouseMovementsService _service = WarehouseMovementsService();
  final SupabaseClient _supabase = Supabase.instance.client;

  final _quantityController = TextEditingController();
  final _reasonController = TextEditingController();
  final _productSearchController = TextEditingController();

  // Datos cargados por organización
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _organizations = [];

  // Selecciones
  String? _selectedOrganizationId;
  String? _selectedWarehouseId;
  String? _selectedCategoryId;
  String? _selectedProductId;
  MovementType _type = MovementType.entry;
  MovementSubtype? _subtype;
  String? _customerId;
  String? _supplierId;

  final List<_DraftItem> _items = [];

  // Búsqueda de producto
  String _productQuery = '';

  // Stock del producto seleccionado en el almacén seleccionado
  double? _currentStock;
  bool _loadingStock = false;
  int _stockRequestId = 0;

  // Estado
  bool _isSaving = false;
  bool _isSysadmin = false;
  bool _isLoadingProfile = true;
  bool _loadingData = false;

  /// Cambia para reiniciar el dropdown de categoría tras agregar un producto.
  int _formReset = 0;

  @override
  void initState() {
    super.initState();
    _subtype = MovementCatalog.forType(_type).first;
    _loadOrganizationAccess();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    _productSearchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // CARGA
  // ---------------------------------------------------------------------

  Future<void> _loadOrganizationAccess() async {
    try {
      final userId = _supabase.auth.currentUser?.id;

      if (userId == null) {
        throw Exception('Debes iniciar sesión');
      }

      final profile = await _supabase
          .from('profiles')
          .select('role, organization_id')
          .eq('id', userId)
          .single();

      final role = profile['role']?.toString();
      final organizationId = profile['organization_id']?.toString();

      if (organizationId == null) {
        throw Exception('El usuario no tiene organización asignada');
      }

      final isSysadmin = role == 'sysadmin';

      List<Map<String, dynamic>> organizations = [];

      if (isSysadmin) {
        final response = await _supabase
            .from('organizations')
            .select('id, name')
            .order('name');

        organizations = List<Map<String, dynamic>>.from(response);
      }

      if (!mounted) return;

      setState(() {
        _isSysadmin = isSysadmin;
        _organizations = organizations;
        _isLoadingProfile = false;
      });

      await _loadOrgData(organizationId);
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoadingProfile = false);
      _showError('Error al cargar organizaciones: $e');
    }
  }

  Future<void> _loadOrgData(String organizationId) async {
    setState(() {
      _selectedOrganizationId = organizationId;
      _loadingData = true;

      _selectedWarehouseId = null;
      _selectedCategoryId = null;
      _selectedProductId = null;
      _productSearchController.clear();
      _productQuery = '';
      _clearStock();
      _customerId = null;
      _supplierId = null;
      _items.clear();

      _warehouses = [];
      _products = [];
      _categories = [];
      _customers = [];
      _suppliers = [];
    });

    try {
      final results = await Future.wait([
        _service.getWarehouses(organizationId: organizationId),
        _service.getProducts(organizationId: organizationId),
        _service.getCategories(organizationId: organizationId),
        _service
            .getCustomers(organizationId: organizationId)
            .catchError((_) => <Map<String, dynamic>>[]),
        _service
            .getSuppliers(organizationId: organizationId)
            .catchError((_) => <Map<String, dynamic>>[]),
      ]);

      // Si el usuario cambió de organización mientras cargaba, se descarta.
      if (!mounted || _selectedOrganizationId != organizationId) return;

      setState(() {
        _warehouses = results[0];
        _products = results[1];
        _categories = results[2];
        _customers = results[3];
        _suppliers = results[4];
        _loadingData = false;

        if (!_isSysadmin && _warehouses.length == 1) {
          _selectedWarehouseId = _warehouses.first['id'].toString();
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loadingData = false);
      _showError('Error al cargar datos: $e');
    }
  }

  // ---------------------------------------------------------------------
  // STOCK
  // ---------------------------------------------------------------------

  void _clearStock() {
    _stockRequestId++;
    _currentStock = null;
    _loadingStock = false;
  }

  Future<void> _loadStock() async {
    final warehouseId = _selectedWarehouseId;
    final productId = _selectedProductId;

    if (warehouseId == null || productId == null) {
      setState(_clearStock);
      return;
    }

    final requestId = ++_stockRequestId;

    setState(() {
      _loadingStock = true;
      _currentStock = null;
    });

    try {
      final stock = await _service.getStock(
        warehouseId: warehouseId,
        productId: productId,
      );

      if (!mounted || requestId != _stockRequestId) return;

      setState(() {
        _currentStock = stock;
        _loadingStock = false;
      });
    } catch (_) {
      if (!mounted || requestId != _stockRequestId) return;
      setState(() => _loadingStock = false);
    }
  }

  // ---------------------------------------------------------------------
  // LÓGICA DEL FORMULARIO
  // ---------------------------------------------------------------------

  bool get _reasonRequired => MovementCatalog.reasonRequired(_type, _subtype);

  SubtypePartner get _partner => _subtype?.partner ?? SubtypePartner.none;

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showInfo(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _changeType(MovementType type) {
    setState(() {
      _type = type;
      _subtype = MovementCatalog.hasSubtypes(type)
          ? MovementCatalog.forType(type).first
          : null;
      _customerId = null;
      _supplierId = null;
    });
  }

  void _changeSubtype(MovementSubtype? subtype) {
    setState(() {
      _subtype = subtype;
      _customerId = null;
      _supplierId = null;
    });
  }

  // ---- Búsqueda de producto ----

  /// Productos que coinciden con la categoría elegida (si hay) y con el texto
  /// escrito. Sin texto, devuelve todos los de la categoría.
  List<Map<String, dynamic>> get _filteredProducts {
    final q = _normalize(_productQuery);

    return _products.where((p) {
      if (_selectedCategoryId != null &&
          p['category_id']?.toString() != _selectedCategoryId) {
        return false;
      }

      if (q.isEmpty) return true;

      return _normalize('${p['name']} ${p['sku']}').contains(q);
    }).toList();
  }

  void _onProductSearchChanged(String value) {
    setState(() {
      _productQuery = value;

      // Si estaba seleccionado un producto y el usuario edita el texto,
      // se deshace la selección.
      if (_selectedProductId != null) {
        _selectedProductId = null;
        _clearStock();
      }
    });
  }

  void _selectProduct(Map<String, dynamic> product) {
    FocusScope.of(context).unfocus();

    setState(() {
      _selectedProductId = product['id'].toString();
      _productSearchController.text = '${product['name']}';
      _productQuery = '';
    });

    _loadStock();
  }

  void _clearProductSelection() {
    setState(() {
      _selectedProductId = null;
      _productSearchController.clear();
      _productQuery = '';
      _clearStock();
    });
  }

  void _addItem() {
    final productId = _selectedProductId;

    final quantity = double.tryParse(
      _quantityController.text.trim().replaceAll(',', '.'),
    );

    final invalidQuantity = quantity == null ||
        !quantity.isFinite ||
        quantity < 0 ||
        (quantity == 0 && _type != MovementType.override);

    if (productId == null || invalidQuantity) {
      _showInfo('Selecciona un producto e ingresa una cantidad válida.');
      return;
    }

    if (_items.any((i) => i.productId == productId)) {
      _showInfo('Ese producto ya está en la lista.');
      return;
    }

    final product = _products.firstWhere(
          (p) => p['id'].toString() == productId,
    );

    setState(() {
      _items.add(
        _DraftItem(
          productId: productId,
          name: product['name'].toString(),
          sku: product['sku']?.toString() ?? '',
          quantity: quantity!,
        ),
      );

      _selectedProductId = null;
      _productSearchController.clear();
      _productQuery = '';
      _quantityController.clear();
      _clearStock();
      _formReset++;
    });
  }

  Future<void> _saveMovement() async {
    if (_isSaving) return;

    final organizationId = _selectedOrganizationId;
    final warehouseId = _selectedWarehouseId;
    final reason = _reasonController.text.trim();

    if (_isLoadingProfile || organizationId == null || warehouseId == null) {
      _showInfo('Selecciona el almacén.');
      return;
    }

    if (_items.isEmpty) {
      _showInfo('Agrega al menos un producto.');
      return;
    }

    if (_reasonRequired && reason.isEmpty) {
      _showInfo('La razón del movimiento es obligatoria para este tipo.');
      return;
    }

    if (_notesController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La justificación es obligatoria.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _service.registerMovementGroup(
        organizationId: organizationId,
        warehouseId: warehouseId,
        movementType: MovementCatalog.typeValue(_type),
        subtype: _subtype?.code,
        customerId: _partner == SubtypePartner.customer ? _customerId : null,
        supplierId: _partner == SubtypePartner.supplier ? _supplierId : null,
        reason: reason.isEmpty ? null : reason,
        items: [
          for (final item in _items)
            {'product_id': item.productId, 'quantity': item.quantity},
        ],
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Movimiento registrado correctamente'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      final errorMessage = e.toString().contains('Stock insuficiente')
          ? 'Stock insuficiente en el almacén seleccionado. '
          'Verifica la cantidad disponible.'
          : 'No se pudo registrar el movimiento: $e';

      _showError(errorMessage);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final busy = _isSaving || _loadingData;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Registro de movimientos'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Registrar movimiento',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Elige el tipo de movimiento, agrega uno o varios '
                  'productos e indica la razón.',
            ),
            const SizedBox(height: 24),

            if (_isLoadingProfile || _loadingData)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: LinearProgressIndicator(),
              ),

            // ORGANIZACIÓN (solo sysadmin)
            if (_isSysadmin) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('organization_$_selectedOrganizationId'),
                initialValue: _selectedOrganizationId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Organización',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.business_outlined),
                ),
                items: _organizations
                    .map((o) => DropdownMenuItem<String>(
                  value: o['id'].toString(),
                  child: Text(
                    o['name'].toString(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ))
                    .toList(),
                onChanged: busy
                    ? null
                    : (value) {
                  if (value != null) _loadOrgData(value);
                },
              ),
              const SizedBox(height: 16),
            ],

            // ALMACÉN
            DropdownButtonFormField<String>(
              key: ValueKey(
                  'warehouse_${_selectedOrganizationId}_$_selectedWarehouseId'),
              initialValue: _selectedWarehouseId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Almacén',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.warehouse_outlined),
              ),
              items: _warehouses
                  .map((w) => DropdownMenuItem<String>(
                value: w['id'].toString(),
                child: Text(
                  w['name'].toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ))
                  .toList(),
              onChanged: (_isSysadmin || _warehouses.length > 1) && !_isSaving
                  ? (value) {
                setState(() => _selectedWarehouseId = value);
                _loadStock();
              }
                  : null,
            ),
            const SizedBox(height: 16),

            // TIPO
            DropdownButtonFormField<MovementType>(
              key: ValueKey('type_$_type'),
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Tipo de movimiento',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.swap_vert),
              ),
              items: [
                for (final t in MovementType.values)
                  DropdownMenuItem<MovementType>(
                    value: t,
                    child: Text(
                      t == MovementType.override
                          ? 'Actualización por conteo manual'
                          : MovementCatalog.typeLabel(t),
                    ),
                  ),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) {
                if (value != null) _changeType(value);
              },
            ),

            // SUBTIPO
            if (MovementCatalog.hasSubtypes(_type)) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<MovementSubtype>(
                key: ValueKey('subtype_${_type}_${_subtype?.code}'),
                initialValue: _subtype,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _type == MovementType.entry
                      ? 'Tipo de entrada'
                      : _type == MovementType.exit
                      ? 'Tipo de salida'
                      : 'Motivo de la merma',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.label_outline),
                ),
                items: [
                  for (final s in MovementCatalog.forType(_type))
                    DropdownMenuItem<MovementSubtype>(
                      value: s,
                      child: Text(s.label),
                    ),
                ],
                onChanged: _isSaving ? null : _changeSubtype,
              ),
            ],

            // CLIENTE (venta / devolución de cliente)
            if (_partner == SubtypePartner.customer) ...[
              const SizedBox(height: 16),
              _partnerDropdown(
                label: 'Cliente (opcional)',
                icon: Icons.storefront_outlined,
                value: _customerId,
                options: _customers,
                emptyText: 'No hay clientes registrados.',
                onChanged: (v) => setState(() => _customerId = v),
              ),
            ],

            // PROVEEDOR (compra / devolución a proveedor)
            if (_partner == SubtypePartner.supplier) ...[
              const SizedBox(height: 16),
              _partnerDropdown(
                label: 'Proveedor (opcional)',
                icon: Icons.local_shipping_outlined,
                value: _supplierId,
                options: _suppliers,
                emptyText: 'No hay proveedores registrados.',
                onChanged: (v) => setState(() => _supplierId = v),
              ),
            ],

            const SizedBox(height: 24),
            _buildProductsCard(),
            const SizedBox(height: 24),

            // RAZÓN
            TextField(
              controller: _reasonController,
              maxLines: 3,
              enabled: !_isSaving,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _reasonRequired
                    ? 'Razón del movimiento (obligatoria)'
                    : 'Razón del movimiento (opcional)',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: busy ? null : _saveMovement,
                icon: _isSaving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _isSaving
                      ? 'Registrando...'
                      : _items.length > 1
                      ? 'Registrar movimiento (${_items.length} productos)'
                      : 'Registrar movimiento',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partnerDropdown({
    required String label,
    required IconData icon,
    required String? value,
    required List<Map<String, dynamic>> options,
    required String emptyText,
    required ValueChanged<String?> onChanged,
  }) {
    if (options.isEmpty) {
      return Text(emptyText, style: TextStyle(color: Colors.grey.shade600));
    }

    return DropdownButtonFormField<String?>(
      key: ValueKey('partner_${label}_$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        prefixIcon: Icon(icon),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Sin especificar'),
        ),
        for (final o in options)
          DropdownMenuItem<String?>(
            value: o['id'].toString(),
            child: Text(o['name'].toString(), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _isSaving ? null : onChanged,
    );
  }

  // ---------------------------------------------------------------------
  // TARJETA DE PRODUCTOS
  // ---------------------------------------------------------------------

  Widget _buildProductsCard() {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Productos (${_items.length})',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 12),

            // CATEGORÍA
            DropdownButtonFormField<String?>(
              key: ValueKey('category_${_selectedOrganizationId}_$_formReset'),
              initialValue: _selectedCategoryId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Categoría',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todas las categorías'),
                ),
                ..._categories.map(
                      (c) => DropdownMenuItem<String?>(
                    value: c['id'].toString(),
                    child: Text(
                      c['name'].toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) {
                setState(() {
                  _selectedCategoryId = value;
                  _selectedProductId = null;
                  _productSearchController.clear();
                  _productQuery = '';
                  _clearStock();
                });
              },
            ),
            const SizedBox(height: 12),

            // BUSCADOR DE PRODUCTO
            TextField(
              controller: _productSearchController,
              enabled: !_isSaving,
              onChanged: _onProductSearchChanged,
              decoration: InputDecoration(
                labelText: 'Producto',
                hintText: 'Escribe para buscar por nombre o SKU',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.inventory_2_outlined),
                suffixIcon: _productSearchController.text.isEmpty &&
                    _selectedProductId == null
                    ? const Icon(Icons.search)
                    : IconButton(
                  tooltip: 'Limpiar',
                  icon: const Icon(Icons.clear),
                  onPressed: _isSaving ? null : _clearProductSelection,
                ),
              ),
            ),

            // OPCIONES (aparecen debajo mientras no haya producto elegido)
            _buildProductOptions(),

            // STOCK DEL PRODUCTO ELEGIDO
            _stockInfo(),

            const SizedBox(height: 12),

            // CANTIDAD + AGREGAR
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quantityController,
                    enabled: !_isSaving,
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _type == MovementType.override
                          ? 'Nueva cantidad contada'
                          : 'Cantidad',
                      hintText: 'Ejemplo: 50',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.numbers),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _addItem,
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar'),
                ),
              ],
            ),

            // LISTA DE PRODUCTOS AGREGADOS
            if (_items.isNotEmpty) ...[
              const Divider(height: 28),
              for (final item in _items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('SKU: ${item.sku}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.quantity == item.quantity.roundToDouble()
                            ? item.quantity.toInt().toString()
                            : item.quantity.toString(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.navy,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Quitar',
                        icon: const Icon(Icons.delete_outline,
                            color: AppTheme.red),
                        onPressed: _isSaving
                            ? null
                            : () => setState(() => _items.remove(item)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Lista de coincidencias debajo del buscador.
  Widget _buildProductOptions() {
    if (_selectedProductId != null) return const SizedBox.shrink();

    final hasQuery = _productQuery.trim().isNotEmpty;

    // Sin categoría y sin texto no hay nada que listar todavía.
    if (_selectedCategoryId == null && !hasQuery) {
      return Padding(
        padding: const EdgeInsets.only(top: 8, left: 4),
        child: Text(
          'Elige una categoría o escribe para buscar.',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
      );
    }

    final options = _filteredProducts;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: options.isEmpty
          ? const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Sin resultados.'),
      )
          : ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: options.length,
          separatorBuilder: (_, __) =>
              Divider(height: 1, color: Colors.grey.shade200),
          itemBuilder: (context, index) {
            final p = options[index];

            return ListTile(
              dense: true,
              title: Text(
                p['name'].toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('SKU: ${p['sku'] ?? ''}'),
              onTap: () => _selectProduct(p),
            );
          },
        ),
      ),
    );
  }

  /// Franja con el stock actual del producto elegido en el almacén elegido.
  Widget _stockInfo() {
    if (_selectedProductId == null) return const SizedBox.shrink();

    final product = _products.firstWhere(
          (p) => p['id'].toString() == _selectedProductId,
      orElse: () => <String, dynamic>{},
    );
    final unit = product['unit_code']?.toString() ?? '';

    final stock = _currentStock;
    final isEmpty = stock != null && stock <= 0;
    final color = isEmpty ? AppTheme.red : AppTheme.navy;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Row(
        children: [
          Icon(Icons.inventory_outlined, size: 20, color: color),
          const SizedBox(width: 10),
          const Text('Stock actual: '),
          if (_loadingStock)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (_selectedWarehouseId == null)
            Text(
              'selecciona un almacén',
              style: TextStyle(color: Colors.grey.shade600),
            )
          else if (stock == null)
              const Text('—')
            else
              Text(
                '${stock == stock.roundToDouble() ? stock.toInt() : stock} $unit',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: color,
                ),
              ),
        ],
      ),
    );
  }
}