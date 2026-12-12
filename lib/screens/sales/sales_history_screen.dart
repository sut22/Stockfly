import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/sale.dart';
import '../../models/shelf_models.dart';
import '../../services/counter_sale_service.dart';
import '../../services/store_service.dart';
import 'sale_detail_screen.dart';

String _money(double v) => 'S/ ${v.toStringAsFixed(2)}';

String _two(int n) => n.toString().padLeft(2, '0');

String _dateTime(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  static const int _pageSize = 50;

  late final StoreService _storeService;
  late final CounterSaleService _service;

  final _searchController = TextEditingController();
  Timer? _debounce;

  List<Store> _stores = [];
  String? _storeId;
  DateTimeRange? _range;
  String? _status; // null | completed | voided
  String _search = '';

  List<SaleSummary> _rows = [];
  bool _loadingStores = true;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    final client = Supabase.instance.client;
    _storeService = StoreService(client);
    _service = CounterSaleService(client);
    _loadStores();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadStores() async {
    setState(() {
      _loadingStores = true;
      _error = null;
    });

    try {
      final stores = await _storeService.listStores();
      if (!mounted) return;

      setState(() {
        _stores = stores;
        _loadingStores = false;
        if (stores.isNotEmpty) _storeId = stores.first.id;
      });

      if (stores.isNotEmpty) _loadFirst();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStores = false;
        _error = StoreService.friendlyError(e);
      });
    }
  }

  DateTime? get _from => _range == null
      ? null
      : DateTime(_range!.start.year, _range!.start.month, _range!.start.day);

  DateTime? get _toExclusive => _range == null
      ? null
      : DateTime(_range!.end.year, _range!.end.month, _range!.end.day)
      .add(const Duration(days: 1));

  Future<void> _loadFirst() async {
    final storeId = _storeId;
    if (storeId == null) return;

    final token = ++_token;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final page = await _service.getHistory(
        storeId: storeId,
        from: _from,
        toExclusive: _toExclusive,
        search: _search,
        status: _status,
        limit: _pageSize,
      );

      if (!mounted || token != _token) return;

      setState(() {
        _rows = page;
        _hasMore = page.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() {
        _loading = false;
        _error = CounterSaleService.friendlyError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    final storeId = _storeId;
    if (storeId == null || _loading || _loadingMore || !_hasMore) return;

    final token = _token;
    setState(() => _loadingMore = true);

    try {
      final page = await _service.getHistory(
        storeId: storeId,
        from: _from,
        toExclusive: _toExclusive,
        search: _search,
        status: _status,
        limit: _pageSize,
        offset: _rows.length,
      );

      if (!mounted || token != _token) return;

      setState(() {
        _rows = [..._rows, ...page];
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CounterSaleService.friendlyError(e)),
          backgroundColor: AppTheme.red,
        ),
      );
    }
  }

  void _apply(VoidCallback change) {
    setState(change);
    _loadFirst();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      _apply(() => _search = value.trim());
    });
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );

    if (picked == null || !mounted) return;
    _apply(() => _range = picked);
  }

  Future<void> _open(SaleSummary sale) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SaleDetailScreen(saleId: sale.id)),
    );

    if (changed == true && mounted) _loadFirst();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Historial de ventas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loadFirst,
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loadingStores) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_stores.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _error != null
              ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadStores,
                child: const Text('Reintentar'),
              ),
            ],
          )
              : const Text(
            'No tienes una tienda asignada.\n'
                'Pide al administrador que te asigne una.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: [
        _filters(),
        Expanded(child: _list()),
      ],
    );
  }

  Widget _filters() {
    String d(DateTime x) => '${_two(x.day)}/${_two(x.month)}/${x.year}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          if (_stores.length > 1) ...[
            DropdownButtonFormField<String>(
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
                if (v != null && v != _storeId) _apply(() => _storeId = v);
              },
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Buscar por número, cliente, DNI o RUC',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  _debounce?.cancel();
                  _apply(() => _search = '');
                },
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _range == null
                        ? 'Todas las fechas'
                        : '${d(_range!.start)} – ${d(_range!.end)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_range != null)
                IconButton(
                  tooltip: 'Quitar fechas',
                  icon: const Icon(Icons.clear),
                  onPressed: () => _apply(() => _range = null),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final opt in const [
                  (null, 'Todas'),
                  ('completed', 'Completadas'),
                  ('voided', 'Anuladas'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(opt.$2),
                      selected: _status == opt.$1,
                      onSelected: (_) => _apply(() => _status = opt.$1),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list() {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadFirst,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadFirst,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 100),
            Icon(Icons.receipt_long_outlined, size: 64, color: AppTheme.navy),
            SizedBox(height: 16),
            Center(
              child: Text(
                'No hay ventas con estos filtros.',
                style: TextStyle(fontSize: 17),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadFirst,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _rows.length + 1,
        itemBuilder: (context, index) {
          if (index == _rows.length) return _footer();
          return _SaleCard(sale: _rows[index], onTap: () => _open(_rows[index]));
        },
      ),
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_hasMore) {
      return Center(
        child: TextButton(
          onPressed: _loadMore,
          child: const Text('Cargar más'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Text(
          'Fin del historial · ${_rows.length} ventas',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      ),
    );
  }
}

class _SaleCard extends StatelessWidget {
  final SaleSummary sale;
  final VoidCallback onTap;

  const _SaleCard({required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final voided = sale.isVoided;
    final partial = !voided && sale.refundedTotal > 0;

    final statusText = voided
        ? 'Anulada'
        : (partial ? 'Dev. parcial' : 'Completada');
    final statusColor = voided
        ? AppTheme.red
        : (partial ? Colors.orange : AppTheme.green);

    final customer = (sale.customerName ?? '').isNotEmpty
        ? sale.customerName!
        : ((sale.customerDocNumber ?? '').isNotEmpty
        ? sale.customerDocNumber!
        : 'Venta anónima');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${sale.docType == 'factura' ? 'Factura' : 'Boleta'} '
                          '${sale.fullNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppTheme.navy,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _money(sale.total),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: voided ? Colors.grey : AppTheme.navy,
                  decoration: voided ? TextDecoration.lineThrough : null,
                ),
              ),
              if (partial)
                Text(
                  'Devuelto: ${_money(sale.refundedTotal)}',
                  style: const TextStyle(color: Colors.orange),
                ),
              const SizedBox(height: 4),
              Text(
                '${_dateTime(sale.createdAt)} · ${sale.payment.label}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
              Text(
                '$customer · ${sale.userName}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}