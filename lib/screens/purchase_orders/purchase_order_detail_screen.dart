import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../providers/auth_provider.dart';
import '../../services/purchase_orders_service.dart';
import 'purchase_document_viewer_screen.dart';
import 'receive_purchase_order_screen.dart';

class PurchaseOrderDetailScreen extends StatefulWidget {
  final String orderId;
  final String? warehouseName;

  const PurchaseOrderDetailScreen({
    super.key,
    required this.orderId,
    this.warehouseName,
  });

  @override
  State<PurchaseOrderDetailScreen> createState() =>
      _PurchaseOrderDetailScreenState();
}

class _PurchaseOrderDetailScreenState extends State<PurchaseOrderDetailScreen> {
  final PurchaseOrdersService _service = PurchaseOrdersService();
  late Future<Map<String, dynamic>> _future;
  bool _isOpeningReception = false;
  @override
  void initState() {
    super.initState();
    _future = _service.getPurchaseOrderDetail(widget.orderId);
  }

  void _reload() {
    setState(() {
      _future = _service.getPurchaseOrderDetail(widget.orderId);
    });
  }

  Future<void> _openReception(Map<String, dynamic> order) async {
    if (_isOpeningReception) return;

    final profile = context.read<AuthProvider>().profile;

    final canReceive =
        profile?.has(AppRole.almacenero) == true ||
        profile?.has(AppRole.sysadmin) == true;

    if (!canReceive || order['status'] != 'pending') {
      return;
    }

    setState(() {
      _isOpeningReception = true;
    });

    try {
      final warehouseId =
          order['warehouse_id']?.toString() ??
          order['received_warehouse_id']?.toString();

      final received = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ReceivePurchaseOrderScreen(
            orderId: widget.orderId,
            warehouseId: warehouseId,
            warehouseName: widget.warehouseName,
          ),
        ),
      );

      if (!mounted) return;

      if (received == true) {
        _reload();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningReception = false;
        });
      }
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

  String _fmtQty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  String _fmtDate(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return '—';
    return InventoryMovement.GetDateComplete(date.toLocal());
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.05),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: value.isEmpty ? '—' : value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;

    final canReceive =
        profile?.has(AppRole.almacenero) == true ||
        profile?.has(AppRole.sysadmin) == true;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text('Orden ${widget.orderId.substring(0, 8)}'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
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
                      size: 48,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No se pudo cargar la orden.',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('${snapshot.error}', textAlign: TextAlign.center),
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

          final data = snapshot.data!;
          final order = data['order'] as Map<String, dynamic>;
          final supplier = data['supplier'] as Map<String, dynamic>?;
          final items = data['items'] as List<Map<String, dynamic>>;
          final sourceDocument =
              data['source_document'] as Map<String, dynamic>?;
          final status = order['status']?.toString() ?? 'pending';
          final total =
              double.tryParse(order['total_amount'].toString()) ?? 0.0;
          final notes = order['notes']?.toString() ?? '';
          final received = status == 'received';

          final role = context.watch<AuthProvider>().profile?.role;
          final canReceive =
              role == AppRole.almacenero || role == AppRole.sysadmin;
          final orderWarehouseId = order['warehouse_id']?.toString();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ---------------- CABECERA ----------------
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _cardDecoration,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Datos de la orden',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.navy,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _statusColor(status).withValues(alpha: 0.12),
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
                      ],
                    ),
                    _infoRow(Icons.tag, 'Código', widget.orderId),
                    _infoRow(
                      Icons.event_outlined,
                      'Creada',
                      _fmtDate(order['created_at']),
                    ),
                    if (received)
                      _infoRow(
                        Icons.check_circle_outline,
                        'Recibida',
                        _fmtDate(order['received_at']),
                      ),
                    _infoRow(
                      Icons.warehouse_outlined,
                      'Almacén',
                      widget.warehouseName ?? 'Sin almacén asignado',
                    ),
                    if (notes.isNotEmpty) _infoRow(Icons.notes, 'Notas', notes),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ---------------- PROVEEDOR ----------------
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _cardDecoration,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Proveedor',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                    if (supplier == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Proveedor no disponible.'),
                      )
                    else ...[
                      _infoRow(
                        Icons.local_shipping_outlined,
                        'Razón social',
                        supplier['name']?.toString() ?? '',
                      ),
                      _infoRow(
                        Icons.badge_outlined,
                        'RUC',
                        supplier['ruc']?.toString() ?? '',
                      ),
                      _infoRow(
                        Icons.email_outlined,
                        'Correo',
                        supplier['contact_email']?.toString() ?? '',
                      ),
                      _infoRow(
                        Icons.phone_outlined,
                        'Teléfono',
                        supplier['phone']?.toString() ?? '',
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),
              // ---------------- DOCUMENTO ORIGINAL ----------------

              if (sourceDocument != null) ...[
                _buildSourceDocumentCard(sourceDocument),
                const SizedBox(height: 16),
              ],
              // ---------------- PRODUCTOS ----------------
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'Productos (${items.length})',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ),

              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Esta orden no tiene productos.'),
                ),

              for (final item in items) _buildItemCard(item),

              const SizedBox(height: 8),

              // ---------------- TOTAL ----------------
              Container(
                padding: const EdgeInsets.all(20),
                decoration: _cardDecoration,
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
                      'S/ ${total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
              ),

              // ---------------- RECEPCIÓN ----------------
              if (status == 'pending' && canReceive) ...[
                const SizedBox(height: 16),
                _buildReceiveOrderButton(order),
              ],

              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // DOCUMENTO ORIGINAL DE LA ORDEN
  // ==========================================
  // ==========================================
  // DOCUMENTO ORIGINAL DE LA ORDEN
  // ==========================================

  Widget _buildSourceDocumentCard(Map<String, dynamic> document) {
    final fileName =
        document['original_file_name']?.toString() ?? 'Documento original';

    final filePath = document['file_path']?.toString() ?? '';

    final sourceFormat = document['source_format']?.toString() ?? '';

    final documentNumber = document['document_number']?.toString() ?? '';

    final isPdf = sourceFormat == 'pdf';
    final isExcel = sourceFormat == 'xlsx';

    final fileColor = isPdf
        ? Colors.red
        : isExcel
        ? Colors.green
        : AppTheme.navy;

    final canOpen = filePath.isNotEmpty && (isPdf || isExcel);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.attach_file, color: AppTheme.navy),

              SizedBox(width: 8),

              Expanded(
                child: Text(
                  'Documento de origen',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(12),

            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),

            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),

                  decoration: BoxDecoration(
                    color: fileColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),

                  child: Column(
                    children: [
                      Icon(
                        isPdf
                            ? Icons.picture_as_pdf_outlined
                            : Icons.table_chart_outlined,
                        color: fileColor,
                        size: 30,
                      ),

                      const SizedBox(height: 4),

                      Text(
                        sourceFormat.toUpperCase(),
                        style: TextStyle(
                          color: fileColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        documentNumber,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 4),

                      const Text(
                        'Documento original importado',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            height: 48,

            child: ElevatedButton.icon(
              onPressed: !canOpen
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PurchaseDocumentViewerScreen(
                            filePath: filePath,
                            fileName: fileName,
                            sourceFormat: sourceFormat,
                          ),
                        ),
                      );
                    },

              icon: const Icon(Icons.visibility_outlined),

              label: const Text(
                'Ver documento original',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),

              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.navy,
                foregroundColor: Colors.white,

                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          if (!canOpen)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'El archivo original no está disponible '
                'para su visualización.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReceiveOrderButton(Map<String, dynamic> order) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.inventory_2_outlined, color: AppTheme.navy),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recepción de mercancía',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          const Text(
            'Verifica los productos y sus cantidades antes '
            'de registrar la recepción de esta orden.',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _isOpeningReception
                  ? null
                  : () => _openReception(order),

              icon: _isOpeningReception
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.inventory_2_outlined),

              label: Text(
                _isOpeningReception
                    ? 'Abriendo recepción...'
                    : 'Recibir orden de compra',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),

              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.grey),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'La recepción actualizará el inventario '
                  'del almacén correspondiente.',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(Map<String, dynamic> item) {
    final product = item['products'] is Map
        ? Map<String, dynamic>.from(item['products'] as Map)
        : <String, dynamic>{};

    final name = product['name']?.toString() ?? 'Producto';
    final sku = product['sku']?.toString() ?? '';
    final barcode = product['barcode']?.toString() ?? '';
    final unit = product['unit_code']?.toString() ?? '';
    final supplierSku = item['supplier_sku']?.toString() ?? '';

    final quantity = double.tryParse(item['quantity'].toString()) ?? 0;
    final unitCost = double.tryParse(item['unit_cost'].toString()) ?? 0;
    final subtotal = quantity * unitCost;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text('SKU: ${sku.isEmpty ? '—' : sku}'),
          if (barcode.isNotEmpty) Text('Código de barras: $barcode'),
          if (supplierSku.isNotEmpty) Text('Cód. proveedor: $supplierSku'),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_fmtQty(quantity)}${unit.isEmpty ? '' : ' $unit'}'
                ' × S/ ${unitCost.toStringAsFixed(2)}',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              Text(
                'S/ ${subtotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
