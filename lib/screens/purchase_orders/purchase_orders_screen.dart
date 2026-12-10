import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_movement_service.dart';
import '../../services/purchase_orders_service.dart';
import 'create_purchase_order_screen.dart';
import 'purchase_order_detail_screen.dart';
import 'receive_purchase_order_screen.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  /// Si se indica, la lista inicia filtrada por ese almacén.
  final String? initialWarehouseId;

  const PurchaseOrdersScreen({super.key, this.initialWarehouseId});

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();

  late Future<List<Map<String, dynamic>>> _ordersFuture;

  String? _warehouseFilterId;
  Map<String, String> _warehouseNames = {};

  @override
  void initState() {
    super.initState();
    _warehouseFilterId = widget.initialWarehouseId;
    _loadOrders();
    _loadWarehouseNames();
  }

  void _loadOrders() {
    _ordersFuture = _service.getPurchaseOrders(warehouseId: _warehouseFilterId);
  }

  Future<void> _loadWarehouseNames() async {
    try {
      final names = await context
          .read<InventoryMovementService>()
          .getWarehouseNames();

      if (!mounted) return;

      setState(() {
        _warehouseNames = names;
      });
    } catch (_) {
      // Solo se usa para mostrar nombres; no es crítico.
    }
  }

  Future<void> _refreshOrders() async {
    setState(() {
      _loadOrders();
    });

    try {
      await _ordersFuture;
    } catch (_) {
      // El error se mostrará en el FutureBuilder.
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Pendiente';
      case 'received':
        return 'Recibida';
      case 'cancelled':
        return 'Cancelada';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'received':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;
    final canReceive =
        profile?.has(AppRole.almacenero) == true ||
        profile?.has(AppRole.sysadmin) == true;
    final canCreate =
        profile?.role == AppRole.jefePlanta ||
        profile?.role == AppRole.sysadmin;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Órdenes de compra'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshOrders,
          ),
        ],
      ),

      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.navy,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Nueva orden'),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CreatePurchaseOrderScreen(),
                  ),
                );

                if (!context.mounted) return;

                _refreshOrders();
              },
            )
          : null,

      body: Column(
        children: [
          // FILTRO DE ALMACÉN (si lo hay)
          if (_warehouseFilterId != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  avatar: const Icon(Icons.warehouse_outlined, size: 18),
                  label: Text(
                    'Almacén: '
                    '${_warehouseNames[_warehouseFilterId] ?? 'seleccionado'}',
                  ),
                  onDeleted: () {
                    setState(() {
                      _warehouseFilterId = null;
                      _loadOrders();
                    });
                  },
                ),
              ),
            ),

          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _ordersFuture,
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
                          const Icon(
                            Icons.error_outline,
                            color: Colors.red,
                            size: 48,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No se pudieron cargar las órdenes',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${snapshot.error}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _refreshOrders,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final orders = snapshot.data ?? [];

                return RefreshIndicator(
                  onRefresh: _refreshOrders,
                  child: orders.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 160),
                            const Icon(
                              Icons.receipt_long_outlined,
                              size: 72,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: Text(
                                _warehouseFilterId != null
                                    ? 'No hay órdenes para este almacén'
                                    : 'Todavía no hay órdenes de compra',
                                style: const TextStyle(fontSize: 17),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Center(
                              child: Text(
                                'Las órdenes registradas aparecerán aquí.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: orders.length,
                          itemBuilder: (context, index) {
                            final order = orders[index];
                            final status =
                                order['status']?.toString() ?? 'pending';

                            final total =
                                double.tryParse(
                                  order['total_amount'].toString(),
                                ) ??
                                0.0;

                            final orderId = order['id'].toString();

                            final orderWarehouseId =
                                order['received_warehouse_id']?.toString() ??
                                order['warehouse_id']?.toString();

                            final orderWarehouseName = orderWarehouseId == null
                                ? null
                                : (_warehouseNames[orderWarehouseId] ??
                                      'Almacén no disponible');

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              color: Colors.white,
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PurchaseOrderDetailScreen(
                                        orderId: orderId,
                                        warehouseName: orderWarehouseName,
                                      ),
                                    ),
                                  );

                                  if (!mounted) return;

                                  await _refreshOrders();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Orden ${orderId.substring(0, 8)}',
                                              style: const TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right,
                                            color: Colors.grey.shade500,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Total: S/ ${total.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 16),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.warehouse_outlined,
                                            size: 18,
                                            color: Colors.grey.shade700,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Almacén: '
                                              '${orderWarehouseName ?? 'Sin almacén asignado'}',
                                              style: TextStyle(
                                                color: Colors.grey.shade700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _statusColor(status)
                                              .withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          _statusLabel(status),
                                          style: TextStyle(
                                            color: _statusColor(status),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),

                                      if (status == 'pending' && canReceive)
                                        OutlinedButton.icon(
                                          onPressed: () async {
                                            final received =
                                                await Navigator.push<bool>(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ReceivePurchaseOrderScreen(
                                                          orderId: orderId,
                                                          warehouseId:
                                                              orderWarehouseId,
                                                          warehouseName:
                                                              orderWarehouseName,
                                                        ),
                                                  ),
                                                );

                                            if (received == true && mounted) {
                                              _refreshOrders();
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.inventory_2_outlined,
                                          ),
                                          label: const Text(
                                            'Recibir mercancía',
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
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
