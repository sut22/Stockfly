
import 'package:flutter/material.dart';

import '../../services/warehouse_movements_service.dart';

class WarehouseMovementsScreen extends StatefulWidget {
  const WarehouseMovementsScreen({super.key});

  @override
  State<WarehouseMovementsScreen> createState() =>
      _WarehouseMovementsScreenState();
}

class _WarehouseMovementsScreenState
    extends State<WarehouseMovementsScreen> {
  final WarehouseMovementsService _service =
  WarehouseMovementsService();

  final TextEditingController _quantityController =
  TextEditingController();

  final TextEditingController _notesController =
  TextEditingController();

  late Future<List<Map<String, dynamic>>> _warehousesFuture;
  late Future<List<Map<String, dynamic>>> _productsFuture;

  String? _selectedWarehouseId;
  String? _selectedProductId;
  String _movementType = 'entry';

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _warehousesFuture = _service.getWarehouses();
    _productsFuture = _service.getProducts();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _saveMovement() async {
    if (_isSaving) return;

    final quantity = double.tryParse(
      _quantityController.text.trim().replaceAll(',', '.'),
    );

    if (_selectedWarehouseId == null ||
        _selectedProductId == null ||
        quantity == null ||
        !quantity.isFinite ||
        quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona almacén, producto y una cantidad válida',
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _service.registerMovement(
        warehouseId: _selectedWarehouseId!,
        productId: _selectedProductId!,
        movementType: _movementType,
        quantity: quantity,
        notes: _notesController.text.trim(),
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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
    finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF1E293B);

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Movimientos por almacén'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Registrar movimiento',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Selecciona el almacén y el producto para '
                  'registrar una entrada o salida de inventario.',
            ),
            const SizedBox(height: 24),

            // Selector de almacén
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _warehousesFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Error al cargar almacenes: ${snapshot.error}',
                  );
                }

                if (!snapshot.hasData) {
                  return const LinearProgressIndicator();
                }

                final warehouses = snapshot.data!;

                return DropdownButtonFormField<String>(
                  initialValue: _selectedWarehouseId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Almacén',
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
                  onChanged: (value) {
                    setState(() {
                      _selectedWarehouseId = value;
                    });
                  },
                );
              },
            ),
            const SizedBox(height: 16),

            // Selector de producto
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _productsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Error al cargar productos: ${snapshot.error}',
                  );
                }

                if (!snapshot.hasData) {
                  return const LinearProgressIndicator();
                }

                final products = snapshot.data!;

                return DropdownButtonFormField<String>(
                  initialValue: _selectedProductId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Producto',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.inventory_2_outlined),
                  ),
                  items: products.map((product) {
                    return DropdownMenuItem<String>(
                      value: product['id'].toString(),
                      child: Text(
                        '${product['name']} (${product['sku']})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedProductId = value;
                    });
                  },
                );
              },
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: _movementType,
              decoration: const InputDecoration(
                labelText: 'Tipo de movimiento',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.swap_vert),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'entry',
                  child: Text('Entrada'),
                ),
                DropdownMenuItem(
                  value: 'exit',
                  child: Text('Salida'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _movementType = value);
                }
              },
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _quantityController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                hintText: 'Ejemplo: 50',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.numbers),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Observaciones (opcional)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveMovement,
                icon: _isSaving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _isSaving
                      ? 'Registrando...'
                      : 'Registrar movimiento',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
