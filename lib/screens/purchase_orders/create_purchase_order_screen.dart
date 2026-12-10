import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/purchase_orders_service.dart';
import '../../services/warehouse_movements_service.dart';
import 'import_purchase_document_screen.dart';

class CreatePurchaseOrderScreen extends StatefulWidget {
  const CreatePurchaseOrderScreen({super.key});

  @override
  State<CreatePurchaseOrderScreen> createState() =>
      _CreatePurchaseOrderScreenState();
}

class _CreatePurchaseOrderScreenState extends State<CreatePurchaseOrderScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();

  final WarehouseMovementsService _warehouseService =
      WarehouseMovementsService();

  late Future<List<Map<String, dynamic>>> _warehousesFuture;

  String? _selectedWarehouseId;

  late Future<List<Map<String, dynamic>>> _suppliersFuture;

  String? _selectedSupplierId;

  late Future<List<Map<String, dynamic>>> _productsFuture;

  String? _selectedProductId;

  List<Map<String, dynamic>> _availableProducts = [];

  final TextEditingController _quantityController = TextEditingController();

  final TextEditingController _unitCostController = TextEditingController();

  final List<Map<String, dynamic>> _orderItems = [];

  bool _isSaving = false;

  // ==========================================
  // INICIALIZACIÓN
  // ==========================================

  @override
  void initState() {
    super.initState();

    _suppliersFuture = _service.getSuppliers();

    _warehousesFuture = _warehouseService.getWarehouses().then((list) {
      // Si el usuario solo tiene un almacén,
      // queda preseleccionado.
      if (list.length == 1) {
        _selectedWarehouseId = list.first['id'].toString();
      }

      return list;
    });

    _productsFuture = _service.getProducts().then((products) {
      _availableProducts = products;
      return products;
    });
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _unitCostController.dispose();
    super.dispose();
  }

  // ==========================================
  // CALCULAR TOTAL DE LA ORDEN
  // ==========================================

  double get _orderTotal {
    return _orderItems.fold<double>(
      0.0,
      (total, item) =>
          total + (item['quantity'] as double) * (item['unit_cost'] as double),
    );
  }

  // ==========================================
  // AGREGAR PRODUCTO MANUALMENTE
  // ==========================================

  void _addProduct() {
    if (_isSaving) return;

    final productId = _selectedProductId;

    final quantity = double.tryParse(
      _quantityController.text.trim().replaceAll(',', '.'),
    );

    final unitCost = double.tryParse(
      _unitCostController.text.trim().replaceAll(',', '.'),
    );

    if (productId == null ||
        quantity == null ||
        !quantity.isFinite ||
        quantity <= 0 ||
        unitCost == null ||
        !unitCost.isFinite ||
        unitCost < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona un producto e ingresa '
            'cantidad y costo válidos.',
          ),
        ),
      );

      return;
    }

    if (_orderItems.any((item) => item['product_id'] == productId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este producto ya está agregado a la orden.'),
        ),
      );

      return;
    }

    final product = _availableProducts.firstWhere(
      (p) => p['id'].toString() == productId,
    );

    setState(() {
      _orderItems.add({
        'product_id': productId,
        'product_name': product['name'].toString(),
        'quantity': quantity,
        'unit_cost': unitCost,
      });

      _selectedProductId = null;
      _quantityController.clear();
      _unitCostController.clear();
    });
  }

  // ==========================================
  // GUARDAR ORDEN MANUAL
  // ==========================================

  Future<void> _saveOrder() async {
    if (_isSaving) return;

    if (_selectedSupplierId == null ||
        _selectedWarehouseId == null ||
        _orderItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona almacén, proveedor y agrega '
            'al menos un producto.',
          ),
        ),
      );

      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final items = _orderItems.map((item) {
        return <String, dynamic>{
          'product_id': item['product_id'],
          'quantity': item['quantity'],
          'unit_cost': item['unit_cost'],
        };
      }).toList();

      final orderId = await _service.createPurchaseOrder(
        supplierId: _selectedSupplierId!,
        warehouseId: _selectedWarehouseId!,
        items: items,
        notes: 'Orden registrada desde StockFlow - HU-01',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Orden creada correctamente: '
            '${orderId.substring(0, 8)}',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al registrar la orden: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ==========================================
  // ABRIR PANTALLA DE IMPORTACIÓN
  // ==========================================

  Future<void> _openImportDocument() async {
    if (_isSaving) return;

    // Proteger los datos ingresados manualmente.
    final hasManualDraft =
        _orderItems.isNotEmpty ||
        _selectedSupplierId != null ||
        _selectedProductId != null ||
        _quantityController.text.trim().isNotEmpty ||
        _unitCostController.text.trim().isNotEmpty;

    if (hasManualDraft) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Importar documento'),
          content: const Text(
            'Ya tienes información ingresada manualmente. '
            'Si completas una orden mediante importación, '
            'la orden manual actual no se guardará.\n\n'
            '¿Deseas continuar?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.navy,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Continuar'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;
    }

    if (!mounted) return;

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ImportPurchaseDocumentScreen()),
    );

    if (!mounted) return;

    // Si se generó una orden mediante importación,
    // regresar al listado para actualizarlo.
    if (result == true) {
      Navigator.pop(context, true);
    }
  }

  // ==========================================
  // TARJETA DE IMPORTACIÓN
  // ==========================================

  Widget _buildImportDocumentCard() {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.navy, width: 1.2),
      ),
      child: InkWell(
        onTap: _isSaving ? null : _openImportDocument,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppTheme.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.upload_file_outlined,
                  color: AppTheme.navy,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Importar documento',
                      style: TextStyle(
                        color: AppTheme.navy,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Completa automáticamente tu orden '
                      'desde un archivo Excel o PDF.',
                      style: TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: AppTheme.navy),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // SEPARADOR DEL REGISTRO MANUAL
  // ==========================================

  Widget _buildManualOrderDivider() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          Expanded(child: Divider(color: Colors.grey.shade300)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'O registra manualmente',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: Divider(color: Colors.grey.shade300)),
        ],
      ),
    );
  }

  // ==========================================
  // INTERFAZ PRINCIPAL
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Nueva orden de compra'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==================================
            // ENCABEZADO
            // ==================================

            const Text(
              'Registrar orden de compra',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Importa una cotización o selecciona el '
              'almacén, proveedor y productos '
              'manualmente.',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 24),

            // ==================================
            // NUEVA OPCIÓN DE IMPORTACIÓN
            // ==================================
            _buildImportDocumentCard(),

            _buildManualOrderDivider(),

            // ==================================
            // ALMACÉN DE DESTINO
            // ==================================
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Almacén de destino',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _warehousesFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Text(
                            'Error al cargar almacenes: '
                            '${snapshot.error}',
                            style: const TextStyle(color: Colors.red),
                          );
                        }

                        final warehouses = snapshot.data ?? [];

                        if (warehouses.isEmpty) {
                          return const Text('No hay almacenes disponibles.');
                        }

                        return DropdownButtonFormField<String>(
                          initialValue: _selectedWarehouseId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Seleccionar almacén',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.warehouse_outlined),
                          ),
                          items: warehouses.map((warehouse) {
                            return DropdownMenuItem<String>(
                              value: warehouse['id'].toString(),
                              child: Text(
                                warehouse['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: _isSaving
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedWarehouseId = value;
                                  });
                                },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ==================================
            // PROVEEDOR
            // ==================================
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Proveedor',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _suppliersFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Text(
                            'Error al cargar proveedores: '
                            '${snapshot.error}',
                            style: const TextStyle(color: Colors.red),
                          );
                        }

                        final suppliers = snapshot.data ?? [];

                        if (suppliers.isEmpty) {
                          return const Text('No hay proveedores disponibles.');
                        }

                        return DropdownButtonFormField<String>(
                          initialValue: _selectedSupplierId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Seleccionar proveedor',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.local_shipping_outlined),
                          ),
                          items: suppliers.map((supplier) {
                            return DropdownMenuItem<String>(
                              value: supplier['id'].toString(),
                              child: Text(
                                supplier['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: _isSaving
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedSupplierId = value;
                                  });
                                },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ==================================
            // PRODUCTOS
            // ==================================
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Productos',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),

                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _productsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        if (snapshot.hasError) {
                          return Text(
                            'Error al cargar productos: '
                            '${snapshot.error}',
                            style: const TextStyle(color: Colors.red),
                          );
                        }

                        final products = snapshot.data ?? [];

                        if (products.isEmpty) {
                          return const Text('No hay productos disponibles.');
                        }

                        return DropdownButtonFormField<String>(
                          key: ValueKey(_selectedProductId),
                          initialValue: _selectedProductId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Seleccionar producto',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.inventory_2_outlined),
                          ),
                          items: products.map((product) {
                            return DropdownMenuItem<String>(
                              value: product['id'].toString(),
                              child: Text(
                                '${product['name']} '
                                '(${product['sku']})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: _isSaving
                              ? null
                              : (value) {
                                  setState(() {
                                    _selectedProductId = value;
                                  });
                                },
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    // ==========================
                    // CANTIDAD Y COSTO UNITARIO
                    // ==========================
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _quantityController,
                            enabled: !_isSaving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Cantidad',
                              hintText: 'Ej. 20',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.numbers),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _unitCostController,
                            enabled: !_isSaving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Costo unitario',
                              hintText: 'Ej. 4.50',
                              border: OutlineInputBorder(),
                              prefixText: 'S/ ',
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _addProduct,
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar producto'),
                    ),

                    const SizedBox(height: 16),

                    // ==========================
                    // PRODUCTOS AGREGADOS
                    // ==========================
                    ..._orderItems.map((item) {
                      final quantity = item['quantity'] as double;

                      final unitCost = item['unit_cost'] as double;

                      final subtotal = quantity * unitCost;

                      return Card(
                        color: Colors.grey.shade50,
                        child: ListTile(
                          title: Text(
                            item['product_name'].toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'Cantidad: $quantity  |  '
                            'Costo: S/ '
                            '${unitCost.toStringAsFixed(2)}'
                            '\nSubtotal: S/ '
                            '${subtotal.toStringAsFixed(2)}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Quitar producto',
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                            onPressed: _isSaving
                                ? null
                                : () {
                                    setState(() {
                                      _orderItems.remove(item);
                                    });
                                  },
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ==================================
            // TOTAL DE LA ORDEN
            // ==================================
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total de la orden',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'S/ ${_orderTotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ==================================
            // REGISTRAR ORDEN MANUAL
            // ==================================
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed:
                    _isSaving ||
                        _selectedWarehouseId == null ||
                        _selectedSupplierId == null ||
                        _orderItems.isEmpty
                    ? null
                    : _saveOrder,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isSaving ? 'Registrando...' : 'Registrar orden'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
