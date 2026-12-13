import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/screens/count_dispute/count_dispute_screen.dart';
import 'package:stockfly/services/inventory_service.dart';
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
import '../shelf/pending_restocks_screen.dart';
import '../shelf/shelf_query_screen.dart';
import '../shelf/stores_screen.dart';
import '../../models/shelf_models.dart';
import '../../services/shelf_stockout_service.dart';
import '../../services/store_service.dart';
import '../audit/movement_audit_log_screen.dart';
import '../sales/counter_sale_screen.dart';
import '../sales/sales_history_screen.dart';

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
  late final StoreService _storeService;
  late final ShelfStockoutService _stockoutService;
  late InventoryService _inventoryService;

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

  // Ubicación seleccionada: almacén (por defecto) o tienda.
  bool _storeMode = false;
  String? _selectedStoreId;
  String? _myStoreId;
  List<Store> _stores = [];

  int? _pendingRestocks;
  bool _restocksError = false;
  int _restocksRequestId = 0;

  @override
  void initState() {
    super.initState();

    _inventoryService = context.read<InventoryService>();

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
    _storeService = StoreService(Supabase.instance.client);
    _stockoutService = ShelfStockoutService(Supabase.instance.client);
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
      // Con un almacén seleccionado, solo las órdenes de ese almacén.
      final warehouseId = role == AppRole.sysadmin
          ? _selectedWarehouseId
          : _myWarehouseId;

      final orders = await _ordersService.getPurchaseOrders(
        warehouseId: warehouseId,
      );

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
        _storeMode = false;
        _selectedStoreId = null;
        _isLoadingAdminOptions = false;
      });
      _loadPendingOrders();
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



  Future<void> _loadStores() async {
    try {
      final stores = await _storeService.listStores();
      if (!mounted) return;
      setState(() => _stores = stores);
    } catch (e) {
      debugPrint('ERROR CARGANDO TIENDAS: $e');
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudieron cargar las tiendas: ${StoreService.friendlyError(e)}',
          ),
        ),
      );
    }
  }

  String? _storeNameById(String? id) {
    if (id == null) return null;

    for (final store in _stores) {
      if (store.id == id) return store.name;
    }

    return null;
  }

  Future<void> _loadPendingRestocks() async {
    if (!mounted) return;

    final storeId = _selectedStoreId;
    if (!_storeMode || storeId == null) return;

    final requestId = ++_restocksRequestId;

    setState(() => _restocksError = false);

    try {
      final count = await _stockoutService.countPending(storeId: storeId);

      if (!mounted || requestId != _restocksRequestId) return;

      setState(() => _pendingRestocks = count);
    } catch (_) {
      if (!mounted || requestId != _restocksRequestId) return;

      setState(() => _restocksError = true);
    }
  }

  /// Usuario sin almacén pero con tienda: arranca en modo tienda.
  void _applyDefaultLocation() {
    if (!mounted) return;

    if (_myWarehouseId == null && _myStoreId != null) {
      setState(() {
        _storeMode = true;
        _selectedStoreId = _myStoreId;
        _pendingRestocks = null;
      });
      _loadPendingRestocks();
    }
  }

  /// Selector del administrador: 'all' | 'wh:<id>' | 'st:<id>'.
  void _onAdminLocationChanged(String? value) {
    if (value == null) return;

    if (value.startsWith('st:')) {
      setState(() {
        _storeMode = true;
        _selectedStoreId = value.substring(3);
        _selectedWarehouseId = null;
        _pendingRestocks = null;
      });
      _loadPendingRestocks();
      _loadCountDisputes();
      return;
    }

    setState(() {
      _storeMode = false;
      _selectedStoreId = null;
      _selectedWarehouseId = value == 'all' ? null : value.substring(3);
    });
    _loadInventorySummary();
    _loadPendingOrders();
    _loadCountDisputes();
  }

  /// Selector del usuario con almacén y tienda: 'wh' | 'st'.
  void _onMyLocationChanged(String? value) {
    if (value == null) return;

    if (value == 'st') {
      setState(() {
        _storeMode = true;
        _selectedStoreId = _myStoreId;
        _pendingRestocks = null;
      });
      _loadPendingRestocks();
    } else {
      setState(() {
        _storeMode = false;
        _selectedStoreId = null;
      });
      _loadInventorySummary();
      _loadPendingOrders();
    }
  }

  Widget _locationCard(IconData icon, String caption, String name) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.navy, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name,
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

  /// Ubicación de un usuario que no es administrador: su almacén y/o su tienda.
  Widget _buildMyLocationSelector() {
    if (_isLoadingWarehouse) {
      return const Card(
        color: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        ),
      );
    }

    final hasWarehouse = _myWarehouseId != null;
    final hasStore = _myStoreId != null;
    final warehouseName = _warehouseName ?? 'Almacén';
    final storeName = _storeNameById(_myStoreId) ?? 'Tienda';

    if (!hasWarehouse && !hasStore) {
      return _locationCard(
        Icons.warehouse_outlined,
        'UBICACIÓN',
        _warehouseError != null
            ? 'No se pudo consultar el almacén'
            : 'Sin almacén ni tienda asignados',
      );
    }

    if (hasWarehouse && hasStore) {
      return DropdownButtonFormField<String>(
        key: ValueKey('mine-${_storeMode ? 'st' : 'wh'}'),
        initialValue: _storeMode ? 'st' : 'wh',
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Almacén o tienda',
          prefixIcon: Icon(
            _storeMode ? Icons.storefront_outlined : Icons.warehouse_outlined,
          ),
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem<String>(
            value: 'wh',
            child: Text('Almacén: $warehouseName',
                overflow: TextOverflow.ellipsis),
          ),
          DropdownMenuItem<String>(
            value: 'st',
            child: Text('Tienda: $storeName',
                overflow: TextOverflow.ellipsis),
          ),
        ],
        onChanged: _onMyLocationChanged,
      );
    }

    return hasWarehouse
        ? _locationCard(
      Icons.warehouse_outlined,
      'ALMACÉN ASIGNADO',
      warehouseName,
    )
        : _locationCard(
      Icons.storefront_outlined,
      'TIENDA ASIGNADA',
      storeName,
    );
  }

  /// Resumen en modo tienda: botón de reposiciones pendientes.
  Widget _buildRestocksSummary(bool canSee) {
    if (!canSee) return const SizedBox.shrink();

    final value = _restocksError
        ? '–'
        : (_pendingRestocks == null ? '…' : '$_pendingRestocks');

    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            icon: Icons.notification_important_outlined,
            title: 'Reposiciones pendientes',
            value: value,
            onTap: () => _openAndRefresh(
              PendingRestocksScreen(initialStoreId: _selectedStoreId),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(child: SizedBox.shrink()),
      ],
    );
  }

  Future<void> _openAndRefresh(Widget screen) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (!mounted) return;
    _loadPendingOrders();
    _loadPendingRestocks();
    _loadCountDisputes();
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

  /// Abre la auditoría general de la organización elegida en el Inicio.
  Future<void> _openAuditLog() async {
    final profile = context.read<AuthProvider>().profile;
    final isSysadmin = profile?.role == AppRole.sysadmin;

    final organizationId = isSysadmin
        ? _selectedOrganizationId
        : (_myOrganizationId ?? profile?.organizationId);

    if (organizationId == null) {
      Navigator.of(context).pop(); // cierra el drawer
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona una organización.')),
      );
      return;
    }

    String? organizationName;

    if (isSysadmin) {
      for (final option in _adminWarehouseOptions) {
        if (option['organization_id']?.toString() == organizationId) {
          organizationName = option['organization_name']?.toString();
          break;
        }
      }
    }

    await _openFromDrawer(
      MovementAuditLogScreen(
        organizationId: organizationId,
        organizationName: organizationName,
        initialWarehouseId: isSysadmin ? _selectedWarehouseId : null,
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
    required bool isVendedor,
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

      // SALA DE VENTAS
      ..._drawerGroup(
        icon: Icons.storefront_outlined,
        title: 'Sala de ventas',
        entries: [
          if (isSysadmin || isJefePlanta)
            _DrawerEntry(
              icon: Icons.fact_check_outlined,
              title: 'Consulta de percha',
              onTap: () => _openFromDrawer(const ShelfQueryScreen()),
            ),
          if (isSysadmin || isJefePlanta || isAlmacenero)
            _DrawerEntry(
              icon: Icons.notification_important_outlined,
              title: 'Reposiciones pendientes',
              onTap: () => _openFromDrawer(const PendingRestocksScreen()),
            ),
          if (isSysadmin || isJefePlanta || isAlmacenero || isVendedor)
            _DrawerEntry(
              icon: Icons.point_of_sale,
              title: 'Venta de mostrador',
              onTap: () => _openFromDrawer(const CounterSaleScreen()),
            ),
          if (isSysadmin || isJefePlanta || isAlmacenero || isVendedor)
            _DrawerEntry(
              icon: Icons.receipt_long_outlined,
              title: 'Historial de ventas',
              onTap: () => _openFromDrawer(const SalesHistoryScreen()),
            ),
          if (isSysadmin)
            _DrawerEntry(
              icon: Icons.sell_outlined,
              title: 'Tiendas y precios',
              onTap: () => _openFromDrawer(const StoresScreen()),
            ),
        ],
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
          if (isSysadmin || isJefePlanta)
            _DrawerEntry(
              icon: Icons.manage_search,
              title: 'Auditoría de movimientos',
              onTap: _openAuditLog,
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

    final isSysadmin = profile?.has(AppRole.sysadmin) ?? false;
    final isJefePlanta = profile?.has(AppRole.jefePlanta) ?? false;
    final isAlmacenero = profile?.has(AppRole.almacenero) ?? false;
    final isVendedor = profile?.has(AppRole.vendedor) ?? false;
    final canSeeOrders = isSysadmin || isJefePlanta || isAlmacenero;

    final disputesValue = _countDisputesError
        ? '–'
        : (_countDisputes == null ? '…' : '$_countDisputes');

    final pendingValue = _pendingOrdersError
        ? '–'
        : (_pendingOrders == null ? '…' : '$_pendingOrders');

    if (profile != null && !_initialLoadScheduled) {
      _initialLoadScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _myStoreId = profile.storeId;

        if (isSysadmin) {
          _loadAdminWarehouseOptions().then((_) {
            if (mounted) _loadCountDisputes();
          });
          _loadStores();
        } else {
          _loadInventorySummary();

          Future.wait<void>([
            _loadMyWarehouse(),
            if (profile.storeId != null) _loadStores(),
          ]).then((_) {
            if (!mounted) return;
            _applyDefaultLocation();
            _loadPendingOrders();
            _loadCountDisputes();
          });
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
    final warehousesForOrganization = _adminWarehouseOptions
        .where((option) =>
    option['organization_id']?.toString() == _selectedOrganizationId &&
        option['warehouse_id'] != null)
        .toList();
    final storesForOrganization = _stores
        .where((store) => store.organizationId == _selectedOrganizationId)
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
        isVendedor: isVendedor,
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
              if (!isSysadmin) ...[
                _buildMyLocationSelector(),
                const SizedBox(height: 16),
              ],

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
                          _storeMode = false;
                          _selectedStoreId = null;
                        });
                        _loadInventorySummary();
                        _loadPendingOrders();
                        _loadCountDisputes();
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(
                          'location-$_selectedOrganizationId-'
                              '${_storeMode ? 'st:$_selectedStoreId' : 'wh:$_selectedWarehouseId'}'),
                      initialValue: _storeMode
                          ? 'st:$_selectedStoreId'
                          : (_selectedWarehouseId == null
                          ? 'all'
                          : 'wh:$_selectedWarehouseId'),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Almacén o tienda',
                        prefixIcon: Icon(
                          _storeMode
                              ? Icons.storefront_outlined
                              : Icons.warehouse_outlined,
                        ),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: 'all',
                          child: Text('Todos los almacenes'),
                        ),
                        ...warehousesForOrganization
                            .map((option) => DropdownMenuItem<String>(
                          value: 'wh:${option['warehouse_id']}',
                          child: Text(
                              'Almacén: ${option['warehouse_name'] ?? 'Almacén'}',
                              overflow: TextOverflow.ellipsis),
                        )),
                        ...storesForOrganization
                            .map((store) => DropdownMenuItem<String>(
                          value: 'st:${store.id}',
                          child: Text('Tienda: ${store.name}',
                              overflow: TextOverflow.ellipsis),
                        )),
                        if (storesForOrganization.isEmpty)
                          const DropdownMenuItem<String>(
                            enabled: false,
                            value: 'none',
                            child: Text('Sin tiendas en esta organización'),
                          ),
                      ],
                      onChanged: _onAdminLocationChanged,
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
                    onPressed: (_isLoadingSummary && !_storeMode)
                        ? null
                        : () {
                      if (_storeMode) {
                        _loadPendingRestocks();
                        _loadCountDisputes();
                      } else {
                        _loadInventorySummary();
                        _loadPendingOrders();
                        _loadStores();
                        _loadCountDisputes();
                      }
                    },
                  ),
                ],
              ),

              const SizedBox(height: 12),

              if (_storeMode)
                _buildRestocksSummary(canSeeOrders)
              else if (_isLoadingSummary)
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
                    LayoutBuilder(
                      builder: (context, constraints) {
                        const spacing = 12.0;
                        final cardWidth = (constraints.maxWidth - spacing) / 2;

                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            if (canSeeOrders)
                              SizedBox(
                                width: cardWidth,
                                child: _SummaryCard(
                                  icon: Icons.receipt_long_outlined,
                                  title: 'Órdenes pendientes',
                                  value: pendingValue,
                                  onTap: () => _openAndRefresh(const PurchaseOrdersScreen()),
                                ),
                              ),
                            SizedBox(
                              width: cardWidth,
                              child: _SummaryCard(
                                icon: Icons.warning_amber_rounded,
                                title: 'Alertas',
                                value: '$_totalStockAlerts',
                                onTap: _openInventory,
                              ),
                            ),
                            SizedBox(
                              width: cardWidth,
                              child: _SummaryCard(
                                icon: Icons.assignment_rounded, // or Icons.report_problem_outlined
                                title: 'Conteos manuales por revisar',
                                value: disputesValue,
                                onTap: _openCountDisputes,
                              ),
                            ),
                          ],
                        );
                      },
                    )
                  ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCountDisputes() async {
    final profile = context.read<AuthProvider>().profile;
    final isSysadmin = profile?.role == AppRole.sysadmin;
    final canApproveManualCount =
        (profile?.has(AppRole.sysadmin) ?? false) ||
            (profile?.has(AppRole.jefePlanta) ?? false);

    final organizationId = isSysadmin
        ? _selectedOrganizationId
        : (_myOrganizationId ?? profile?.organizationId);
    final warehouseId = isSysadmin ? _selectedWarehouseId : _myWarehouseId;

    if (organizationId == null || warehouseId == null) {
      final message = isSysadmin
          ? 'Selecciona un almacén para ver los conteos en disputa.'
          : (_isLoadingWarehouse
          ? 'Cargando tu almacén, intenta de nuevo en un momento.'
          : 'No tienes un almacén asignado.');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    await _openAndRefresh(
      CountDisputeScreen(
        organizationId: organizationId,
        warehouseId: warehouseId,
        canApproveManualCount: canApproveManualCount,
      ),
    );
  }

  int? _countDisputes;
  bool _countDisputesError = false;
  int _disputesRequestId = 0;

  Future<void> _loadCountDisputes() async {
    if (!mounted) return;

    final profile = context.read<AuthProvider>().profile;
    final isSysadmin = profile?.role == AppRole.sysadmin;

    final organizationId = isSysadmin
        ? _selectedOrganizationId
        : (_myOrganizationId ?? profile?.organizationId);
    final warehouseId = isSysadmin
        ? _selectedWarehouseId
        : _myWarehouseId;

    if (organizationId == null || warehouseId == null) {
      setState(() {
        _countDisputes = null;
        _countDisputesError = false;
      });
      return;
    }

    final requestId = ++_disputesRequestId;
    setState(() => _countDisputesError = false);

    try {
      final count = await _inventoryService.getCountDisputesResume(
        organizationId: organizationId,
        warehouseId: warehouseId,
      );
      if (!mounted || requestId != _disputesRequestId) return;
      setState(() => _countDisputes = count);
    } catch (_) {
      if (!mounted || requestId != _disputesRequestId) return;
      setState(() => _countDisputesError = true);
    }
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