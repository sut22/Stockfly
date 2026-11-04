
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/purchase_orders_service.dart';

class ReceivePurchaseOrderScreen extends StatefulWidget {
  final String orderId;

  const ReceivePurchaseOrderScreen({
    super.key,
    required this.orderId,
  });

  @override
  State<ReceivePurchaseOrderScreen> createState() =>
      _ReceivePurchaseOrderScreenState();
}

class _ReceivePurchaseOrderScreenState
    extends State<ReceivePurchaseOrderScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();

  String? _selectedWarehouseId;
  bool _isReceiving = false;

  Future<void> _confirmReception() async {
    if (_isReceiving || _selectedWarehouseId == null) return;

    setState(() {
      _isReceiving = true;
    });

    try {
      await _service.receivePurchaseOrder(
        orderId: widget.orderId,
        warehouseId: _selectedWarehouseId!,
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
            DropdownButtonFormField<String>(
              initialValue: _selectedWarehouseId,
              decoration: const InputDecoration(
                labelText: 'Seleccionar almacén',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.warehouse_outlined),
              ),
              items: const [
                DropdownMenuItem(
                  value: '0ca7ffea-f747-40d8-83d7-f5204faccd71',
                  child: Text('Almacén Principal'),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedWarehouseId = value;
                });
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Al confirmar, los productos de esta orden '
                  'se incorporarán al inventario del almacén '
                  'seleccionado.',
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isReceiving ||
                    _selectedWarehouseId == null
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
