import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/sale.dart';
import '../../models/shelf_models.dart';
import '../../services/counter_sale_service.dart';
import '../../services/sale_receipt_pdf.dart';
import '../../services/store_service.dart';
import '../products/barcode_scanner_screen.dart';

const double _igvRate = 0.18;
const double _identifyFrom = 700; // confirmar con el contador

double _r2(double v) => (v * 100).round() / 100;

String _money(double v) => 'S/ ${v.toStringAsFixed(2)}';

String _fmtQty(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

double? _parse(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

class _CartLine {
  final PosProduct product;
  double qty;
  double price;

  _CartLine(this.product, {this.qty = 1, required this.price});

  double get total => _r2(qty * price);
  double get net => _r2(total / (1 + _igvRate));
}

// =========================================================================
// CATÁLOGO + CARRITO
// =========================================================================

class CounterSaleScreen extends StatefulWidget {
  const CounterSaleScreen({super.key});

  @override
  State<CounterSaleScreen> createState() => _CounterSaleScreenState();
}

class _CounterSaleScreenState extends State<CounterSaleScreen> {
  late final StoreService _storeService;
  late final CounterSaleService _saleService;

  final _searchController = TextEditingController();
  String _query = '';

  List<Store> _stores = [];
  String? _storeId;
  bool _loadingStores = true;
  String? _storesError;

  List<PosProduct> _products = [];
  bool _loading = false;
  String? _error;

  final Map<String, _CartLine> _cart = {};

  @override
  void initState() {
    super.initState();
    final client = Supabase.instance.client;
    _storeService = StoreService(client);
    _saleService = CounterSaleService(client);
    _loadStores();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _loadStores() async {
    setState(() {
      _loadingStores = true;
      _storesError = null;
    });

    try {
      final stores = await _storeService.listStores();
      if (!mounted) return;

      setState(() {
        _stores = stores;
        _loadingStores = false;
      });

      if (stores.isNotEmpty) _selectStore(stores.first.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStores = false;
        _storesError = StoreService.friendlyError(e);
      });
    }
  }

  void _selectStore(String id) {
    setState(() {
      _storeId = id;
      _cart.clear();
      _products = [];
    });
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final id = _storeId;
    if (id == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final list = await _saleService.getProducts(id);
      if (!mounted || id != _storeId) return;

      setState(() {
        _products = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _storeId) return;
      setState(() {
        _loading = false;
        _error = CounterSaleService.friendlyError(e);
      });
    }
  }

  void _addToCart(PosProduct p) {
    final line = _cart[p.productId];
    final next = (line?.qty ?? 0) + 1;

    if (next > p.stock) {
      _showMessage(
        'Stock insuficiente de "${p.name}": disponible ${_fmtQty(p.stock)}.',
        color: AppTheme.amber,
      );
      return;
    }

    setState(() {
      if (line == null) {
        _cart[p.productId] = _CartLine(p, price: p.salePrice ?? 0);
      } else {
        line.qty = next;
      }
    });
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (code == null || !mounted) return;

    final upper = code.trim().toUpperCase();

    for (final p in _products) {
      if ((p.barcode ?? '') == code.trim() || p.sku.toUpperCase() == upper) {
        _addToCart(p);
        return;
      }
    }

    _showMessage('No se encontró un producto con el código $code.');
  }

  double get _cartTotal => _cart.values.fold(0, (s, l) => s + l.total);

  Future<void> _openCheckout() async {
    final storeId = _storeId;
    if (storeId == null || _cart.isEmpty) return;

    final storeName =
        _stores.firstWhere((s) => s.id == storeId, orElse: () => _stores.first).name;

    final lines = _cart.values.toList();

    final sold = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _CheckoutScreen(
          storeId: storeId,
          storeName: storeName,
          lines: lines,
          service: _saleService,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      _cart.clear();
      if (sold != true) {
        for (final l in lines) {
          _cart[l.product.productId] = l;
        }
      }
    });

    if (sold == true) _loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Venta de mostrador',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar stock',
            icon: const Icon(Icons.refresh),
            onPressed: _loadProducts,
          ),
        ],
      ),
      bottomNavigationBar: _cart.isEmpty
          ? null
          : SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_cart.length} producto(s)',
                        style: TextStyle(color: Colors.grey.shade600)),
                    Text(
                      _money(_cartTotal),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _openCheckout,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('Cobrar',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loadingStores) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_storesError != null) {
      return _errorView(_storesError!, _loadStores);
    }

    if (_stores.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No tienes una tienda asignada.\n'
                'Pide al administrador que te asigne una.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_stores.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: DropdownButtonFormField<String>(
              key: ValueKey('store-$_storeId'),
              initialValue: _storeId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Tienda',
                prefixIcon: Icon(Icons.storefront_outlined),
              ),
              items: [
                for (final s in _stores)
                  DropdownMenuItem(
                    value: s.id,
                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null && v != _storeId) _selectStore(v);
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Buscar por nombre, SKU o código de barras',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_query.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
                  IconButton(
                    tooltip: 'Escanear',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _scan,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: _productList()),
      ],
    );
  }

  Widget _errorView(String message, VoidCallback retry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: retry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }

  Widget _productList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _errorView(_error!, _loadProducts);

    final q = _query.trim().toLowerCase();

    final items = _products.where((p) {
      return q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q);
    }).toList();

    if (items.isEmpty) {
      return const Center(child: Text('No hay productos para mostrar.'));
    }

    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final p = items[index];
          final inCart = _cart[p.productId]?.qty ?? 0;
          final noStock = p.stock <= 0;

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 1,
            child: ListTile(
              enabled: !noStock,
              title: Text(p.name,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                'SKU: ${p.sku}\n'
                    'Stock: ${_fmtQty(p.stock)} ${p.unitCode}',
              ),
              isThreeLine: true,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    p.salePrice == null ? 'Sin precio' : _money(p.salePrice!),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: p.salePrice == null ? Colors.orange : AppTheme.navy,
                    ),
                  ),
                  if (inCart > 0)
                    Text('En carrito: ${_fmtQty(inCart)}',
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.green)),
                  if (noStock)
                    const Text('Agotado',
                        style: TextStyle(fontSize: 12, color: AppTheme.red)),
                ],
              ),
              onTap: noStock ? null : () => _addToCart(p),
            ),
          );
        },
      ),
    );
  }
}

// =========================================================================
// COBRO
// =========================================================================

class _CheckoutScreen extends StatefulWidget {
  final String storeId;
  final String storeName;
  final List<_CartLine> lines; // se modifica en sitio
  final CounterSaleService service;

  const _CheckoutScreen({
    required this.storeId,
    required this.storeName,
    required this.lines,
    required this.service,
  });

  @override
  State<_CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<_CheckoutScreen> {
  String _docType = 'boleta';
  SalePayment _payment = SalePayment.cash;
  bool _saving = false;

  final _docController = TextEditingController();
  final _nameController = TextEditingController();
  final _receivedController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _docController.dispose();
    _nameController.dispose();
    _receivedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _total => widget.lines.fold(0, (s, l) => s + l.total);
  double get _net => widget.lines.fold(0, (s, l) => s + l.net);
  double get _igv => _total - _net;

  double get _received {
    final typed = _parse(_receivedController.text);
    return typed ?? _total;
  }

  double get _change => _payment == SalePayment.cash
      ? (_received - _total).clamp(0, double.infinity)
      : 0;

  /// Primer motivo que bloquea el cobro (null = se puede cobrar).
  String? get _problem {
    if (widget.lines.isEmpty) return 'El carrito está vacío.';

    for (final l in widget.lines) {
      if (l.qty <= 0 || l.price <= 0) {
        return 'Revisa las cantidades y precios (deben ser mayores a 0).';
      }
    }

    for (final l in widget.lines) {
      if (l.qty > l.product.stock) {
        return 'Stock insuficiente en "${l.product.name}". '
            'Ajusta la cantidad para continuar.';
      }
    }

    final doc = _docController.text.trim();
    final name = _nameController.text.trim();

    if (_docType == 'factura') {
      if (!RegExp(r'^\d{11}$').hasMatch(doc)) {
        return 'La factura requiere un RUC de 11 dígitos.';
      }
      if (name.isEmpty) return 'La factura requiere la razón social.';
    } else if (doc.isNotEmpty) {
      if (!RegExp(r'^(\d{8}|\d{11})$').hasMatch(doc)) {
        return 'Ingresa un DNI (8 dígitos) o RUC (11 dígitos) válido.';
      }
    } else if (_total >= _identifyFrom) {
      return 'Desde S/ ${_identifyFrom.toStringAsFixed(0)} identifica al comprador (DNI/RUC).';
    }

    if (_payment == SalePayment.cash && _received < _total) {
      return 'El monto recibido es menor al total.';
    }

    return null;
  }

  Future<bool> _confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Confirmar cobro?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Total: ${_money(_total)}',
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy)),
            const SizedBox(height: 8),
            Text('Comprobante: ${_docType == 'factura' ? 'Factura' : 'Boleta'}'),
            Text('Pago: ${_payment.label}'),
            if (_change > 0) Text('Vuelto: ${_money(_change)}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Revisar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cobrar'),
          ),
        ],
      ),
    );

    return ok == true;
  }

  Future<void> _submit() async {
    if (_problem != null || _saving) return;
    if (!await _confirm() || !mounted) return;

    setState(() => _saving = true);

    String saleId;

    try {
      saleId = await widget.service.registerSale(
        storeId: widget.storeId,
        items: [
          for (final l in widget.lines)
            {
              'product_id': l.product.productId,
              'quantity': l.qty,
              'unit_price': l.price,
            },
        ],
        payment: _payment,
        docType: _docType,
        amountReceived: _payment == SalePayment.cash ? _received : null,
        customerDoc: _docController.text.trim(),
        customerName: _nameController.text.trim(),
        notes: _notesController.text.trim(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);

      final message = CounterSaleService.friendlyError(e);

      if (CounterSaleService.isInsufficientStock(e)) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded,
                color: AppTheme.amber, size: 40),
            title: const Text('Stock insuficiente'),
            content: Text(
              '$message\n\nEl stock pudo cambiar mientras armabas la venta. '
                  'Ajusta la cantidad o vuelve atrás y actualiza.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Entendido'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppTheme.red),
        );
      }
      return;
    }

    // La venta YA quedó registrada. Si falla el comprobante, no se reintenta.
    SaleReceipt? receipt;
    String? receiptError;
    try {
      receipt = await widget.service.getReceipt(saleId);
    } catch (e) {
      receiptError = CounterSaleService.friendlyError(e);
      debugPrint('ERROR COMPROBANTE: $e');
    }

    if (!mounted) return;
    await _showSuccess(receipt, receiptError);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _showSuccess(SaleReceipt? receipt, [String? receiptError]) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: AppTheme.green, size: 48),
        title: const Text('Venta registrada'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (receipt != null)
              Text(receipt.fullNumber,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
            Text(_money(receipt?.total ?? _total),
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy)),
            if ((receipt?.changeAmount ?? _change) > 0)
              Text('Vuelto: ${_money(receipt?.changeAmount ?? _change)}'),
            if (receipt == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'No se pudo cargar el comprobante. Búscalo luego en el historial.\n${receiptError ?? ''}',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        actions: [
          if (receipt != null)
            TextButton.icon(
              icon: const Icon(Icons.print_outlined),
              label: const Text('Imprimir / compartir'),
              onPressed: () => Printing.layoutPdf(
                name: receipt.fullNumber,
                onLayout: (_) => SaleReceiptPdf.build(receipt),
              ),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Nueva venta'),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool big = false}) {
    final style = TextStyle(
      fontSize: big ? 20 : 14,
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

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    final isFactura = _docType == 'factura';

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cobrar',
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text(widget.storeName, style: const TextStyle(fontSize: 13)),
          ],
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section('Productos', [
              if (widget.lines.isEmpty)
                const Text('No hay productos. Vuelve y agrega alguno.'),
              for (final l in widget.lines)
                _LineEditor(
                  key: ValueKey(l.product.productId),
                  line: l,
                  onChanged: () => setState(() {}),
                  onRemove: () => setState(() => widget.lines.remove(l)),
                ),
            ]),
            _section('Comprobante', [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'boleta', label: Text('Boleta')),
                    ButtonSegment(value: 'factura', label: Text('Factura')),
                  ],
                  selected: {_docType},
                  onSelectionChanged: (s) => setState(() => _docType = s.first),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _docController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: isFactura
                      ? 'RUC del cliente'
                      : 'DNI o RUC del comprador (opcional)',
                  helperText: isFactura
                      ? null
                      : 'Venta anónima si se deja vacío. '
                      'Obligatorio desde S/ ${_identifyFrom.toStringAsFixed(0)}.',
                  helperMaxLines: 2,
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: isFactura
                      ? 'Razón social'
                      : 'Nombre del comprador (opcional)',
                  prefixIcon: const Icon(Icons.person_outline),
                ),
              ),
            ]),
            _section('Pago', [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<SalePayment>(
                  segments: [
                    for (final p in SalePayment.values)
                      ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {_payment},
                  onSelectionChanged: (s) => setState(() => _payment = s.first),
                ),
              ),
              if (_payment == SalePayment.cash) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _receivedController,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Monto recibido',
                    hintText: _total.toStringAsFixed(2),
                    prefixText: 'S/ ',
                    helperText: 'Vacío = pago exacto',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  prefixIcon: Icon(Icons.notes),
                ),
              ),
            ]),
            _section('Resumen', [
              _totalRow('Op. gravada (sin IGV)', _money(_net)),
              _totalRow('IGV 18%', _money(_igv)),
              const Divider(),
              _totalRow('TOTAL', _money(_total), big: true),
              if (_payment == SalePayment.cash && _change > 0)
                _totalRow('Vuelto', _money(_change), big: true),
            ]),
            if (problem != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(problem,
                    style: const TextStyle(
                        color: AppTheme.red, fontWeight: FontWeight.w600)),
              ),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: (problem == null && !_saving) ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
                    : Text('Cobrar ${_money(_total)}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _LineEditor extends StatefulWidget {
  final _CartLine line;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _LineEditor({
    super.key,
    required this.line,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late final TextEditingController _qty =
  TextEditingController(text: _fmtQty(widget.line.qty));
  late final TextEditingController _price = TextEditingController(
    text: widget.line.price == 0 ? '' : widget.line.price.toStringAsFixed(2),
  );

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    final over = l.qty > l.product.stock;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: over ? AppTheme.red : Colors.grey.shade300,
          width: over ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l.product.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: AppTheme.navy)),
              ),
              IconButton(
                tooltip: 'Quitar',
                icon: const Icon(Icons.delete_outline, color: AppTheme.red),
                onPressed: widget.onRemove,
              ),
            ],
          ),
          Text('SKU: ${l.product.sku} • Stock: ${_fmtQty(l.product.stock)}',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _qty,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*[.,]?\d{0,3}')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Cantidad',
                    isDense: true,
                    suffixText: l.product.unitCode,
                  ),
                  onChanged: (t) {
                    l.qty = _parse(t) ?? 0;
                    widget.onChanged();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _price,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*[.,]?\d{0,2}')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Precio (con IGV)',
                    isDense: true,
                    prefixText: 'S/ ',
                  ),
                  onChanged: (t) {
                    l.price = _parse(t) ?? 0;
                    widget.onChanged();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (over)
            Text(
              'Stock insuficiente: disponible ${_fmtQty(l.product.stock)}.',
              style: const TextStyle(
                  color: AppTheme.red, fontWeight: FontWeight.w600),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Text('Subtotal: ${_money(l.total)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}