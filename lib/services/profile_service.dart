import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_profile.dart';

class ProfileService {
  final SupabaseClient _client;

  ProfileService(this._client);

  Future<AppProfile?> getCurrentProfile() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      return null;
    }

    final data = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (data == null) {
      return null;
    }

    final roles = await _rolesOf(user.id);

    return AppProfile.fromMap(data, roles: roles);
  }

  Future<List<AppProfile>> listProfiles() async {
    final data = await _client
        .from('profiles')
        .select()
        .order('full_name');

    final byUser = await _allRoles();

    return data
        .map<AppProfile>(
          (item) => AppProfile.fromMap(
        item,
        roles: byUser[item['id'] as String] ?? const {},
      ),
    )
        .toList();
  }

  /// Tags de un usuario. Si user_roles todavía no existe o falla la lectura,
  /// se continúa solo con el rol primario (no bloquea el inicio de sesión).
  Future<Set<AppRole>> _rolesOf(String userId) async {
    try {
      final rows =
      await _client.from('user_roles').select('role').eq('user_id', userId);

      return _parse(rows);
    } catch (_) {
      return const {};
    }
  }

  Future<Map<String, Set<AppRole>>> _allRoles() async {
    try {
      final rows = await _client.from('user_roles').select('user_id, role');

      final result = <String, Set<AppRole>>{};

      for (final row in rows) {
        final role = appRoleFromString(row['role']?.toString());
        if (role == null) continue;

        result.putIfAbsent(row['user_id'] as String, () => <AppRole>{}).add(role);
      }

      return result;
    } catch (_) {
      return const {};
    }
  }

  Set<AppRole> _parse(List<dynamic> rows) {
    final out = <AppRole>{};

    for (final row in rows) {
      final role = appRoleFromString(row['role']?.toString());
      if (role != null) out.add(role);
    }

    return out;
  }

  /// Reemplaza todos los tags del usuario (sysadmin y jefe de planta).
  Future<void> setRoles({
    required String userId,
    required Set<AppRole> roles,
  }) async {
    await _client.rpc(
      'set_user_roles',
      params: {
        'p_user_id': userId,
        'p_roles': roles.map((r) => r.value).toList(),
      },
    );
  }

  Future<void> updateProfile({
    required String id,
    String? fullName,
    AppRole? role,
    AccountStatus? status,
    String? storeId,
    bool clearStore = false,
  }) async {
    final updates = <String, dynamic>{};

    if (fullName != null) {
      updates['full_name'] = fullName.trim();
    }

    if (role != null) {
      updates['role'] = role.value;
    }

    if (status != null) {
      updates['status'] = status.value;
    }

    // clearStore = true deja al usuario sin tienda asignada.
    if (clearStore) {
      updates['store_id'] = null;
    } else if (storeId != null) {
      updates['store_id'] = storeId;
    }

    if (updates.isEmpty) {
      return;
    }

    final updated = await _client
        .from('profiles')
        .update(updates)
        .eq('id', id)
        .select('id');

    // Si la RLS bloquea el UPDATE no hay error, solo 0 filas.
    if (updated.isEmpty) {
      throw Exception('No se pudo actualizar (permisos).');
    }
  }
}