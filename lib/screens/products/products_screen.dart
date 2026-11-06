import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/screens/products/product_inventory_alert_settings.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import 'categories_screen.dart';
import 'custom_fields_screen.dart';
import 'delete_products_dialog.dart';
import 'product_form_screen.dart';
import 'variants_form_screen.dart';
import 'label_printing_screen.dart';
import '../../models/organization.dart';
import '../../services/organization_service.dart';
import '../../services/inventory_service.dart';
import '../../models/inventory_item.dart';

class ProductsScreen extends StatefulWidget {
  final String? initialOrganizationId;
  final String? initialWarehouseId;

  const ProductsScreen({
    super.key,
    this.initialOrganizationId,
    this.initialWarehouseId,
  });

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _selectedCategoryId;
  String? _selectedOrganizationId;
  String? _selectedWarehouseId;

  bool _isInventoryMode = false;

  late Future<List<Organization>> _organizationsFuture;
  Future<List<InventoryItem>>? _inventoryFuture;

  final Set<String> _selectedIds = {};
  bool get _selecting => _selectedIds.isNotEmpty;

  late InventoryService _inventoryService;

  @override
  void initState() {
    super.initState();

    // Initialize with passed values or fallback to profile organization if available
    _selectedOrganizationId = widget.initialOrganizationId;
    _selectedWarehouseId = widget.initialWarehouseId;

    // Fallback safeguard if organizationId wasn't passed via constructor route
    if (_selectedOrganizationId == null) {
      final profile = context.read<AuthProvider>().profile;
      // If your AppProfile has an organizationId field, assign it here:
      // _selectedOrganizationId = profile?.organizationId;
    }

    // If a warehouse was passed, default to Inventory Mode automatically
    if (_selectedWarehouseId != null && _selectedWarehouseId!.isNotEmpty) {
      _isInventoryMode = true;
    }

    _organizationsFuture =
        context.read<OrganizationService>().listOrganizations();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProductsProvider>().loadAll();

      // Automatically load inventory if we have both IDs
      if (_isInventoryMode && _selectedOrganizationId != null && _selectedWarehouseId != null) {
        _loadInventory();
      }
    });

    _inventoryService = context.read<InventoryService>();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadInventory() {
    if (_selectedOrganizationId != null && _selectedWarehouseId != null) {
      setState(() {
        _inventoryFuture = _inventoryService.getAvailableProducts(
          organizationId: _selectedOrganizationId!,
          warehouseId: _selectedWarehouseId!,
        ) as Future<List<InventoryItem>>?;
      });
    }
  }

  Future<void> _openForm() async {
    final withVariants = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('Producto simple'),
              onTap: () => Navigator.pop(sheetContext, false),
            ),
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Producto con variantes'),
              subtitle: const Text('Tallas, colores, sabores, presentaciones…'),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ],
        ),
      ),
    );

    if (withVariants == null || !mounted) return;

    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => withVariants
            ? const VariantsFormScreen()
            : const ProductFormScreen(),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto creado correctamente.')),
      );
    }
  }

  // ---------------------------------------------------------------------
  // SELECCIÓN MÚLTIPLE Y BORRADO (Solo para Catálogo)
  // ---------------------------------------------------------------------

  void _toggleSelected(String id) {
    setState(() {
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
    });
  }

  Future<void> _deleteSelected() async {
    final provider = context.read<ProductsProvider>();
    final selected =
    provider.products.where((p) => _selectedIds.contains(p.id)).toList();

    if (selected.isEmpty) return;

    final ok = await showDeleteProductsDialog(
      context,
      selected.map((p) => p.name).toList(),
    );

    if (!ok || !mounted) return;

    try {
      await provider.deleteProducts(selected.map((p) => p.id).toList());

      if (!mounted) return;

      setState(_selectedIds.clear);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selected.length == 1
                ? 'Producto eliminado.'
                : '${selected.length} productos eliminados.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar: $e')),
      );
    }
  }

  AppBar _selectionAppBar(List<Product> visible) {
    final allSelected = visible.isNotEmpty &&
        visible.every((p) => _selectedIds.contains(p.id));

    return AppBar(
      backgroundColor: AppTheme.navy,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: 'Cancelar selección',
        icon: const Icon(Icons.close),
        onPressed: () => setState(_selectedIds.clear),
      ),
      title: Text(
        '${_selectedIds.length} seleccionado(s)',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
        IconButton(
          tooltip: allSelected ? 'Quitar selección' : 'Seleccionar todos',
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          onPressed: () => setState(() {
            if (allSelected) {
              _selectedIds.clear();
            } else {
              _selectedIds.addAll(visible.map((p) => p.id));
            }
          }),
        ),
        IconButton(
          tooltip: 'Eliminar',
          icon: const Icon(Icons.delete_outline),
          onPressed: _deleteSelected,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();
    final profile = context.watch<AuthProvider>().profile;

    final canManage = profile?.role == AppRole.sysadmin ||
        profile?.role == AppRole.jefePlanta;

    final organizationProducts = provider.products.where((p) {
      return _selectedOrganizationId == null ||
          p.organizationId == _selectedOrganizationId;
    }).toList();

    final q = _query.trim().toLowerCase();

    final filteredProducts = organizationProducts.where((p) {
      final matchesCategory = _selectedCategoryId == null ||
          p.categoryId == _selectedCategoryId;

      final matchesSearch = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q) ||
          p.customFields.values.any(
                (v) => v.toLowerCase().contains(q),
          );

      return matchesCategory && matchesSearch;
    }).toList();

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selectedIds.clear);
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: _selecting && !_isInventoryMode
            ? _selectionAppBar(filteredProducts)
            : AppBar(
          title: Text(
            _isInventoryMode ? 'Inventario de Almacén' : 'Productos',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppTheme.navy,
          foregroundColor: Colors.white,
          actions: [
            // Botón para alternar entre Catálogo e Inventario
            IconButton(
              tooltip: _isInventoryMode
                  ? 'Ver Catálogo de Productos'
                  : 'Ver Inventario en Almacén',
              icon: Icon(_isInventoryMode
                  ? Icons.inventory_2
                      : Icons.warehouse_outlined),
              onPressed: () {
                setState(() {
                  _isInventoryMode = !_isInventoryMode;
                  _selectedIds.clear();
                  if (_isInventoryMode && _selectedWarehouseId != null) {
                    _loadInventory();
                  }
                });
              },
            ),
            if (!_isInventoryMode && canManage) ...[
              IconButton(
                tooltip: 'Imprimir etiquetas',
                icon: const Icon(Icons.print_outlined),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LabelPrintingScreen(),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Campos personalizados',
                icon: const Icon(Icons.tune),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CustomFieldsScreen(),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Categorías',
                icon: const Icon(Icons.category_outlined),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CategoriesScreen(),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
        floatingActionButton: canManage && !_selecting && !_isInventoryMode
            ? FloatingActionButton.extended(
          backgroundColor: AppTheme.green,
          foregroundColor: Colors.white,
          onPressed: _openForm,
          icon: const Icon(Icons.add),
          label: const Text('Nuevo producto'),
        )
            : null,
        body: Column(
          children: [

            // Barra de búsqueda común
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: _isInventoryMode
                      ? 'Buscar en inventario...'
                      : 'Buscar por nombre, SKU o código de barras',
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

            // Categorías (Solo en modo Catálogo)
            if (!_isInventoryMode)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('Todas (${organizationProducts.length})'),
                        selected: _selectedCategoryId == null,
                        onSelected: (_) {
                          setState(() => _selectedCategoryId = null);
                        },
                      ),
                    ),
                    for (final category in provider.categories)
                      if (organizationProducts.any(
                            (p) => p.categoryId == category.id,
                      ))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${category.name} (${organizationProducts.where((p) => p.categoryId == category.id).length})',
                            ),
                            selected: _selectedCategoryId == category.id,
                            onSelected: (_) {
                              setState(() {
                                _selectedCategoryId = category.id;
                              });
                            },
                          ),
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 8),

            // Cuerpo dinámico según el modo
            Expanded(
              child: _isInventoryMode
                  ? _buildInventoryBody(provider)
                  : _buildProductBody(provider, filteredProducts, canManage),
            ),
          ],
        ),
      ),
    );
  }

  // Vista de Catálogo de Productos (Original)
  Widget _buildProductBody(
      ProductsProvider provider,
      List<Product> products,
      bool canManage,
      ) {
    if (provider.isLoading && provider.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null && provider.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                'No se pudieron cargar los productos.',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(provider.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: provider.loadAll,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: provider.loadAll,
      child: products.isEmpty
          ? ListView(
        children: const [
          SizedBox(height: 120),
          Center(child: Text('No hay productos para mostrar.')),
        ],
      )
          : ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];

          return _ProductCard(
            product: product,
            categoryName: provider.categoryName(product.categoryId),
            unitName: provider.unitName(product.unitCode),
            customLines: provider.customFieldLines(product),
            selected: _selectedIds.contains(product.id),
            onLongPress:
            canManage ? () => _toggleSelected(product.id) : null,
            onTap: () {
              if (_selecting) {
                _toggleSelected(product.id);
                return;
              }

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductFormScreen(
                    readingProduct: product,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // Vista de Inventario de Almacén
  Widget _buildInventoryBody(ProductsProvider provider) {
    if (_selectedOrganizationId == null || _selectedWarehouseId == null || _selectedWarehouseId!.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            'Por favor, selecciona una organización e ingresa un ID de almacén válido para consultar el inventario.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ),
      );
    }

    if (_inventoryFuture == null) {
      return const Center(child: Text('Presiona consultar para ver el inventario.'));
    }

    return FutureBuilder<List<InventoryItem>>(
      future: _inventoryFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Error al cargar inventario: ${snapshot.error}',
                  textAlign: TextAlign.center),
            ),
          );
        }

        final items = snapshot.data ?? [];

        if (items.isEmpty) {
          return const Center(
              child: Text('No hay stock disponible en este almacén.'));
        }

        // Filtrar localmente por búsqueda si hay texto
        final q = _query.trim().toLowerCase();
        final filteredItems = items.where((item) {
          if (q.isEmpty) return true;

          // Find the matching product in the provider to get its name and SKU
          final matchingProduct = provider.products
              .where((p) => p.id == item.productId)
              .firstOrNull;

          final productName = matchingProduct?.name.toLowerCase() ?? '';
          final productSku = matchingProduct?.sku.toLowerCase() ?? '';
          final barcode = (matchingProduct?.barcode ?? '').toLowerCase();

          // Match against name, SKU, or barcode
          return productName.contains(q) ||
              productSku.contains(q) ||
              barcode.contains(q) ||
              item.productId.toLowerCase().contains(q); // Fallback to ID check if needed
        }).toList();

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
          itemCount: filteredItems.length,
          itemBuilder: (context, index) {
            final item = filteredItems[index];

            // Buscar nombre del producto desde el provider si está cargado
            final matchingProduct = provider.products.where((p) => p.id == item.productId).firstOrNull;
            final productName = matchingProduct?.name ?? 'Producto ID: ${item.productId.substring(0, 8)}...';
            final productSku = matchingProduct?.sku ?? 'SKU no disponible';

            return _InventoryCard(
              item: item,
              productName: productName,
              sku: productSku,
              onTap: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductInventoryAlertSettings(
                      organizationId: _selectedOrganizationId!,
                      warehouseId: _selectedWarehouseId!,
                      productId: item.productId,
                      productName: matchingProduct?.name,
                      productSku: matchingProduct?.sku,
                      // PASS THE CURRENT VALUES HERE:
                      initialIdealAmount: item.idealAmount,
                      initialAlertThreshold: item.alertThreshold,
                    ),
                  ),
                );

                if (updated == true && mounted) {
                  _loadInventory();
                }
              },
            );
          },
        );
      },
    );
  }
}

// Tarjeta para el Catálogo de Productos
class _ProductCard extends StatelessWidget {
  final Product product;
  final String categoryName;
  final String unitName;
  final List<String> customLines;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ProductCard({
    required this.product,
    required this.categoryName,
    required this.unitName,
    required this.customLines,
    required this.onTap,
    this.selected = false,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: selected ? AppTheme.navy.withValues(alpha: 0.06) : Colors.white,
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
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.navy
                : AppTheme.navy.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            selected ? Icons.check : Icons.inventory_2_outlined,
            color: selected ? Colors.white : AppTheme.navy,
          ),
        ),
        title: Text(
          product.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.navy,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SKU: ${product.sku}'),
              for (final line in customLines) Text(line),
              if (product.barcode != null && product.barcode!.isNotEmpty)
                Text('Código: ${product.barcode}'),
              Text(
                '$categoryName\n$unitName',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

class _InventoryCard extends StatelessWidget {
  final InventoryItem item;
  final String productName;
  final String sku;
  final VoidCallback onTap;

  const _InventoryCard({
    required this.item,
    required this.productName,
    required this.sku,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ideal = item.idealAmount ?? 50.0;
    final progress = (item.amount / ideal).clamp(0.0, 1.0);

    // Estado de stock de ejemplo
    final isLow = item.amount <= (item.alertThreshold ?? 10.0);
    final statusText = isLow ? 'Stock Bajo' : 'En Stock';
    final statusColor = isLow ? Colors.orange : Colors.green;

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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        productName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppTheme.navy,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('SKU: $sku', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Stock actual ', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    Text(
                      '${item.amount.toStringAsFixed(0)} / ${ideal.toStringAsFixed(0)} un.',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}








/*
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import 'categories_screen.dart';
import 'custom_fields_screen.dart';
import 'delete_products_dialog.dart';
import 'product_form_screen.dart';
import 'variants_form_screen.dart';
import 'label_printing_screen.dart';
import '../../models/organization.dart';
import '../../services/organization_service.dart';
import '../../services/inventory_service.dart' ;
import '../../models/inventory_item.dart' ;

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _selectedCategoryId;
  String? _selectedOrganizationId;
  late Future<List<Organization>> _organizationsFuture;

  /// IDs de los productos seleccionados (selección múltiple).
  final Set<String> _selectedIds = {};
  bool get _selecting => _selectedIds.isNotEmpty;

  late InventoryService _inventoryService ;

  @override
  void initState() {
    super.initState();
    _organizationsFuture =
        context.read<OrganizationService>().listOrganizations();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProductsProvider>().loadAll();
    });

    _inventoryService = context.read<InventoryService> () ;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openForm() async {
    final withVariants = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('Producto simple'),
              onTap: () => Navigator.pop(sheetContext, false),
            ),
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Producto con variantes'),
              subtitle: const Text('Tallas, colores, sabores, presentaciones…'),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ],
        ),
      ),
    );

    if (withVariants == null || !mounted) return;

    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => withVariants
            ? const VariantsFormScreen()
            : const ProductFormScreen(),
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto creado correctamente.')),
      );
    }
  }

  // ---------------------------------------------------------------------
  // SELECCIÓN MÚLTIPLE Y BORRADO
  // ---------------------------------------------------------------------

  void _toggleSelected(String id) {
    setState(() {
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
    });
  }

  Future<void> _deleteSelected() async {
    final provider = context.read<ProductsProvider>();
    final selected =
    provider.products.where((p) => _selectedIds.contains(p.id)).toList();

    if (selected.isEmpty) return;

    final ok = await showDeleteProductsDialog(
      context,
      selected.map((p) => p.name).toList(),
    );

    if (!ok || !mounted) return;

    try {
      await provider.deleteProducts(selected.map((p) => p.id).toList());

      if (!mounted) return;

      setState(_selectedIds.clear);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selected.length == 1
                ? 'Producto eliminado.'
                : '${selected.length} productos eliminados.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo eliminar: $e')),
      );
    }
  }

  AppBar _selectionAppBar(List<Product> visible) {
    final allSelected = visible.isNotEmpty &&
        visible.every((p) => _selectedIds.contains(p.id));

    return AppBar(
      backgroundColor: AppTheme.navy,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: 'Cancelar selección',
        icon: const Icon(Icons.close),
        onPressed: () => setState(_selectedIds.clear),
      ),
      title: Text(
        '${_selectedIds.length} seleccionado(s)',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
        IconButton(
          tooltip: allSelected ? 'Quitar selección' : 'Seleccionar todos',
          icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
          onPressed: () => setState(() {
            if (allSelected) {
              _selectedIds.clear();
            } else {
              _selectedIds.addAll(visible.map((p) => p.id));
            }
          }),
        ),
        IconButton(
          tooltip: 'Eliminar',
          icon: const Icon(Icons.delete_outline),
          onPressed: _deleteSelected,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();
    final profile = context.watch<AuthProvider>().profile;

    // El almacenero NO puede crear ni eliminar productos por ahora.
    final canManage = profile?.role == AppRole.sysadmin ||
        profile?.role == AppRole.jefePlanta;

    final organizationProducts = provider.products.where((p) {
      return _selectedOrganizationId == null ||
          p.organizationId == _selectedOrganizationId;
    }).toList();

    final q = _query.trim().toLowerCase();

    final filtered = organizationProducts.where((p) {
      final matchesCategory = _selectedCategoryId == null ||
          p.categoryId == _selectedCategoryId;

      final matchesSearch = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q) ||
          p.customFields.values.any(
                (v) => v.toLowerCase().contains(q),
          );

      return matchesCategory && matchesSearch;
    }).toList();

    // "Atrás" cierra primero el modo selección.
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selectedIds.clear);
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: _selecting
            ? _selectionAppBar(filtered)
            : AppBar(
          title: const Text(
            'Productos',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppTheme.navy,
          foregroundColor: Colors.white,
          actions: [
            if (canManage)
              IconButton(
                tooltip: 'Imprimir etiquetas',
                icon: const Icon(Icons.print_outlined),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LabelPrintingScreen(),
                    ),
                  );
                },
              ),
            if (canManage)
              IconButton(
                tooltip: 'Campos personalizados',
                icon: const Icon(Icons.tune),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CustomFieldsScreen(),
                    ),
                  );
                },
              ),
            if (canManage)
              IconButton(
                tooltip: 'Categorías',
                icon: const Icon(Icons.category_outlined),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CategoriesScreen(),
                    ),
                  );
                },
              ),
          ],
        ),
        floatingActionButton: canManage && !_selecting
            ? FloatingActionButton.extended(
          backgroundColor: AppTheme.green,
          foregroundColor: Colors.white,
          onPressed: _openForm,
          icon: const Icon(Icons.add),
          label: const Text('Nuevo producto'),
        )
            : null,
        body: Column(
          children: [
            if (profile?.role == AppRole.sysadmin)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: FutureBuilder<List<Organization>>(
                  future: _organizationsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text(
                        'Error al cargar organizaciones: ${snapshot.error}',
                      );
                    }

                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }

                    final organizations = snapshot.data!;

                    return DropdownButtonFormField<String>(
                      key: ValueKey(_selectedOrganizationId),
                      initialValue: _selectedOrganizationId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Organización',
                        prefixIcon: Icon(Icons.business_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: 'all',
                          child: Text('Todas las organizaciones'),
                        ),
                        ...organizations.map(
                              (organization) => DropdownMenuItem<String>(
                            value: organization.id,
                            child: Text(
                              organization.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _selectedOrganizationId =
                          value == 'all' ? null : value;
                          _selectedCategoryId = null;
                          _selectedIds.clear();
                        });
                      },
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Buscar por nombre, SKU o código de barras',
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
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('Todas (${organizationProducts.length})'),
                      selected: _selectedCategoryId == null,
                      onSelected: (_) {
                        setState(() => _selectedCategoryId = null);
                      },
                    ),
                  ),
                  for (final category in provider.categories)
                    if (organizationProducts.any(
                          (p) => p.categoryId == category.id,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${category.name} '
                                '(${organizationProducts.where(
                                  (p) => p.categoryId == category.id,
                            ).length})',
                          ),
                          selected: _selectedCategoryId == category.id,
                          onSelected: (_) {
                            setState(() {
                              _selectedCategoryId = category.id;
                            });
                          },
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildBody(provider, filtered, canManage)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
      ProductsProvider provider,
      List<Product> products,
      bool canManage,
      ) {
    if (provider.isLoading && provider.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null && provider.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                'No se pudieron cargar los productos.',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(provider.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: provider.loadAll,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: provider.loadAll,
      child: products.isEmpty
          ? ListView(
        children: const [
          SizedBox(height: 120),
          Center(child: Text('No hay productos para mostrar.')),
        ],
      )
          : ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];

          return _ProductCard(
            product: product,
            categoryName: provider.categoryName(product.categoryId),
            unitName: provider.unitName(product.unitCode),
            customLines: provider.customFieldLines(product),
            selected: _selectedIds.contains(product.id),
            onLongPress:
            canManage ? () => _toggleSelected(product.id) : null,
            onTap: () {
              if (_selecting) {
                _toggleSelected(product.id);
                return;
              }

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductFormScreen(
                    readingProduct: product,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final String categoryName;
  final String unitName;
  final List<String> customLines;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ProductCard({
    required this.product,
    required this.categoryName,
    required this.unitName,
    required this.customLines,
    required this.onTap,
    this.selected = false,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: selected ? AppTheme.navy.withValues(alpha: 0.06) : Colors.white,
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
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.navy
                : AppTheme.navy.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            selected ? Icons.check : Icons.inventory_2_outlined,
            color: selected ? Colors.white : AppTheme.navy,
          ),
        ),
        title: Text(
          product.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.navy,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SKU: ${product.sku}'),
              for (final line in customLines) Text(line),
              if (product.barcode != null && product.barcode!.isNotEmpty)
                Text('Código: ${product.barcode}'),
              Text(
                '$categoryName • $unitName',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

 */