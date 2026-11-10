import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/purchase_orders_service.dart';
import '../../services/warehouse_movements_service.dart';

class ReceivePurchaseOrderScreen extends StatefulWidget {
  final String orderId;

  /// Almacén de destino de la orden. Es null solo en órdenes antiguas
  /// creadas antes de que las órdenes tuvieran almacén.
  final String? warehouseId;
  final String? warehouseName;

  const ReceivePurchaseOrderScreen({
    super.key,
    required this.orderId,
    this.warehouseId,
    this.warehouseName,
  });

  @override
  State<ReceivePurchaseOrderScreen> createState() =>
      _ReceivePurchaseOrderScreenState();
}

class _ReceivePurchaseOrderScreenState
    extends State<ReceivePurchaseOrderScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();
  final WarehouseMovementsService _warehouseService =
  WarehouseMovementsService();

  Future<List<Map<String, dynamic>>>? _warehousesFuture;

  String? _selectedWarehouseId;
  bool _isReceiving = false;

  bool get _orderHasWarehouse => widget.warehouseId != null;

  @override
  void initState() {
    super.initState();

    _selectedWarehouseId = widget.warehouseId;

    // Orden antigua sin almacén: se elige entre los almacenes del usuario.
    if (!_orderHasWarehouse) {
      _warehousesFuture = _warehouseService.getWarehouses().then((list) {
        if (list.length == 1) {
          _selectedWarehouseId = list.first['id'].toString();
        }
        return list;
      });
    }
  }

  Future<void> _confirmReception() async {
    if (_isReceiving || _selectedWarehouseId == null) return;

    setState(() {
      _isReceiving = true;
    });

    try {
      await _service.receivePurchaseOrder(
        orderId: widget.orderId,
        warehouseId: _selectedWarehouseId,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Recepción confirmada correctamente'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al recibir la orden: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isReceiving = false;
        });
      }
    }
  }

  Widget _warehouseSelector() {
    // La orden ya tiene almacén: solo se muestra.
    if (_orderHasWarehouse) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD1D5DB)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warehouse_outlined, color: AppTheme.navy),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.warehouseName ?? 'Almacén asignado',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Orden antigua sin almacén: hay que elegirlo.
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _warehousesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }

        if (snapshot.hasError) {
          return Text(
            'Error al cargar almacenes: ${snapshot.error}',
            style: const TextStyle(color: Colors.red),
          );
        }

        final warehouses = snapshot.data ?? [];

        if (warehouses.isEmpty) {
          return const Text('No tienes almacenes disponibles.');
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Esta orden no tiene almacén asignado. '
                  'Elige dónde se recibirá.',
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedWarehouseId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Seleccionar almacén',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.warehouse_outlined),
              ),
              items: warehouses
                  .map(
                    (w) => DropdownMenuItem<String>(
                  value: w['id'].toString(),
                  child: Text(
                    w['name'].toString(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
                  .toList(),
              onChanged: (value) {
                setState(() {
                  _selectedWarehouseId = value;
                });
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Recepción de compra'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Confirmar recepción',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Orden: ${widget.orderId.substring(0, 8)}',
            ),
            const SizedBox(height: 24),
            const Text(
              'Almacén de destino',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _warehouseSelector(),
            const SizedBox(height: 24),
            const Text(
              'Al confirmar, los productos de esta orden '
                  'se incorporarán al inventario del almacén '
                  'de destino.',
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isReceiving || _selectedWarehouseId == null
                    ? null
                    : _confirmReception,
                icon: _isReceiving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _isReceiving
                      ? 'Confirmando...'
                      : 'Confirmar recepción',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}