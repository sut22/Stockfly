enum AppRole {
  sysadmin,
  jefePlanta,
  mercaderista,
  almacenero,
}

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
    }
  }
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
  final AppRole role;
  final AccountStatus status;

  /// Tienda asignada (jefe de planta / almacenero). null = sin tienda.
  final String? storeId;

  const AppProfile({
    required this.id,
    required this.organizationId,
    required this.fullName,
    required this.email,
    required this.role,
    required this.status,
    this.storeId,
  });

  factory AppProfile.fromMap(Map<String, dynamic> map) {
    return AppProfile(
      id: map['id'] as String,
      organizationId: map['organization_id'] as String?,
      fullName: map['full_name'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: AppRole.values.firstWhere(
            (role) => role.value == map['role'],
        orElse: () => AppRole.mercaderista,
      ),
      status: AccountStatus.values.firstWhere(
            (status) => status.value == map['status'],
        orElse: () => AccountStatus.active,
      ),
      storeId: map['store_id'] as String?,
    );
  }
}