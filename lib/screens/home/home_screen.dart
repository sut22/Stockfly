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
import '../../services/inventory_summary_service.dart';
import '../../services/my_warehouse_service.dart';
import '../../services/purchase_orders_service.dart';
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
  late final PurchaseOrdersService _ordersService;

  List<Map<String, dynamic>> _adminWarehouseOptions = [];
  String? _selectedOrganizationId;
  String? _selectedWarehouseId;
  bool _isLoadingAdminOptions = false;
  String? _adminOptionsError;
  bool _initialLoadScheduled = false;

  String? _warehouseName;
  String? _myWarehouseId;
  String? _myOrganizationId;
  bool _isLoadingWarehouse = true;
  String? _warehouseError;

  List<Map<String, dynamic>> _categorySummary = [];
  bool _isLoadingSummary = true;
  String? _summaryError;
  int _summaryRequestId = 0;

  int? _pendingOrders;
  bool _isLoadingPending = false;
  bool _pendingOrdersError = false;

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

    _ordersService = PurchaseOrdersService();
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
        _myWarehouseId = warehouse?['warehouse_id']?.toString();
        _myOrganizationId = warehouse?['organization_id']?.toString();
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

  Future<void> _loadPendingOrders() async {
    if (!mounted) return;

    final role = context.read<AuthProvider>().profile?.role;
    final canSee = role == AppRole.sysadmin ||
        role == AppRole.jefePlanta ||
        role == AppRole.almacenero;

    if (!canSee) return;

    setState(() {
      _isLoadingPending = true;
      _pendingOrdersError = false;
    });

    try {
      final orders = await _ordersService.getPurchaseOrders();

      if (!mounted) return;

      setState(() {
        _pendingOrders =
            orders.where((o) => o['status']?.toString() == 'pending').length;
        _isLoadingPending = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _pendingOrdersError = true;
        _isLoadingPending = false;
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
    final isAdmin =
        context.read<AuthProvider>().profile?.role == AppRole.sysadmin;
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
    if (!mounted) return;
    _loadPendingOrders();
    await _loadInventorySummary();
  }

  /// Cierra el drawer y luego abre la pantalla indicada.
  Future<void> _openFromDrawer(Widget screen) async {
    Navigator.of(context).pop(); // cierra el drawer
    await _openAndRefresh(screen);
  }

  /// Abre Productos directamente en modo inventario.
  Future<void> _openInventory() async {
    final profile = context.read<AuthProvider>().profile;
    final isSysadmin = profile?.role == AppRole.sysadmin;

    final organizationId = isSysadmin
        ? _selectedOrganizationId
        : (_myOrganizationId ?? profile?.organizationId);
    final warehouseId = isSysadmin ? _selectedWarehouseId : _myWarehouseId;

    if (organizationId == null || warehouseId == null) {
      final message = isSysadmin
          ? 'Selecciona un almacén para ver el inventario.'
          : (_isLoadingWarehouse
          ? 'Cargando tu almacén, intenta de nuevo en un momento.'
          : 'No tienes un almacén asignado.');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    await _openAndRefresh(
      ProductsScreen(
        initialOrganizationId: organizationId,
        initialWarehouseId: warehouseId,
      ),
    );
  }

  /// Cierra el drawer y luego la sesión.
  Future<void> _signOutFromDrawer(AuthProvider authProvider) async {
    Navigator.of(context).pop(); // cierra el drawer
    await authProvider.signOut();
  }

  int get _totalStockAlerts {
    return _categorySummary.fold<int>(
      0,
          (total, category) =>
      total + ((category['stock_alerts'] as num?)?.toInt() ?? 0),
    );
  }

  // ---------------------------------------------------------------------
  // DRAWER
  // ---------------------------------------------------------------------

  /// Devuelve las entradas de un grupo del drawer:
  /// - sin entradas visibles: nada
  /// - una sola entrada: ítem normal (sin desplegable)
  /// - varias: grupo desplegable
  List<Widget> _drawerGroup({
    required IconData icon,
    required String title,
    required List<_DrawerEntry> entries,
  }) {
    if (entries.isEmpty) return const [];

    if (entries.length == 1) {
      final e = entries.first;
      return [_DrawerItem(icon: e.icon, title: e.title, onTap: e.onTap)];
    }

    return [
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 20),
          iconColor: AppTheme.navy,
          collapsedIconColor: AppTheme.navy,
          leading: Icon(icon, color: AppTheme.navy),
          title: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.navy,
            ),
          ),
          children: [
            for (final e in entries)
              _DrawerItem(
                icon: e.icon,
                title: e.title,
                onTap: e.onTap,
                indent: 16,
              ),
          ],
        ),
      ),
    ];
  }

  Widget _buildDrawer({
    required AuthProvider authProvider,
    required bool isSysadmin,
    required bool isJefePlanta,
    required bool isAlmacenero,
  }) {
    final items = <Widget>[
      // PRODUCTOS
      _DrawerItem(
        icon: Icons.inventory_outlined,
        title: 'Productos',
        onTap: () => _openFromDrawer(
          ProductsScreen(
            initialOrganizationId: _selectedOrganizationId,
            initialWarehouseId: _selectedWarehouseId,
          ),
        ),
      ),

      // MOVIMIENTOS (el registro se hace con "Nuevo movimiento" dentro)
      if (isSysadmin || isAlmacenero)
        _DrawerItem(
          icon: Icons.swap_vert,
          title: 'Movimientos',
          onTap: () => _openFromDrawer(const MovementsScreen()),
        ),

      // COMPRAS
      ..._drawerGroup(
        icon: Icons.shopping_cart_outlined,
        title: 'Compras',
        entries: [
          if (isSysadmin || isJefePlanta)
            _DrawerEntry(
              icon: Icons.local_shipping_outlined,
              title: 'Proveedores',
              onTap: () => _openFromDrawer(
                const PartnersScreen(type: PartnerType.supplier),
              ),
            ),
          if (isSysadmin || isJefePlanta || isAlmacenero)
            _DrawerEntry(
              icon: Icons.receipt_long_outlined,
              title: 'Órdenes de compra',
              onTap: () => _openFromDrawer(const PurchaseOrdersScreen()),
            ),
        ],
      ),

      // CLIENTES
      if (isSysadmin || isJefePlanta)
        _DrawerItem(
          icon: Icons.storefront_outlined,
          title: 'Clientes',
          onTap: () => _openFromDrawer(
            const PartnersScreen(type: PartnerType.customer),
          ),
        ),

      // ADMINISTRACIÓN
      ..._drawerGroup(
        icon: Icons.admin_panel_settings_outlined,
        title: 'Administración',
        entries: [
          if (isSysadmin || isJefePlanta)
            _DrawerEntry(
              icon: Icons.people_outline,
              title: 'Gestión de usuarios',
              onTap: () => _openFromDrawer(const UsersScreen()),
            ),
          if (isSysadmin)
            _DrawerEntry(
              icon: Icons.business_outlined,
              title: 'Organizaciones',
              onTap: () => _openFromDrawer(const OrganizationsScreen()),
            ),
        ],
      ),
    ];

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            // CABECERA
            Container(
              width: double.infinity,
              color: AppTheme.navy,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: const Text(
                'StockFlow',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            // OPCIONES
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: items,
              ),
            ),

            // CERRAR SESIÓN (al final)
            const Divider(height: 1),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.logout, color: AppTheme.red),
              title: const Text(
                'Cerrar sesión',
                style: TextStyle(
                  color: AppTheme.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => _signOutFromDrawer(authProvider),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final profile = authProvider.profile;

    final isSysadmin = profile?.role == AppRole.sysadmin;
    final isJefePlanta = profile?.role == AppRole.jefePlanta;
    final isAlmacenero = profile?.role == AppRole.almacenero;
    final canSeeOrders = isSysadmin || isJefePlanta || isAlmacenero;

    final pendingValue = _pendingOrdersError
        ? '–'
        : (_pendingOrders == null ? '…' : '$_pendingOrders');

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
        _loadPendingOrders();
      });
    }

    final organizations = <String, String>{};
    for (final option in _adminWarehouseOptions) {
      final id = option['organization_id']?.toString();
      if (id != null) {
        organizations[id] = option['organization_name']?.toString() ?? id;
      }
    }
    final warehousesForOrganization = _adminWarehouseOptions
        .where((option) =>
    option['organization_id']?.toString() == _selectedOrganizationId &&
        option['warehouse_id'] != null)
        .toList();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        // Al existir un drawer, Flutter agrega automáticamente el botón ☰.
        title: const Text(
          'StockFlow',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      drawer: _buildDrawer(
        authProvider: authProvider,
        isSysadmin: isSysadmin,
        isJefePlanta: isJefePlanta,
        isAlmacenero: isAlmacenero,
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
                profile?.role.label ?? 'Usuario',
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
                                      : (_warehouseName ??
                                      'Sin almacén asignado'),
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

              if (!isSysadmin) const SizedBox(height: 16),

              // FILTROS DEL ADMINISTRADOR
              if (isSysadmin) ...[
                const Text(
                  'Filtros del administrador',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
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
                      items: organizations.entries
                          .map((entry) => DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(entry.value,
                            overflow: TextOverflow.ellipsis),
                      ))
                          .toList(),
                      onChanged: (value) {
                        if (value == null ||
                            value == _selectedOrganizationId) {
                          return;
                        }
                        setState(() {
                          _selectedOrganizationId = value;
                          _selectedWarehouseId = null;
                        });
                        _loadInventorySummary();
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(
                          'warehouse-$_selectedOrganizationId-$_selectedWarehouseId'),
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
                        ...warehousesForOrganization
                            .map((option) => DropdownMenuItem<String>(
                          value: option['warehouse_id'].toString(),
                          child: Text(
                              option['warehouse_name']?.toString() ??
                                  'Almacén',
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
                    onPressed: _isLoadingSummary
                        ? null
                        : () {
                      _loadInventorySummary();
                      _loadPendingOrders();
                    },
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
                      if (canSeeOrders) ...[
                        Expanded(
                          child: _SummaryCard(
                            icon: Icons.receipt_long_outlined,
                            title: 'Órdenes pendientes',
                            value: pendingValue,
                            onTap: () =>
                                _openAndRefresh(const PurchaseOrdersScreen()),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: _SummaryCard(
                          icon: Icons.warning_amber_rounded,
                          title: 'Alertas',
                          value: '$_totalStockAlerts',
                          onTap: _openInventory,
                        ),
                      ),
                    ],
                  ),
                ],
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
  final VoidCallback? onTap;

  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      icon,
                      size: 30,
                      color: AppTheme.navy,
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right,
                        color: Colors.grey.shade500,
                      ),
                  ],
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
          ),
        ),
      ),
    );
  }
}

/// Datos de una opción dentro de un grupo del drawer.
class _DrawerEntry {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _DrawerEntry({
    required this.icon,
    required this.title,
    required this.onTap,
  });
}

/// Opción del menú lateral: solo ícono + título.
class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final double indent;

  const _DrawerItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.indent = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.only(left: 20 + indent, right: 20),
      leading: Icon(icon, color: AppTheme.navy),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: AppTheme.navy,
        ),
      ),
      onTap: onTap,
    );
  }
}