import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
  late Future<List<Map<String, dynamic>>> _categoriesFuture;

  String? _selectedWarehouseId;
  String? _selectedCategoryId;
  String? _selectedProductId;
  String _movementType = 'entry';

  bool _isSaving = false;
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isSysadmin = false;
  bool _isLoadingProfile = true;

  String? _selectedOrganizationId;

  List<Map<String, dynamic>> _organizations = [];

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
        _selectedOrganizationId = organizationId;
        _organizations = organizations;
        _isLoadingProfile = false;
      });

      _changeOrganization(organizationId);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoadingProfile = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar organizaciones: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _changeOrganization(String? organizationId) {
    if (organizationId == null) return;

    setState(() {
      _selectedOrganizationId = organizationId;

      // Limpiar selecciones anteriores.
      _selectedWarehouseId = null;
      _selectedCategoryId = null;
      _selectedProductId = null;

      // Cargar datos de la organización seleccionada.
      _warehousesFuture = _service.getWarehouses(
        organizationId: organizationId,
      );

      _productsFuture = _service.getProducts(
        organizationId: organizationId,
      );

      _categoriesFuture = _service.getCategories(
        organizationId: organizationId,
      );
    });
  }

  @override
  void initState() {
    super.initState();

    _warehousesFuture = Future.value([]);
    _productsFuture = Future.value([]);
    _categoriesFuture = Future.value([]);

    _loadOrganizationAccess();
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
    if (_isLoadingProfile ||
        _selectedOrganizationId == null ||
        _selectedWarehouseId == null ||
        _selectedCategoryId == null ||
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
      await _service.registerMovement(
        organizationId: _selectedOrganizationId,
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
        title: const Text('Registro de movimientos'),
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

            if (_isLoadingProfile)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: LinearProgressIndicator(),
              ),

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
                items: _organizations.map((organization) {
                  return DropdownMenuItem<String>(
                    value: organization['id'].toString(),
                    child: Text(
                      organization['name'].toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: _isSaving ? null : _changeOrganization,
              ),
              const SizedBox(height: 16),
            ],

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
                if (!_isSysadmin &&
                    warehouses.length == 1 &&
                    _selectedWarehouseId != warehouses.first['id'].toString()) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;

                    setState(() {
                      _selectedWarehouseId =
                          warehouses.first['id'].toString();
                    });
                  });
                }
                return DropdownButtonFormField<String>(
                  key: ValueKey('warehouse_$_selectedOrganizationId'),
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
                  onChanged: _isSysadmin
                      ? (value) {
                    setState(() {
                      _selectedWarehouseId = value;
                    });
                  }
                      : null,
                );
              },
            ),
            const SizedBox(height: 16),

            FutureBuilder<List<Map<String, dynamic>>>(
              future: _categoriesFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Error al cargar categorías: ${snapshot.error}',
                  );
                }

                if (!snapshot.hasData) {
                  return const LinearProgressIndicator();
                }

                final categories = snapshot.data!;

                return DropdownButtonFormField<String>(
                  key: ValueKey('category_${_selectedOrganizationId}_$_selectedCategoryId',
                  ),
                  initialValue: _selectedCategoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Categoría',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  hint: const Text('Selecciona una categoría'),
                  items: categories.map((category) {
                    return DropdownMenuItem<String>(
                      value: category['id'].toString(),
                      child: Text(
                        category['name'].toString(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedCategoryId = value;
                      _selectedProductId = null;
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

                final products = snapshot.data!.where((product) {
                  return _selectedCategoryId != null &&
                      product['category_id']?.toString() == _selectedCategoryId;
                }).toList();

                return DropdownButtonFormField<String>(
                  key: ValueKey('product_${_selectedOrganizationId}_$_selectedCategoryId',
                  ),
                  initialValue: _selectedProductId,

                  isExpanded: true,
                  hint: Text(
                    _selectedCategoryId == null
                        ? 'Primero selecciona una categoría'
                        : 'Selecciona un producto',
                  ),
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
                  onChanged: _selectedCategoryId == null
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

            DropdownButtonFormField<String>(
              initialValue: _movementType,
              decoration: const InputDecoration(
                labelText: 'Tipo de movimiento',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.swap_vert),
              ),
              items: [
                DropdownMenuItem(
                  value: 'entry',
                  child: Text('Entrada'),
                ),
                DropdownMenuItem(
                  value: 'exit',
                  child: Container (
                    color: Colors.redAccent.shade100 ,
                    padding: EdgeInsets.all ( 8.0 ) ,
                    child: Text ( 'Salida' ) ,
                  ),
                ),
                DropdownMenuItem(
                  value: 'waste',
                  child: Text('Merma'),
                ),
                DropdownMenuItem(
                    value: 'override',
                    child: Text('Actualización por conteo manual')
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
                labelText: 'Justificación (obligatoria)',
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