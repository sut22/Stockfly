import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/shelf_models.dart';
import '../../providers/users_provider.dart';
import '../../services/admin_service.dart';
import '../../services/store_service.dart';
import '../../services/warehouse_assignment_service.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Store> _stores = [];
  List<Map<String, dynamic>> _warehouses = [];

  /// userId -> warehouseId asignado.
  Map<String, String> _userWarehouse = {};

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<UsersProvider>().loadProfiles();
      _loadStores();
      _loadWarehouses();
    });
  }

  Future<void> _loadStores() async {
    try {
      final stores =
      await StoreService(Supabase.instance.client).listStores();
      if (!mounted) return;
      setState(() => _stores = stores);
    } catch (_) {
      // Solo se usa para asignar/mostrar tiendas; no es crítico.
    }
  }

  String? _storeName(String? storeId) {
    if (storeId == null) return null;

    for (final s in _stores) {
      if (s.id == storeId) return s.name;
    }

    return null;
  }

  Future<void> _loadWarehouses() async {
    try {
      final client = Supabase.instance.client;
      final warehouses = await StoreService(client).listWarehouses();
      final assignments =
      await WarehouseAssignmentService(client).listAssignments();

      if (!mounted) return;

      setState(() {
        _warehouses = warehouses;
        _userWarehouse = assignments;
      });
    } catch (_) {
      // Solo se usa para asignar/mostrar almacenes; no es crítico.
    }
  }

  String? _warehouseName(String userId) {
    final id = _userWarehouse[userId];
    if (id == null) return null;

    for (final w in _warehouses) {
      if (w['id'].toString() == id) return w['name'].toString();
    }

    return null;
  }

  static bool _usesStore(AppRole role) =>
      role == AppRole.jefePlanta || role == AppRole.almacenero;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UsersProvider>();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Gestión de usuarios',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: () => _showCreateUserDialog(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Crear usuario'),
      ),
      body: provider.isLoading
          ? const Center(
        child: CircularProgressIndicator(),
      )
          : provider.error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            provider.error!,
            textAlign: TextAlign.center,
          ),
        ),
      )
          : provider.profiles.isEmpty
          ? const Center(
        child: Text(
          'No hay usuarios registrados.',
        ),
      )
          : RefreshIndicator(
        onRefresh: provider.loadProfiles,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            16,
            16,
            16,
            90,
          ),
          itemCount: provider.profiles.length,
          itemBuilder: (context, index) {
            final profile = provider.profiles[index];

            return _UserCard(
              profile: profile,
              storeName: _storeName(profile.storeId),
              warehouseName: _warehouseName(profile.id),
              onEdit: () => _showEditDialog(
                context,
                profile,
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showCreateUserDialog(BuildContext context) async {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final organizationController = TextEditingController();

    var selectedRole = AppRole.jefePlanta;
    bool isCreating = false;
    bool obscurePassword = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isCreating,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Crear usuario corporativo',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      enabled: !isCreating,
                      decoration: const InputDecoration(
                        labelText: 'Nombre completo',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: emailController,
                      enabled: !isCreating,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Correo corporativo',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: passwordController,
                      enabled: !isCreating,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Contraseña inicial',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setDialogState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: organizationController,
                      enabled: !isCreating,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la organización',
                        prefixIcon: Icon(Icons.business_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<AppRole>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Rol',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      items: AppRole.values
                          .where(
                            (role) => role != AppRole.sysadmin,
                      )
                          .map(
                            (role) => DropdownMenuItem(
                          value: role,
                          child: Text(_roleLabel(role)),
                        ),
                      )
                          .toList(),
                      onChanged: isCreating
                          ? null
                          : (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedRole = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isCreating
                      ? null
                      : () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: isCreating
                      ? null
                      : () async {
                    final name = nameController.text.trim();
                    final email = emailController.text.trim();
                    final password =
                    passwordController.text.trim();
                    final organization =
                    organizationController.text.trim();

                    if (name.isEmpty ||
                        email.isEmpty ||
                        password.isEmpty ||
                        organization.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Completa todos los campos.',
                          ),
                        ),
                      );
                      return;
                    }

                    if (password.length < 6) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'La contraseña debe tener al menos 6 caracteres.',
                          ),
                        ),
                      );
                      return;
                    }

                    setDialogState(() {
                      isCreating = true;
                    });

                    try {
                      await context
                          .read<AdminService>()
                          .createCorporateUser(
                        email: email,
                        password: password,
                        fullName: name,
                        organizationName: organization,
                        role: _roleValue(selectedRole),
                      );

                      if (!context.mounted) return;

                      Navigator.pop(dialogContext);

                      await context
                          .read<UsersProvider>()
                          .loadProfiles();

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Usuario creado correctamente.',
                          ),
                        ),
                      );
                    } catch (e) {
                      setDialogState(() {
                        isCreating = false;
                      });

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'No se pudo crear el usuario: $e',
                          ),
                        ),
                      );
                    }
                  },
                  child: isCreating
                      ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Text('Crear'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    organizationController.dispose();
  }

  Future<void> _showEditDialog(
      BuildContext context,
      AppProfile profile,
      ) async {
    final usersProvider = context.read<UsersProvider>();
    final nameController = TextEditingController(
      text: profile.fullName,
    );

    var selectedRole = profile.role;
    var selectedStatus = profile.status;

    // Tiendas de la organización del usuario (la RLS ya limita la lista).
    final orgStores = _stores
        .where((s) =>
    profile.organizationId == null ||
        s.organizationId == profile.organizationId)
        .toList();

    String? selectedStoreId =
    orgStores.any((s) => s.id == profile.storeId) ? profile.storeId : null;

    // Almacenes de la organización del usuario.
    final orgWarehouses = _warehouses
        .where((w) =>
    profile.organizationId == null ||
        w['organization_id']?.toString() == profile.organizationId)
        .toList();

    final originalWarehouseId = _userWarehouse[profile.id];

    String? selectedWarehouseId =
    orgWarehouses.any((w) => w['id'].toString() == originalWarehouseId)
        ? originalWarehouseId
        : null;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Editar usuario'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre completo',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<AppRole>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Rol',
                      ),
                      items: AppRole.values
                          .where(
                            (role) => role != AppRole.sysadmin,
                      )
                          .map(
                            (role) => DropdownMenuItem(
                          value: role,
                          child: Text(_roleLabel(role)),
                        ),
                      )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedRole = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<AccountStatus>(
                      initialValue: selectedStatus,
                      decoration: const InputDecoration(
                        labelText: 'Estado',
                      ),
                      items: AccountStatus.values
                          .map(
                            (status) => DropdownMenuItem(
                          value: status,
                          child: Text(_statusLabel(status)),
                        ),
                      )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedStatus = value;
                          });
                        }
                      },
                    ),
                    if (_usesStore(selectedRole)) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String?>(
                        initialValue: selectedStoreId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Tienda asignada',
                          prefixIcon: Icon(Icons.storefront_outlined),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Sin tienda'),
                          ),
                          for (final store in orgStores)
                            DropdownMenuItem<String?>(
                              value: store.id,
                              child: Text(store.name,
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (value) {
                          setDialogState(() {
                            selectedStoreId = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String?>(
                        initialValue: selectedWarehouseId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Almacén asignado',
                          prefixIcon: Icon(Icons.warehouse_outlined),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Sin almacén'),
                          ),
                          for (final w in orgWarehouses)
                            DropdownMenuItem<String?>(
                              value: w['id'].toString(),
                              child: Text(w['name'].toString(),
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (value) {
                          setDialogState(() {
                            selectedWarehouseId = value;
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final usesStore = _usesStore(selectedRole);

                    try {
                      await context.read<UsersProvider>().updateProfile(
                        profile.id,
                        fullName: nameController.text.trim(),
                        role: selectedRole,
                        status: selectedStatus,
                        storeId: usesStore ? selectedStoreId : null,
                        clearStore: !usesStore || selectedStoreId == null,
                      );

                      // Almacén: se guarda aparte (tabla user_warehouses).
                      final newWarehouseId =
                      usesStore ? selectedWarehouseId : null;

                      if (newWarehouseId != originalWarehouseId) {
                        try {
                          await WarehouseAssignmentService(
                            Supabase.instance.client,
                          ).setWarehouse(
                            userId: profile.id,
                            warehouseId: newWarehouseId,
                          );
                          await _loadWarehouses();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Datos guardados, pero no se pudo asignar '
                                      'el almacén: $e',
                                ),
                                backgroundColor: AppTheme.red,
                              ),
                            );
                          }
                        }
                      }

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, true);
                      }
                    } catch (e) {
                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('No se pudo guardar: $e'),
                          backgroundColor: AppTheme.red,
                        ),
                      );
                    }
                  },
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();

    if (result == true) {
      await usersProvider.loadProfiles();
    }
  }

  static String _roleValue(AppRole role) {
    switch (role) {
      case AppRole.sysadmin:
        return 'sysadmin';
      case AppRole.jefePlanta:
        return 'jefe_planta';
      case AppRole.mercaderista:
        return 'mercaderista';
      case AppRole.almacenero:
        return 'almacenero';
    }
  }

  static String _roleLabel(AppRole role) {
    switch (role) {
      case AppRole.sysadmin:
        return 'Sysadmin';
      case AppRole.jefePlanta:
        return 'Jefe de planta';
      case AppRole.mercaderista:
        return 'Mercaderista';
      case AppRole.almacenero:
        return 'Almacenero';
    }
  }

  static String _statusLabel(AccountStatus status) {
    switch (status) {
      case AccountStatus.active:
        return 'Activo';
      case AccountStatus.inactive:
        return 'Inactivo';
      case AccountStatus.blocked:
        return 'Bloqueado';
    }
  }
}

class _UserCard extends StatelessWidget {
  final AppProfile profile;
  final String? storeName;
  final String? warehouseName;
  final VoidCallback onEdit;

  const _UserCard({
    required this.profile,
    required this.onEdit,
    this.storeName,
    this.warehouseName,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(profile.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        leading: CircleAvatar(
          backgroundColor: AppTheme.navy,
          child: Text(
            profile.fullName.isNotEmpty
                ? profile.fullName[0].toUpperCase()
                : '?',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          profile.fullName.isEmpty
              ? 'Sin nombre'
              : profile.fullName,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(profile.email),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _roleLabel(profile.role),
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Text(' • '),
                Text(
                  _statusLabel(profile.status),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (storeName != null) ...[
              const SizedBox(height: 4),
              Text(
                'Tienda: $storeName',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
            if (warehouseName != null) ...[
              const SizedBox(height: 2),
              Text(
                'Almacén: $warehouseName',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: onEdit,
          tooltip: 'Editar usuario',
        ),
      ),
    );
  }

  static Color _statusColor(AccountStatus status) {
    switch (status) {
      case AccountStatus.active:
        return AppTheme.green;
      case AccountStatus.inactive:
        return Colors.orange;
      case AccountStatus.blocked:
        return AppTheme.red;
    }
  }

  static String _roleLabel(AppRole role) {
    switch (role) {
      case AppRole.sysadmin:
        return 'Sysadmin';
      case AppRole.jefePlanta:
        return 'Jefe de planta';
      case AppRole.mercaderista:
        return 'Mercaderista';
      case AppRole.almacenero:
        return 'Almacenero';
    }
  }

  static String _statusLabel(AccountStatus status) {
    switch (status) {
      case AccountStatus.active:
        return 'Activo';
      case AccountStatus.inactive:
        return 'Inactivo';
      case AccountStatus.blocked:
        return 'Bloqueado';
    }
  }
}