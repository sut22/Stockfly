enum AppRole {
  sysadmin,
  jefePlanta,
  mercaderista,
  almacenero,
  vendedor,
}

/// Jerarquía: el primer rol de la lista es el rol "primario" del usuario
/// (el que se guarda en profiles.role).
const List<AppRole> kAppRolePriority = [
  AppRole.sysadmin,
  AppRole.jefePlanta,
  AppRole.almacenero,
  AppRole.vendedor,
  AppRole.mercaderista,
];

extension AppRoleExtension on AppRole {
  String get value {
    switch (this) {
      case AppRole.sysadmin:
        return 'sysadmin';
      case AppRole.jefePlanta:
        return 'jefe_planta';
      case AppRole.mercaderista:
        return 'mercaderista';
      case AppRole.almacenero:
        return 'almacenero';
      case AppRole.vendedor:
        return 'vendedor';
    }
  }

  String get label {
    switch (this) {
      case AppRole.sysadmin:
        return 'Sysadmin';
      case AppRole.jefePlanta:
        return 'Jefe de planta';
      case AppRole.mercaderista:
        return 'Mercaderista';
      case AppRole.almacenero:
        return 'Almacenero';
      case AppRole.vendedor:
        return 'Vendedor';
    }
  }
}

AppRole? appRoleFromString(String? value) {
  for (final role in AppRole.values) {
    if (role.value == value) return role;
  }
  return null;
}

enum AccountStatus {
  active,
  inactive,
  blocked,
}

extension AccountStatusExtension on AccountStatus {
  String get value {
    switch (this) {
      case AccountStatus.active:
        return 'active';
      case AccountStatus.inactive:
        return 'inactive';
      case AccountStatus.blocked:
        return 'blocked';
    }
  }

  String get label {
    switch (this) {
      case AccountStatus.active:
        return 'Activo';
      case AccountStatus.inactive:
        return 'Inactivo';
      case AccountStatus.blocked:
        return 'Bloqueado';
    }
  }
}

class AppProfile {
  final String id;
  final String? organizationId;
  final String fullName;
  final String email;

  /// Rol primario (el de mayor jerarquía). Se mantiene por compatibilidad.
  final AppRole role;

  /// Tags adicionales leídos de user_roles.
  final Set<AppRole> roles;

  final AccountStatus status;

  /// Tienda asignada (jefe de planta / almacenero / vendedor). null = sin tienda.
  final String? storeId;

  const AppProfile({
    required this.id,
    required this.organizationId,
    required this.fullName,
    required this.email,
    required this.role,
    required this.status,
    this.roles = const {},
    this.storeId,
  });

  /// Todos los roles del usuario, ordenados por jerarquía.
  List<AppRole> get sortedRoles {
    final all = <AppRole>{role, ...roles};
    return kAppRolePriority.where(all.contains).toList();
  }

  Set<AppRole> get allRoles => sortedRoles.toSet();

  /// Usar esto en lugar de `profile.role == AppRole.x`.
  bool has(AppRole r) => role == r || roles.contains(r);

  factory AppProfile.fromMap(
      Map<String, dynamic> map, {
        Set<AppRole> roles = const {},
      }) {
    return AppProfile(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String?,
      fullName: map['full_name'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: appRoleFromString(map['role'] as String?) ?? AppRole.mercaderista,
      roles: roles,
      status: AccountStatus.values.firstWhere(
            (status) => status.value == map['status'],
        orElse: () => AccountStatus.active,
      ),
      storeId: map['store_id'] as String?,
    );
  }
}