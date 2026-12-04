import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/sale.dart';
import '../../providers/auth_provider.dart';
import '../../services/counter_sale_service.dart';
import '../../services/sale_receipt_pdf.dart';

String _money(double v) => 'S/ ${v.toStringAsFixed(2)}';

String _fmtQty(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

double? _parse(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

String _two(int n) => n.toString().padLeft(2, '0');

String _dateTime(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';

class SaleDetailScreen extends StatefulWidget {
  final String saleId;

  const SaleDetailScreen({super.key, required this.saleId});

  @override
  State<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends State<SaleDetailScreen> {
  late final CounterSaleService _service;
  late Future<SaleReceipt> _future;

  bool _changed = false;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _service = CounterSaleService(Supabase.instance.client);
    _future = _service.getReceipt(widget.saleId);
  }

  void _reload() {
    setState(() {
      _future = _service.getReceipt(widget.saleId);
    });
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _process(
      SaleReceipt receipt, {
        required bool partial,
      }) async {
    final result = await showDialog<_ReturnResult>(
      context: context,
      builder: (_) => _ReturnDialog(receipt: receipt, partial: partial),
    );

    if (result == null || !mounted) return;

    setState(() => _working = true);

    try {
      final refund = await _service.processReturn(
        saleId: receipt.id,
        reason: result.reason,
        items: result.items,
      );

      if (!mounted) return;

      _changed = true;
      _showMessage(
        '${partial ? 'Devolución registrada' : 'Venta anulada'}. '
            'Reembolso: ${_money(refund)}. El stock fue repuesto.',
        color: AppTheme.green,
      );
      _reload();
    } catch (e) {
      _showMessage(CounterSaleService.friendlyError(e), color: AppTheme.red);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider>().profile?.role;
    final canManage = role == AppRole.sysadmin || role == AppRole.jefePlanta;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: AppBar(
          title: const Text(
            'Detalle de venta',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppTheme.navy,
          foregroundColor: Colors.white,
        ),
        body: FutureBuilder<SaleReceipt>(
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
                      Text(
                        CounterSaleService.friendlyError(snapshot.error!),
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

            return _content(snapshot.data!, canManage);
          },
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) {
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
        children: children,
      ),
    );
  }

  Widget _row(String label, String value, {bool big = false}) {
    final style = TextStyle(
      fontSize: big ? 18 : 14,
      fontWeight: big ? FontWeight.bold : FontWeight.normal,
      color: big ? AppTheme.navy : null,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(value, style: style)],
      ),
    );
  }

  Widget _content(SaleReceipt s, bool canManage) {
    final customer = [
      if ((s.customerName ?? '').isNotEmpty) s.customerName!,
      if ((s.customerDocNumber ?? '').isNotEmpty)
        '${s.customerDocType ?? 'Doc.'} ${s.customerDocNumber}',
    ].join(' · ');

    return AbsorbPointer(
      absorbing: _working,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card([
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${s.docLabel}\n${s.fullNumber}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: (s.isVoided ? AppTheme.red : AppTheme.green)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    s.isVoided ? 'Anulada' : 'Completada',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: s.isVoided ? AppTheme.red : AppTheme.green,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Tienda: ${s.storeName}'),
            Text('Fecha: ${_dateTime(s.createdAt)}'),
            Text('Cliente: ${customer.isEmpty ? 'Venta anónima' : customer}'),
          ]),
          _card([
            const Text('Productos',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy)),
            const SizedBox(height: 8),
            for (final i in s.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i.productName,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    _row(
                      '${_fmtQty(i.quantity)} ${i.unitCode}',
                      _money(i.lineTotal),
                    ),
                    if (i.returnedQuantity > 0)
                      Text(
                        'Devuelto: ${_fmtQty(i.returnedQuantity)} '
                            '${i.unitCode}',
                        style: const TextStyle(
                            color: Colors.orange, fontSize: 13),
                      ),
                  ],
                ),
              ),
            const Divider(),
            _row('Op. gravada (sin IGV)', _money(s.subtotal)),
            _row('IGV 18%', _money(s.igv)),
            _row('TOTAL', _money(s.total), big: true),
            const SizedBox(height: 6),
            _row('Pago (${s.payment.label})', _money(s.amountReceived)),
            if (s.changeAmount > 0) _row('Vuelto', _money(s.changeAmount)),
          ]),
          if (s.returns.isNotEmpty)
            _card([
              Text(
                'Anulaciones y devoluciones '
                    '(${_money(s.refundedTotal)} reembolsado)',
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy),
              ),
              const SizedBox(height: 8),
              for (final r in s.returns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r.isVoid ? 'Anulación' : 'Devolución'} · '
                            '${_money(r.refundTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${_dateTime(r.createdAt)} · ${r.userName}',
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 13),
                      ),
                      Text('Motivo: ${r.reason}'),
                    ],
                  ),
                ),
            ]),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.print_outlined),
              label: const Text('Reimprimir / compartir comprobante'),
              onPressed: () => Printing.layoutPdf(
                name: s.fullNumber,
                onLayout: (_) => SaleReceiptPdf.build(s),
              ),
            ),
          ),
          if (canManage && !s.isVoided && s.hasPendingItems) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.assignment_return_outlined),
                label: const Text('Devolución parcial'),
                onPressed: () => _process(s, partial: true),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _working
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
                    : const Icon(Icons.block),
                label: const Text('Anular venta completa'),
                onPressed: () => _process(s, partial: false),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// =========================================================================
// DIÁLOGO DE ANULACIÓN / DEVOLUCIÓN
// =========================================================================

class _ReturnResult {
  final String reason;
  final List<Map<String, dynamic>>? items; // null = anulación completa

  const _ReturnResult({required this.reason, required this.items});
}

class _ReturnDialog extends StatefulWidget {
  final SaleReceipt receipt;
  final bool partial;

  const _ReturnDialog({required this.receipt, required this.partial});

  @override
  State<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<_ReturnDialog> {
  final _reason = TextEditingController();
  final Map<String, TextEditingController> _qty = {};
  String? _error;

  List<SaleLineReceipt> get _lines =>
      widget.receipt.items.where((i) => i.remaining > 0).toList();

  @override
  void initState() {
    super.initState();
    for (final l in _lines) {
      _qty[l.id] = TextEditingController();
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();

    if (reason.length < 5) {
      setState(() => _error = 'Escribe el motivo (mínimo 5 caracteres).');
      return;
    }

    if (!widget.partial) {
      Navigator.pop(context, _ReturnResult(reason: reason, items: null));
      return;
    }

    final items = <Map<String, dynamic>>[];

    for (final l in _lines) {
      final text = _qty[l.id]!.text.trim();
      if (text.isEmpty) continue;

      final q = _parse(text);

      if (q == null || q <= 0) {
        setState(() => _error = 'Cantidad inválida en "${l.productName}".');
        return;
      }

      if (q > l.remaining) {
        setState(() => _error =
        'Máximo a devolver de "${l.productName}": ${_fmtQty(l.remaining)}.');
        return;
      }

      items.add({'sale_item_id': l.id, 'quantity': q});
    }

    if (items.isEmpty) {
      setState(() => _error = 'Indica la cantidad a devolver de al menos un producto.');
      return;
    }

    Navigator.pop(context, _ReturnResult(reason: reason, items: items));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: Icon(
        widget.partial ? Icons.assignment_return_outlined : Icons.block,
        color: widget.partial ? AppTheme.amber : AppTheme.red,
        size: 40,
      ),
      title: Text(widget.partial ? 'Devolución parcial' : 'Anular venta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.partial
                  ? 'Indica cuánto se devuelve de cada producto. '
                  'El stock se repone en el almacén de la tienda.'
                  : 'Se anulará ${widget.receipt.fullNumber} y se repondrá '
                  'todo el stock pendiente. No se puede deshacer.',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (widget.partial)
              for (final l in _lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: _qty[l.id],
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*[.,]?\d{0,3}')),
                    ],
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: InputDecoration(
                      labelText: l.productName,
                      helperText:
                      'Máx. ${_fmtQty(l.remaining)} ${l.unitCode}',
                      isDense: true,
                    ),
                  ),
                ),
            TextField(
              controller: _reason,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: const InputDecoration(
                labelText: 'Motivo (obligatorio)',
                hintText: 'Ej. Producto en mal estado',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppTheme.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.partial ? AppTheme.navy : AppTheme.red,
          ),
          onPressed: _submit,
          child: Text(widget.partial ? 'Registrar devolución' : 'Anular venta'),
        ),
      ],
    );
  }
}