import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/organization.dart';
import '../../models/shelf_models.dart';
import '../../services/organization_service.dart';
import '../../services/store_service.dart';

// =========================================================================
// LISTA DE TIENDAS (solo sysadmin)
// =========================================================================

class StoresScreen extends StatefulWidget {
  const StoresScreen({super.key});

  @override
  State<StoresScreen> createState() => _StoresScreenState();
}

class _StoresScreenState extends State<StoresScreen> {
  late final StoreService _service;

  List<Store> _stores = [];
  List<Map<String, dynamic>> _warehouses = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = StoreService(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final stores = await _service.listStores();
      final warehouses = await _service.listWarehouses();

      if (!mounted) return;

      setState(() {
        _stores = stores;
        _warehouses = warehouses;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = StoreService.friendlyError(e);
      });
    }
  }

  String _warehouseName(String id) {
    for (final w in _warehouses) {
      if (w['id'].toString() == id) return w['name'].toString();
    }
    return 'Almacén no disponible';
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  Future<void> _create() async {
    List<Organization> organizations;

    try {
      final all = await context.read<OrganizationService>().listOrganizations();
      organizations =
          all.where((o) => o.status == OrganizationStatus.active).toList();
    } catch (e) {
      _showMessage('No se pudieron cargar las organizaciones: $e');
      return;
    }

    if (!mounted) return;

    final result = await showDialog<_StoreForm>(
      context: context,
      builder: (_) => _StoreDialog(
        organizations: organizations,
        warehouses: _warehouses,
      ),
    );

    if (result == null || !mounted) return;

    try {
      await _service.createStore(
        organizationId: result.organizationId,
        warehouseId: result.warehouseId,
        name: result.name,
        address: result.address,
      );
      _showMessage('Tienda creada.', color: AppTheme.green);
      _load();
    } catch (e) {
      _showMessage(
        StoreService.isUniqueViolation(e)
            ? 'Ya existe una tienda con ese nombre en la organización.'
            : 'No se pudo crear la tienda: ${StoreService.friendlyError(e)}',
        color: AppTheme.red,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Tiendas y precios',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Nueva tienda'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _load,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      )
          : RefreshIndicator(
        onRefresh: _load,
        child: _stores.isEmpty
            ? ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('Todavía no hay tiendas.')),
          ],
        )
            : ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          itemCount: _stores.length,
          itemBuilder: (context, index) {
            final store = _stores[index];

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 1,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.navy,
                  child: Icon(Icons.storefront_outlined,
                      color: Colors.white),
                ),
                title: Text(
                  store.name,
                  style:
                  const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Abastece: ${_warehouseName(store.warehouseId)}'
                      '${store.address.isEmpty ? '' : '\n${store.address}'}',
                ),
                isThreeLine: store.address.isNotEmpty,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StorePricesScreen(store: store),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StoreForm {
  final String organizationId;
  final String warehouseId;
  final String name;
  final String address;

  const _StoreForm({
    required this.organizationId,
    required this.warehouseId,
    required this.name,
    required this.address,
  });
}

class _StoreDialog extends StatefulWidget {
  final List<Organization> organizations;
  final List<Map<String, dynamic>> warehouses;

  const _StoreDialog({required this.organizations, required this.warehouses});

  @override
  State<_StoreDialog> createState() => _StoreDialogState();
}

class _StoreDialogState extends State<_StoreDialog> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  String? _organizationId;
  String? _warehouseId;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.organizations.isNotEmpty) {
      _organizationId = widget.organizations.first.id;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _orgWarehouses => widget.warehouses
      .where((w) => w['organization_id']?.toString() == _organizationId)
      .toList();

  void _submit() {
    final name = _name.text.trim();

    if (_organizationId == null || _warehouseId == null || name.isEmpty) {
      setState(() => _error = 'Completa organización, almacén y nombre.');
      return;
    }

    Navigator.pop(
      context,
      _StoreForm(
        organizationId: _organizationId!,
        warehouseId: _warehouseId!,
        name: name,
        address: _address.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva tienda'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _organizationId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Organización'),
              items: [
                for (final o in widget.organizations)
                  DropdownMenuItem<String>(
                    value: o.id,
                    child: Text(o.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                _organizationId = v;
                _warehouseId = null;
              }),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('wh-$_organizationId'),
              initialValue: _warehouseId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Almacén que la abastece',
              ),
              items: [
                for (final w in _orgWarehouses)
                  DropdownMenuItem<String>(
                    value: w['id'].toString(),
                    child: Text(w['name'].toString(),
                        overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _warehouseId = v),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre de la tienda'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _address,
              textCapitalization: TextCapitalization.sentences,
              decoration:
              const InputDecoration(labelText: 'Dirección (opcional)'),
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
        FilledButton(onPressed: _submit, child: const Text('Crear')),
      ],
    );
  }
}

// =========================================================================
// PRECIOS POR TIENDA
// =========================================================================

class StorePricesScreen extends StatefulWidget {
  final Store store;

  const StorePricesScreen({super.key, required this.store});

  @override
  State<StorePricesScreen> createState() => _StorePricesScreenState();
}

class _StorePricesScreenState extends State<StorePricesScreen> {
  late final StoreService _service;
  late Future<List<ShelfProduct>> _future;

  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _service = StoreService(Supabase.instance.client);
    _future = _service.getShelfProducts(widget.store.id);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _service.getShelfProducts(widget.store.id);
    });
  }

  Future<void> _editPrice(ShelfProduct product) async {
    final controller = TextEditingController(
      text: product.salePrice?.toStringAsFixed(2) ?? '',
    );

    final price = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(product.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Precio de venta',
            prefixText: 'S/ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (v == null || !v.isFinite || v < 0) return;
              Navigator.pop(dialogContext, v);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (price == null || !mounted) return;

    try {
      await _service.setPrice(
        storeId: widget.store.id,
        productId: product.productId,
        price: price,
      );
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'No se pudo guardar el precio: ${StoreService.friendlyError(e)}'),
          backgroundColor: AppTheme.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Precios de venta',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(widget.store.name, style: const TextStyle(fontSize: 13)),
          ],
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Buscar por nombre o SKU',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ShelfProduct>>(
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
                          Text(
                            StoreService.friendlyError(snapshot.error!),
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

                final q = _query.trim().toLowerCase();

                final items = (snapshot.data ?? []).where((p) {
                  return q.isEmpty ||
                      p.name.toLowerCase().contains(q) ||
                      p.sku.toLowerCase().contains(q);
                }).toList();

                if (items.isEmpty) {
                  return const Center(child: Text('Sin productos.'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final p = items[index];

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 1,
                      child: ListTile(
                        title: Text(
                          p.name,
                          style:
                          const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('SKU: ${p.sku}'),
                        trailing: Text(
                          p.salePrice == null
                              ? 'Sin precio'
                              : 'S/ ${p.salePrice!.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: p.salePrice == null
                                ? Colors.orange
                                : AppTheme.navy,
                          ),
                        ),
                        onTap: () => _editPrice(p),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}