
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/purchase_orders_service.dart';
import '../../models/app_profile.dart';
import '../../providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'create_purchase_order_screen.dart';
import 'receive_purchase_order_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  State<PurchaseOrdersScreen> createState() =>
      _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();

  late Future<List<Map<String, dynamic>>> _ordersFuture;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  void _loadOrders() {
    _ordersFuture = _service.getPurchaseOrders();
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
        profile?.role == AppRole.almacenero ||
            profile?.role == AppRole.sysadmin;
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
              builder: (_) =>
              const CreatePurchaseOrderScreen(),
            ),
          );

          if (!context.mounted) return;

          _refreshOrders();
        },
      )
          : null,

      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _ordersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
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
              children: const [
                SizedBox(height: 160),
                Icon(
                  Icons.receipt_long_outlined,
                  size: 72,
                  color: Colors.grey,
                ),
                SizedBox(height: 16),
                Center(
                  child: Text(
                    'Todavía no hay órdenes de compra',
                    style: TextStyle(fontSize: 17),
                  ),
                ),
                SizedBox(height: 8),
                Center(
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

                final total = double.tryParse(
                  order['total_amount'].toString(),
                ) ??
                    0.0;

                final orderId = order['id'].toString();

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Orden ${orderId.substring(0, 8)}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Total: S/ ${total.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 16),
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
                            borderRadius: BorderRadius.circular(20),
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
                              final received = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReceivePurchaseOrderScreen(
                                    orderId: orderId,
                                  ),
                                ),
                              );

                              if (received == true && mounted) {
                                setState(() {});
                              }
                            },
                            icon: const Icon(Icons.inventory_2_outlined),
                            label: const Text('Recibir mercancía'),
                          ),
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
