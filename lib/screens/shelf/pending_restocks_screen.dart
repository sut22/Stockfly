import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_movement.dart';
import '../../models/shelf_models.dart';
import '../../services/shelf_stockout_service.dart';

/// Bandeja de alertas de quiebre visual para el equipo de almacén.
/// "Marcar como repuesto" cierra la alerta; NO modifica el inventario.
/// La RLS limita las alertas a la tienda del usuario (admin: todas).
class PendingRestocksScreen extends StatefulWidget {
  /// Si se indica, la bandeja inicia filtrada por esa tienda.
  final String? initialStoreId;

  const PendingRestocksScreen({super.key, this.initialStoreId});

  @override
  State<PendingRestocksScreen> createState() => _PendingRestocksScreenState();
}

class _PendingRestocksScreenState extends State<PendingRestocksScreen> {
  late final ShelfStockoutService _service;
  late Future<List<ShelfStockoutReport>> _future;

  StockoutStatus _status = StockoutStatus.pending;
  String? _storeFilterId;
  String? _attendingId;

  @override
  void initState() {
    super.initState();
    _service = ShelfStockoutService(Supabase.instance.client);
    _storeFilterId = widget.initialStoreId;
    _future = _service.list(status: _status, storeId: _storeFilterId);
  }

  void _reload() {
    setState(() {
      _future = _service.list(status: _status, storeId: _storeFilterId);
    });
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _attend(ShelfStockoutReport report) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Marcar como repuesto'),
        content: Text(
          '¿Ya repusiste "${report.productName}" en ${report.storeName}?\n\n'
              'Esto cierra la alerta y no modifica el inventario.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _attendingId = report.id);

    try {
      await _service.attend(report.id);
      if (!mounted) return;

      _showMessage('Alerta atendida.', color: AppTheme.green);
      setState(() => _attendingId = null);
      _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() => _attendingId = null);
      _showMessage(ShelfStockoutService.friendlyError(e), color: AppTheme.red);
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Reposiciones pendientes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_storeFilterId != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  avatar: const Icon(Icons.storefront_outlined, size: 18),
                  label: const Text('Solo la tienda seleccionada'),
                  onDeleted: () {
                    _storeFilterId = null;
                    _reload();
                  },
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<StockoutStatus>(
                segments: const [
                  ButtonSegment(
                    value: StockoutStatus.pending,
                    icon: Icon(Icons.hourglass_top),
                    label: Text('Pendientes'),
                  ),
                  ButtonSegment(
                    value: StockoutStatus.attended,
                    icon: Icon(Icons.check_circle_outline),
                    label: Text('Atendidas'),
                  ),
                ],
                selected: {_status},
                onSelectionChanged: (s) {
                  _status = s.first;
                  _reload();
                },
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ShelfStockoutReport>>(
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
                          const Icon(Icons.error_outline,
                              size: 48, color: Colors.red),
                          const SizedBox(height: 12),
                          const Text(
                            'No se pudieron cargar las alertas.',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            ShelfStockoutService.friendlyError(
                                snapshot.error!),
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

                final reports = snapshot.data ?? [];

                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _future;
                  },
                  child: reports.isEmpty
                      ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 120),
                      const Icon(Icons.inventory_2_outlined,
                          size: 64, color: AppTheme.navy),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          _status == StockoutStatus.pending
                              ? 'No hay reposiciones pendientes.'
                              : 'Aún no hay alertas atendidas.',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    ],
                  )
                      : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: reports.length,
                    itemBuilder: (context, index) {
                      final r = reports[index];

                      return _RestockCard(
                        report: r,
                        busy: _attendingId == r.id,
                        onAttend: () => _attend(r),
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

class _RestockCard extends StatelessWidget {
  final ShelfStockoutReport report;
  final bool busy;
  final VoidCallback onAttend;

  const _RestockCard({
    required this.report,
    required this.busy,
    required this.onAttend,
  });

  @override
  Widget build(BuildContext context) {
    final pending = report.status == StockoutStatus.pending;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  report.productName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.navy,
                  ),
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (pending ? Colors.orange : Colors.green)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  pending ? 'Pendiente' : 'Atendida',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: pending ? Colors.orange : Colors.green,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('SKU: ${report.productSku}'),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.storefront_outlined,
                  size: 18, color: Colors.grey.shade700),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Tienda: ${report.storeName}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Reportado por ${report.reporterName.isEmpty ? '—' : report.reporterName}'
                ' · ${InventoryMovement.GetDateComplete(report.createdAt)}',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          if (report.notes != null && report.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Nota: ${report.notes}'),
          ],
          if (pending) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: busy ? null : onAttend,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: busy
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.check),
                label: const Text('Marcar como repuesto'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}