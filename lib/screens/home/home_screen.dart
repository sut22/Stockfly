import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../providers/auth_provider.dart';
import '../../screens/organizations/organizations_screen.dart';
import '../users/users_screen.dart';
import '../movements/movements_screen.dart';
import '../products/products_screen.dart';
import '../purchase_orders/purchase_orders_screen.dart';
import '../warehouse_movements/warehouse_movements_screen.dart';
import '../../services/inventory_summary_service.dart';
import '../../services/my_warehouse_service.dart';
import '../../services/admin_warehouse_service.dart';
import '../../models/business_partner.dart';
import '../partners/partners_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final InventorySummaryService _summaryService;
  late final MyWarehouseService _warehouseService;
  late final AdminWarehouseService _adminWarehouseService;

  List<Map<String, dynamic>> _adminWarehouseOptions = [];
  String? _selectedOrganizationId;
  String? _selectedWarehouseId;
  bool _isLoadingAdminOptions = false;
  String? _adminOptionsError;
  bool _initialLoadScheduled = false;

  String? _warehouseName;
  bool _isLoadingWarehouse = true;
  String? _warehouseError;

  List<Map<String, dynamic>> _categorySummary = [];
  bool _isLoadingSummary = true;
  String? _summaryError;
  int _summaryRequestId = 0;

  @override
  void initState() {
    super.initState();

    _summaryService = InventorySummaryService(
      Supabase.instance.client,
    );

    _warehouseService = MyWarehouseService(
      Supabase.instance.client,
    );

    _adminWarehouseService = AdminWarehouseService(
      Supabase.instance.client,
    );
  }
  Future<void> _loadMyWarehouse() async {
    if (!mounted) return;

    setState(() {
      _isLoadingWarehouse = true;
      _warehouseError = null;
    });

    try {
      final warehouse = await _warehouseService.getMyWarehouse();

      if (!mounted) return;

      setState(() {
        _warehouseName = warehouse?['warehouse_name']?.toString();
        _isLoadingWarehouse = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoadingWarehouse = false;
        _warehouseError = error.toString();
      });
    }
  }
  Future<void> _loadAdminWarehouseOptions() async {
    if (!mounted) return;
    setState(() {
      _isLoadingAdminOptions = true;
      _adminOptionsError = null;
    });
    try {
      final options = await _adminWarehouseService.getWarehouseOptions();
      if (!mounted) return;
      final organizationIds = options
          .map((option) => option['organization_id']?.toString())
          .whereType<String>()
          .toSet();
      final selectedOrganization =
      organizationIds.contains(_selectedOrganizationId)
          ? _selectedOrganizationId
          : (organizationIds.isEmpty ? null : organizationIds.first);
      setState(() {
        _adminWarehouseOptions = options;
        _selectedOrganizationId = selectedOrganization;
        _selectedWarehouseId = null;
        _isLoadingAdminOptions = false;
      });
      if (selectedOrganization != null) {
        await _loadInventorySummary();
      } else if (mounted) {
        setState(() {
          _categorySummary = [];
          _isLoadingSummary = false;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingAdminOptions = false;
        _adminOptionsError = error.toString();
        _isLoadingSummary = false;
      });
    }
  }

  Future<void> _loadInventorySummary() async {
    final requestId = ++_summaryRequestId;
    if (!mounted) return;
    final isAdmin = context.read<AuthProvider>().profile?.role == AppRole.sysadmin;
    final organizationId = isAdmin ? _selectedOrganizationId : null;
    final warehouseId = isAdmin ? _selectedWarehouseId : null;
    if (isAdmin && organizationId == null) {
      setState(() {
        _categorySummary = [];
        _isLoadingSummary = false;
      });
      return;
    }
    setState(() {
      _isLoadingSummary = true;
      _summaryError = null;
    });
    try {
      final result = await _summaryService.getSummaryByCategory(
        organizationId: organizationId,
        warehouseId: warehouseId,
      );
      if (!mounted || requestId != _summaryRequestId) return;
      setState(() {
        _categorySummary = result;
        _isLoadingSummary = false;
      });
    } catch (error) {
      if (!mounted || requestId != _summaryRequestId) return;
      setState(() {
        _isLoadingSummary = false;
        _summaryError = error.toString();
      });
    }
  }

  Future<void> _openAndRefresh(Widget screen) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) await _loadInventorySummary();
  }

  String _formatQuantity(num value) {
    if (value.isFinite && value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  int get _totalAvailableProducts {
    return _categorySummary.fold<int>(
      0,
          (total, category) =>
      total + ((category['products_available'] as num?)?.toInt() ?? 0),
    );
  }

  int get _totalStockAlerts {
    return _categorySummary.fold<int>(
      0,
          (total, category) =>
      total + ((category['stock_alerts'] as num?)?.toInt() ?? 0),
    );
  }

  @override
  Widget build(BuildContext context) {

    final authProvider = context.watch<AuthProvider>();
    final profile = authProvider.profile;

    final isSysadmin = profile?.role == AppRole.sysadmin;
    final isJefePlanta = profile?.role == AppRole.jefePlanta;
    final isAlmacenero = profile?.role == AppRole.almacenero;

    if (profile != null && !_initialLoadScheduled) {
      _initialLoadScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (isSysadmin) {
          _loadAdminWarehouseOptions();
        } else {
          _loadMyWarehouse();
          _loadInventorySummary();
        }
      });
    }

    final organizations = <String, String>{};
    for (final option in _adminWarehouseOptions) {
      final id = option['organization_id']?.toString();
      if (id != null) {
        organizations[id] = option['organization_name']?.toString() ?? id;
      }
    }
    final warehousesForOrganization = _adminWarehouseOptions.where((option) =>
    option['organization_id']?.toString() == _selectedOrganizationId &&
        option['warehouse_id'] != null).toList();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'StockFlow',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authProvider.signOut();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
// SALUDO
              Text(
                'Hola, ${profile?.fullName ?? 'Usuario'}',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),

              const SizedBox(height: 6),

              Text(
                profile?.role.toString() ?? 'Usuario',
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                ),
              ),

              const SizedBox(height: 24),
              if (!isSysadmin)
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warehouse_outlined,
                          color: AppTheme.navy,
                          size: 30,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ALMACÉN ASIGNADO',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (_isLoadingWarehouse)
                                const LinearProgressIndicator()
                              else
                                Text(
                                  _warehouseError != null
                                      ? 'No se pudo consultar el almacén'
                                      : (_warehouseName ?? 'Sin almacén asignado'),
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
                ),

              if (!isSysadmin)
                const SizedBox(height: 16),
// FILTROS DEL ADMINISTRADOR
              if (isSysadmin) ...[
                const Text(
                  'Filtros del administrador',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.navy),
                ),
                const SizedBox(height: 12),
                if (_isLoadingAdminOptions)
                  const Center(child: CircularProgressIndicator())
                else if (_adminOptionsError != null) ...[
                  const Text('No se pudieron cargar las organizaciones.',
                      style: TextStyle(color: Colors.red)),
                  Text(_adminOptionsError!),
                  TextButton(
                    onPressed: _loadAdminWarehouseOptions,
                    child: const Text('Reintentar'),
                  ),
                ] else if (organizations.isEmpty)
                  const Text('No hay organizaciones activas disponibles.')
                else ...[
                    DropdownButtonFormField<String>(
                      key: ValueKey('org-$_selectedOrganizationId'),
                      initialValue: _selectedOrganizationId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Organización',
                        prefixIcon: Icon(Icons.business_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: organizations.entries.map((entry) => DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(entry.value, overflow: TextOverflow.ellipsis),
                      )).toList(),
                      onChanged: (value) {
                        if (value == null || value == _selectedOrganizationId) return;
                        setState(() {
                          _selectedOrganizationId = value;
                          _selectedWarehouseId = null;
                        });
                        _loadInventorySummary();
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('warehouse-$_selectedOrganizationId-$_selectedWarehouseId'),
                      initialValue: _selectedWarehouseId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Almacén',
                        prefixIcon: Icon(Icons.warehouse_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('Todos los almacenes'),
                        ),
                        ...warehousesForOrganization.map((option) => DropdownMenuItem<String>(
                          value: option['warehouse_id'].toString(),
                          child: Text(option['warehouse_name']?.toString() ?? 'Almacén',
                              overflow: TextOverflow.ellipsis),
                        )),
                      ],
                      onChanged: (value) {
                        if (value == _selectedWarehouseId) return;
                        setState(() => _selectedWarehouseId = value);
                        _loadInventorySummary();
                      },
                    ),
                  ],
                const SizedBox(height: 24),
              ],

// RESUMEN
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Resumen',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar inventario',
                    icon: const Icon(Icons.refresh),
                    color: AppTheme.navy,
                    onPressed: _isLoadingSummary ? null : _loadInventorySummary,
                  ),
                ],
              ),

              const SizedBox(height: 12),

              if (_isLoadingSummary)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_summaryError != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'No se pudo cargar el resumen de inventario.',
                      style: TextStyle(color: Colors.red),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _summaryError!,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    TextButton(
                      onPressed: _loadInventorySummary,
                      child: const Text('Reintentar'),
                    ),
                  ],
                )
              else ...[
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryCard(
                          icon: Icons.inventory_2_outlined,
                          title: 'Productos con stock',
                          value: '$_totalAvailableProducts',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SummaryCard(
                          icon: Icons.warning_amber_rounded,
                          title: 'Alertas',
                          value: '$_totalStockAlerts',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Existencias por categoría',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_categorySummary.isEmpty)
                    const Text('No hay categorías disponibles.')
                  else
                    ..._categorySummary.map((category) {
                      final name =
                          category['category_name']?.toString() ?? 'Sin categoría';
                      final products =
                          (category['products_available'] as num?)?.toInt() ?? 0;
                      final units =
                          (category['units_available'] as num?) ?? 0;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        color: Colors.white,
                        child: ListTile(
                          leading: const Icon(
                            Icons.category_outlined,
                            color: AppTheme.navy,
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text('$products productos con stock'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatQuantity(units),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.navy,
                                ),
                              ),
                              const Text(
                                'unidades',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],

              const SizedBox(height: 24),

// OPCIONES
              const Text(
                'Acciones',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),

              const SizedBox(height: 12),

              if (isSysadmin || isJefePlanta)
                _MenuCard(
                  icon: Icons.people_outline,
                  title: 'Gestión de usuarios',
                  subtitle: 'Administrar cuentas y roles',
                  onTap: () => _openAndRefresh(const UsersScreen()),
                ),

              if (isSysadmin)
                _MenuCard(
                  icon: Icons.business_outlined,
                  title: 'Organizaciones',
                  subtitle: 'Administrar clientes corporativos',
                  onTap: () => _openAndRefresh(const OrganizationsScreen()),
                ),
              if (isSysadmin || isJefePlanta)
                _MenuCard(
                  icon: Icons.local_shipping_outlined,
                  title: 'Proveedores',
                  subtitle: 'Registrar y consultar proveedores',
                  onTap: () => _openAndRefresh(
                    const PartnersScreen(type: PartnerType.supplier),
                  ),
                ),
              if (isSysadmin || isJefePlanta)
                _MenuCard(
                  icon: Icons.storefront_outlined,
                  title: 'Clientes',
                  subtitle: 'Registrar y consultar clientes',
                  onTap: () => _openAndRefresh(
                    const PartnersScreen(type: PartnerType.customer),
                  ),
                ),
              if (isSysadmin || isJefePlanta || isAlmacenero)
                _MenuCard(
                  icon: Icons.receipt_long_outlined,
                  title: 'Órdenes de compra',
                  subtitle: 'Registrar y recibir órdenes de compra',
                  onTap: () => _openAndRefresh(const PurchaseOrdersScreen()),
                ),
              if (isSysadmin || isAlmacenero)
                _MenuCard(
                  icon: Icons.warehouse_outlined,
                  title: 'Registro de movimientos',
                  subtitle: 'Registrar entradas, salidas y mermas por almacén',
                  onTap: () => _openAndRefresh(const WarehouseMovementsScreen()),
                ),
              if (isSysadmin || isAlmacenero)
                _MenuCard(
                  icon: Icons.swap_vert,
                  title: 'Historial de movimientos',
                  subtitle: 'Consultar operaciones y movimientos registrados',
                  onTap: () => _openAndRefresh(const MovementsScreen()),
                ),

              _MenuCard(
                icon: Icons.inventory_outlined,
                title: 'Productos',
                subtitle: 'Consultar inventario y productos',
                onTap: () => _openAndRefresh(
                  ProductsScreen(
                    initialOrganizationId: _selectedOrganizationId,
                    initialWarehouseId: _selectedWarehouseId,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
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
          Icon(
            icon,
            size: 30,
            color: AppTheme.navy,
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 8,
        ),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppTheme.navy.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: AppTheme.navy,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.navy,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(
          Icons.chevron_right,
        ),
        onTap: onTap,
      ),
    );
  }
}
