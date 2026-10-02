import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_movement_service.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen({super.key});

  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends State<MovementsScreen> {
  late Future<_MovementData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  Future<_MovementData> _loadData() async {
    final client = Supabase.instance.client;

    final movementService =
    context.read<InventoryMovementService>();

    final movements = await movementService.listMovements();

    final productsData = await client
        .from('products')
        .select('id, sku, name, unit_code')
        .order('name');

    final products = <String, _ProductInfo>{};

    for (final item in productsData) {
      products[item['id'] as String] = _ProductInfo(
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      );
    }

    return _MovementData(
      movements: movements,
      products: products,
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

  Future<void> _showCreateMovementDialog() async {
    final authProvider = context.read<AuthProvider>();
    final profile = authProvider.profile;

    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo obtener el perfil del usuario.',
          ),
        ),
      );
      return;
    }

    final client = Supabase.instance.client;

    // ----------------------------------------------------------
    // ORGANIZACIONES
    // ----------------------------------------------------------

    List<_OrganizationInfo> organizations = [];

    if (profile.role == AppRole.sysadmin) {
      final organizationsData = await client
          .from('organizations')
          .select('id, name, status')
          .eq('status', 'active')
          .order('name');

      if (!mounted) return;

      organizations = organizationsData
          .map<_OrganizationInfo>(
            (item) => _OrganizationInfo(
          id: item['id'] as String,
          name: item['name'] as String? ?? '',
        ),
      )
          .toList();

      if (organizations.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No hay organizaciones activas disponibles.',
            ),
          ),
        );
        return;
      }
    } else if (profile.organizationId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El usuario no tiene una organización asignada.',
          ),
        ),
      );
      return;
    }

    // ----------------------------------------------------------
    // PRODUCTOS
    // ----------------------------------------------------------

    final productsData = await client
        .from('products')
        .select('id, sku, name, unit_code')
        .order('name');

    if (!mounted) return;

    final products = productsData
        .map<_ProductInfo>(
          (item) => _ProductInfo(
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      ),
    )
        .toList();

    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No hay productos disponibles.',
          ),
        ),
      );
      return;
    }

    // ----------------------------------------------------------
    // DIALOGO
    // ----------------------------------------------------------

    final result = await showDialog<_CreateMovementResult>(
      context: context,
      builder: (_) {
        return _CreateMovementDialog(
          organizations: organizations,
          products: products,
          isSysadmin: profile.role == AppRole.sysadmin,
          defaultOrganizationId: profile.organizationId,
        );
      },
    );

    if (!mounted || result == null) return;

    // ----------------------------------------------------------
    // GUARDAR MOVIMIENTO
    // ----------------------------------------------------------

    try {
      await context
          .read<InventoryMovementService>()
          .createMovement(
        organizationId: result.organizationId,
        productId: result.productId,
        type: result.type,
        quantity: result.quantity,
        notes: result.notes,
      );

      if (!mounted) return;

      _reload();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Movimiento registrado correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo registrar el movimiento: $e',
          ),
        ),
      );
    }
  }

  Future<void> _confirmMovement(
      InventoryMovement movement,
      ) async {
    try {
      await context
          .read<InventoryMovementService>()
          .confirmMovement(movement.id);

      if (!mounted) return;

      _reload();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Movimiento confirmado correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo confirmar el movimiento: $e',
          ),
        ),
      );
    }
  }

  String _movementTypeLabel(MovementType type) {
    switch (type) {
      case MovementType.entry:
        return 'Entrada';
      case MovementType.exit:
        return 'Salida';
      case MovementType.waste:
        return 'Merma';
    }
  }

  IconData _movementIcon(MovementType type) {
    switch (type) {
      case MovementType.entry:
        return Icons.arrow_downward_rounded;
      case MovementType.exit:
        return Icons.arrow_upward_rounded;
      case MovementType.waste:
        return Icons.delete_outline_rounded;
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
    }
  }

  String _statusLabel(MovementStatus status) {
    switch (status) {
      case MovementStatus.pending:
        return 'Pendiente';
      case MovementStatus.confirmed:
        return 'Confirmado';
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final profile = authProvider.profile;

    final canManage =
        profile?.role == AppRole.almacenero ||
            profile?.role == AppRole.sysadmin;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Movimientos',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
        onPressed: _showCreateMovementDialog,
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo movimiento'),
      )
          : null,
      body: FutureBuilder<_MovementData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No se pudieron cargar los movimientos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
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

          final data = snapshot.data;

          if (data == null || data.movements.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.swap_vert_rounded,
                      size: 64,
                      color: AppTheme.navy,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'No hay movimientos registrados.',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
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

          return RefreshIndicator(
            onRefresh: () async {
              _reload();
              await _dataFuture;
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: data.movements.length,
              itemBuilder: (context, index) {
                final movement = data.movements[index];

                final product =
                data.products[movement.productId];

                final movementColor =
                _movementColor(movement.type);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color:
                        Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: movementColor.withValues(
                                  alpha: 0.10,
                                ),
                                borderRadius:
                                BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _movementIcon(movement.type),
                                color: movementColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _movementTypeLabel(
                                      movement.type,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    product?.name ??
                                        'Producto no encontrado',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding:
                              const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: movement.status ==
                                    MovementStatus.confirmed
                                    ? Colors.green.withValues(
                                  alpha: 0.10,
                                )
                                    : Colors.orange.withValues(
                                  alpha: 0.10,
                                ),
                                borderRadius:
                                BorderRadius.circular(20),
                              ),
                              child: Text(
                                _statusLabel(movement.status),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: movement.status ==
                                      MovementStatus.confirmed
                                      ? Colors.green.shade700
                                      : Colors.orange.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Icon(
                              Icons.numbers,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Cantidad: ${movement.quantity}',
                            ),
                            const SizedBox(width: 16),
                            if (product != null)
                              Text(
                                product.unitCode,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                ),
                              ),
                          ],
                        ),
                        if (movement.notes != null &&
                            movement.notes!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Observación: ${movement.notes}',
                            style: TextStyle(
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                        if (movement.status ==
                            MovementStatus.pending &&
                            canManage) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _confirmMovement(movement),
                              icon: const Icon(
                                Icons.check_circle_outline,
                              ),
                              label: const Text(
                                'Confirmar movimiento',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// RESULTADO DEL FORMULARIO
// ============================================================

class _CreateMovementResult {
  final String organizationId;
  final String productId;
  final MovementType type;
  final double quantity;
  final String? notes;

  const _CreateMovementResult({
    required this.organizationId,
    required this.productId,
    required this.type,
    required this.quantity,
    required this.notes,
  });
}

// ============================================================
// DIALOGO DE CREAR MOVIMIENTO
// ============================================================

class _CreateMovementDialog extends StatefulWidget {
  final List<_OrganizationInfo> organizations;
  final List<_ProductInfo> products;
  final bool isSysadmin;
  final String? defaultOrganizationId;

  const _CreateMovementDialog({
    required this.organizations,
    required this.products,
    required this.isSysadmin,
    required this.defaultOrganizationId,
  });

  @override
  State<_CreateMovementDialog> createState() =>
      _CreateMovementDialogState();
}

class _CreateMovementDialogState
    extends State<_CreateMovementDialog> {
  late MovementType selectedType;
  late String selectedProductId;

  String? selectedOrganizationId;

  late final TextEditingController quantityController;
  late final TextEditingController notesController;

  @override
  void initState() {
    super.initState();

    selectedType = MovementType.entry;
    selectedProductId = widget.products.first.id;

    if (widget.isSysadmin) {
      selectedOrganizationId =
          widget.organizations.first.id;
    } else {
      selectedOrganizationId =
          widget.defaultOrganizationId;
    }

    quantityController = TextEditingController();
    notesController = TextEditingController();
  }

  @override
  void dispose() {
    quantityController.dispose();
    notesController.dispose();
    super.dispose();
  }

  void _submit() {
    final quantity = double.tryParse(
      quantityController.text.trim(),
    );

    if (selectedOrganizationId == null) {
      _showError(
        'Selecciona una organización.',
      );
      return;
    }

    if (quantity == null || quantity <= 0) {
      _showError(
        'Ingresa una cantidad mayor a 0.',
      );
      return;
    }

    Navigator.of(context).pop(
      _CreateMovementResult(
        organizationId: selectedOrganizationId!,
        productId: selectedProductId,
        type: selectedType,
        quantity: quantity,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Registrar movimiento',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.isSysadmin) ...[
              DropdownButtonFormField<String>(
                initialValue: selectedOrganizationId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Organización',
                  border: OutlineInputBorder(),
                ),
                items: widget.organizations
                    .map(
                      (organization) =>
                      DropdownMenuItem<String>(
                        value: organization.id,
                        child: Text(
                          organization.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;

                  setState(() {
                    selectedOrganizationId = value;
                  });
                },
              ),
              const SizedBox(height: 16),
            ],

            // TIPO DE MOVIMIENTO
            DropdownButtonFormField<MovementType>(
              initialValue: selectedType,
              decoration: const InputDecoration(
                labelText: 'Tipo de movimiento',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: MovementType.entry,
                  child: Text('Entrada'),
                ),
                DropdownMenuItem(
                  value: MovementType.exit,
                  child: Text('Salida'),
                ),
                DropdownMenuItem(
                  value: MovementType.waste,
                  child: Text('Merma'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  selectedType = value;
                });
              },
            ),

            const SizedBox(height: 16),

            // PRODUCTO
            DropdownButtonFormField<String>(
              initialValue: selectedProductId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Producto',
                border: OutlineInputBorder(),
              ),
              items: widget.products
                  .map(
                    (product) => DropdownMenuItem<String>(
                  value: product.id,
                  child: Text(
                    '${product.name} (${product.sku})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  selectedProductId = value;
                });
              },
            ),

            const SizedBox(height: 16),

            // CANTIDAD
            TextField(
              controller: quantityController,
              keyboardType:
              const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            // OBSERVACIONES
            TextField(
              controller: notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observaciones',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}

// ============================================================
// DATOS
// ============================================================

class _MovementData {
  final List<InventoryMovement> movements;
  final Map<String, _ProductInfo> products;

  const _MovementData({
    required this.movements,
    required this.products,
  });
}

class _ProductInfo {
  final String id;
  final String sku;
  final String name;
  final String unitCode;

  const _ProductInfo({
    required this.id,
    required this.sku,
    required this.name,
    required this.unitCode,
  });

  @override
  bool operator ==(Object other) {
    return other is _ProductInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class _OrganizationInfo {
  final String id;
  final String name;

  const _OrganizationInfo({
    required this.id,
    required this.name,
  });

  @override
  bool operator ==(Object other) {
    return other is _OrganizationInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}