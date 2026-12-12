import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/shelf_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import '../../services/shelf_stockout_service.dart';
import '../../services/store_service.dart';
import '../products/barcode_scanner_screen.dart';

String _fmtQty(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// Consulta rápida y de SOLO LECTURA de precio y existencias teóricas.
/// Permite reportar un quiebre visual sin tocar el inventario.
class ShelfQueryScreen extends StatefulWidget {
  const ShelfQueryScreen({super.key});

  @override
  State<ShelfQueryScreen> createState() => _ShelfQueryScreenState();
}

class _ShelfQueryScreenState extends State<ShelfQueryScreen> {
  late final StoreService _storeService;
  late final ShelfStockoutService _stockoutService;

  final _searchController = TextEditingController();
  String _query = '';
  String? _categoryId;

  List<Store> _stores = [];
  String? _storeId;
  bool _loadingStores = true;
  String? _storesError;

  Future<List<ShelfProduct>>? _future;

  @override
  void initState() {
    super.initState();

    final client = Supabase.instance.client;
    _storeService = StoreService(client);
    _stockoutService = ShelfStockoutService(client);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProductsProvider>().loadCategories();
      _loadStores();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

      // Un jefe de planta solo ve su tienda: queda preseleccionada.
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
      _categoryId = null;
      _future = _storeService.getShelfProducts(id);
    });
  }

  Future<void> _reload() async {
    final id = _storeId;
    if (id == null) return;

    final future = _storeService.getShelfProducts(id);
    setState(() => _future = future);

    try {
      await future;
    } catch (_) {
      // El error se muestra en el FutureBuilder.
    }
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (code != null && mounted) {
      setState(() {
        _searchController.text = code;
        _query = code;
      });
    }
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  // ---------------------------------------------------------------------
  // REPORTE DE QUIEBRE
  // ---------------------------------------------------------------------

  Future<void> _report(ShelfProduct product) async {
    final storeId = _storeId;
    if (storeId == null) return;

    final notesController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.report_gmailerrorred_outlined,
            color: AppTheme.amber, size: 40),
        title: const Text('Reportar quiebre visual'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('SKU: ${product.sku}'),
              const SizedBox(height: 12),
              Text(
                'Se avisará al equipo de almacén para que reponga. '
                    'No se modifica el inventario.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  hintText: 'Ej. Pasillo 3, anaquel inferior',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enviar alerta'),
          ),
        ],
      ),
    );

    final notes = notesController.text.trim();
    notesController.dispose();

    if (confirmed != true || !mounted) return;

    try {
      await _stockoutService.report(
        storeId: storeId,
        productId: product.productId,
        notes: notes,
      );

      _showMessage('Alerta enviada al equipo de almacén.',
          color: AppTheme.green);
      _reload();
    } catch (e) {
      _showMessage(ShelfStockoutService.friendlyError(e),
          color: AppTheme.red);
      _reload();
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isAdmin =
        context.watch<AuthProvider>().profile?.role == AppRole.sysadmin;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Consulta de anaquel',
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
      body: _buildBody(isAdmin),
    );
  }

  Widget _buildBody(bool isAdmin) {
    if (_loadingStores) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_storesError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              const Text(
                'No se pudieron cargar las tiendas.',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_storesError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadStores,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: _storeSelector(isAdmin),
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
        Expanded(child: _productsArea()),
      ],
    );
  }

  Widget _storeSelector(bool isAdmin) {
    if (isAdmin && _stores.length > 1) {
      return DropdownButtonFormField<String>(
        key: ValueKey('store-$_storeId'),
        initialValue: _storeId,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Tienda',
          prefixIcon: Icon(Icons.storefront_outlined),
        ),
        items: [
          for (final s in _stores)
            DropdownMenuItem<String>(
              value: s.id,
              child: Text(s.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) {
          if (value != null && value != _storeId) _selectStore(value);
        },
      );
    }

    final store = _stores.firstWhere(
          (s) => s.id == _storeId,
      orElse: () => _stores.first,
    );

    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.storefront_outlined,
                color: AppTheme.navy, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TIENDA',
                    style:
                    TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  Text(
                    store.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _productsArea() {
    final future = _future;

    if (future == null) {
      return const Center(child: Text('Selecciona una tienda.'));
    }

    final provider = context.watch<ProductsProvider>();

    return FutureBuilder<List<ShelfProduct>>(
      future: future,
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
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  const Text(
                    'No se pudo cargar el anaquel.',
                    style:
                    TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(StoreService.friendlyError(snapshot.error!),
                      textAlign: TextAlign.center),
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

        final all = snapshot.data ?? [];
        final q = _query.trim().toLowerCase();

        final filtered = all.where((p) {
          final matchesCategory =
              _categoryId == null || p.categoryId == _categoryId;

          final matchesSearch = q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.sku.toLowerCase().contains(q) ||
              (p.barcode ?? '').toLowerCase().contains(q);

          return matchesCategory && matchesSearch;
        }).toList();

        final categoryIds = <String>{
          for (final p in all)
            if (p.categoryId != null) p.categoryId!,
        };

        return Column(
          children: [
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('Todas (${all.length})'),
                      selected: _categoryId == null,
                      onSelected: (_) => setState(() => _categoryId = null),
                    ),
                  ),
                  for (final id in categoryIds)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          '${provider.categoryName(id)} '
                              '(${all.where((p) => p.categoryId == id).length})',
                        ),
                        selected: _categoryId == id,
                        onSelected: (_) => setState(() => _categoryId = id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: filtered.isEmpty
                    ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 120),
                    Center(child: Text('No hay productos para mostrar.')),
                  ],
                )
                    : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final p = filtered[index];

                    return _ShelfCard(
                      product: p,
                      categoryName: provider.categoryName(p.categoryId),
                      unitName: provider.unitName(p.unitCode),
                      onReport: () => _report(p),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ShelfCard extends StatelessWidget {
  final ShelfProduct product;
  final String categoryName;
  final String unitName;
  final VoidCallback onReport;

  const _ShelfCard({
    required this.product,
    required this.categoryName,
    required this.unitName,
    required this.onReport,
  });

  @override
  Widget build(BuildContext context) {
    final hasPrice = product.salePrice != null;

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
          Text(
            product.name,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'SKU: ${product.sku} • $categoryName',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PRECIO',
                      style:
                      TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    Text(
                      hasPrice
                          ? 'S/ ${product.salePrice!.toStringAsFixed(2)}'
                          : 'Sin precio',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: hasPrice ? AppTheme.navy : Colors.orange,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STOCK TEÓRICO',
                      style:
                      TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    Text(
                      '${_fmtQty(product.stock)} $unitName',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: product.hasPendingReport
                ? Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.hourglass_top, size: 18, color: Colors.orange),
                  SizedBox(width: 8),
                  Text(
                    'Quiebre reportado · esperando reposición',
                    style: TextStyle(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            )
                : OutlinedButton.icon(
              onPressed: onReport,
              icon: const Icon(Icons.report_gmailerrorred_outlined),
              label: const Text('Reportar quiebre visual en anaquel'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.red,
                side: const BorderSide(color: AppTheme.red),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}