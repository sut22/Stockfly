import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/screens/inventory/inventory_override_screen.dart';
import 'package:stockfly/screens/movements/movements_screen.dart';
import 'package:stockfly/screens/products/product_inventory_alert_settings.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import 'categories_screen.dart';
import 'custom_fields_screen.dart';
import 'delete_products_dialog.dart';
import 'product_audit_screen.dart';
import 'product_form_screen.dart';
import 'variants_form_screen.dart';
import 'label_printing_screen.dart';
import '../../models/organization.dart';
import '../../services/organization_service.dart';
import '../../services/inventory_service.dart';
import 'package:stockfly/models/inventory_item.dart';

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

        // Filtrar localmente por búsqueda si hay texto
        final query = _query.trim().toLowerCase();
        final filteredItemsByAlert = items.where((item) {
          if (query.isEmpty) return true;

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
              item.productId.toLowerCase().contains(q);
        }).toList();



        // 1. Filter locally by search text once
        final alertQuery = _query.trim().toLowerCase();
        final filteredItemsByQuery = items.where((item) {
          if (alertQuery.isEmpty) return true;

          final matchingProduct = provider.products
              .where((p) => p.id == item.productId)
              .firstOrNull;

          final productName = matchingProduct?.name.toLowerCase() ?? '';
          final productSku = matchingProduct?.sku.toLowerCase() ?? '';
          final barcode = (matchingProduct?.barcode ?? '').toLowerCase();

          return productName.contains(q) ||
              productSku.contains(q) ||
              barcode.contains(q) ||
              item.productId.toLowerCase().contains(q);
        }).toList();

        // 2. Sort low-stock items first
        bool isLowStock(InventoryItem item) =>
            item.amount < (item.alertThreshold ?? 10.0);

        filteredItemsByQuery.sort((a, b) {
          final aLow = isLowStock(a);
          final bLow = isLowStock(b);

          if (aLow == bLow) {
            final aRatio =
                a.amount / ((a.idealAmount ?? 1.0) <= 0 ? 1.0 : a.idealAmount!);
            final bRatio =
                b.amount / ((b.idealAmount ?? 1.0) <= 0 ? 1.0 : b.idealAmount!);
            return aRatio.compareTo(bRatio);
          }
          return aLow ? -1 : 1;
        });



        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
          itemCount: filteredItemsByQuery.length,
          itemBuilder: (context, index) {
            final item = filteredItemsByQuery[index];

            // Buscar nombre del producto desde el provider si está cargado
            final matchingProduct = provider.products.where((p) => p.id == item.productId).firstOrNull;
            final productName = matchingProduct?.name ?? 'Producto ID: ${item.productId.substring(0, 8)}...';
            final productSku = matchingProduct?.sku ?? 'SKU no disponible';

            final role = context.read<AuthProvider>().profile?.role;
            final canAudit =
                role == AppRole.sysadmin || role == AppRole.jefePlanta;

            return _InventoryCard(
              item: item,
              productName: productName,
              sku: productSku,
              onOpenHistory: canAudit
                  ? () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductAuditScreen(
                    productId: item.productId,
                    productName: matchingProduct?.name ?? productName,
                    productSku: matchingProduct?.sku ?? productSku,
                    organizationId: _selectedOrganizationId!,
                    initialWarehouseId: _selectedWarehouseId,
                  ),
                ),
              )
                  : null,
              onTap: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MovementsScreen(/*
                      organizationId: _selectedOrganizationId!,
                      warehouseId: _selectedWarehouseId!,
                      productId: item.productId,
                      productName: matchingProduct?.name ?? productName,*/
                    ),
                  ),
                );

                if (updated == true && mounted) {
                  _loadInventory();
                }
              },
              onOpenOverride: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InventoryOverrideScreen(
                      organizationId: _selectedOrganizationId!,
                      warehouseId: _selectedWarehouseId!,
                      productId: item.productId,
                      item: item,
                      productName: matchingProduct?.name ?? productName,
                      productSku: matchingProduct?.sku ?? productSku,
                    ),
                  ),
                );

                if (updated == true && mounted) {
                  _loadInventory();
                }
              },
              onOpenStockAlerts: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductInventoryAlertSettings(
                      organizationId: _selectedOrganizationId!,
                      warehouseId: _selectedWarehouseId!,
                      productId: item.productId,
                      productName: matchingProduct?.name,
                      productSku: matchingProduct?.sku,
                      initialIdealAmount: item.idealAmount,
                      initialAlertThreshold: item.alertThreshold,
                    ),
                  ),
                );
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
  final VoidCallback onOpenStockAlerts;
  final VoidCallback onOpenOverride;
  final VoidCallback? onOpenHistory;

  const _InventoryCard({
    required this.item,
    required this.productName,
    required this.sku,
    required this.onTap,
    required this.onOpenStockAlerts,
    required this.onOpenOverride,
    this.onOpenHistory,
  });

  Widget _actionIconButton({
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black87, width: 1.4),
          ),
          child: Icon(icon, size: 20, color: Colors.black87),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ideal = item.idealAmount ?? 1.0;
    final safeIdeal = ideal <= 0 ? 1.0 : ideal;
    final progress = (item.amount / safeIdeal).clamp(0.0, 1.0);

    final isLow = item.amount <= (item.alertThreshold ?? 10.0);
    final statusText = isLow ? 'Stock bajo' : 'En stock';
    final statusColor = isLow ? Colors.orange.shade700 : const Color(0xFF16A34A);
    final badgeBgColor = isLow
        ? Colors.orange.withValues(alpha: 0.18)
        : const Color(0xFF86EFAC).withValues(alpha: 0.55);
    final barColor = isLow ? Colors.orange.shade600 : const Color(0xFF84CC16);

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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: Name + SKU on left, Override + Movements buttons on right
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            productName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                              color: AppTheme.navy,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: $sku',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _actionIconButton(
                      context: context,
                      icon: Icons.edit_outlined,
                      tooltip: 'Ajustar / sobrescribir inventario',
                      onPressed: onOpenOverride,
                    ),
                    const SizedBox(width: 8),
                    _actionIconButton(
                      context: context,
                      icon: Icons.add_alert,
                      tooltip: 'Ajustar alerta de stock',
                      onPressed: onOpenStockAlerts,
                    ),
                    if (onOpenHistory != null) ...[
                      const SizedBox(width: 8),
                      _actionIconButton(
                        context: context,
                        icon: Icons.history,
                        tooltip: 'Historial de movimientos',
                        onPressed: onOpenHistory!,
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 10),

                // Green bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    minHeight: 6,
                  ),
                ),

                const SizedBox(height: 10),

                // Bottom row: Stock actual on left, status pill on right
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(fontSize: 16),
                        children: [
                          TextSpan(
                            text: 'Stock actual: ',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          TextSpan(
                            text: '${item.amount.toStringAsFixed(0)}/${ideal.toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBgColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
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