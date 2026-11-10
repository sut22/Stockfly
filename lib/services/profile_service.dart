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

    return AppProfile.fromMap(data);
  }

  Future<List<AppProfile>> listProfiles() async {
    final data = await _client
        .from('profiles')
        .select()
        .order('full_name');

    return data
        .map<AppProfile>(
          (item) => AppProfile.fromMap(item),
    )
        .toList();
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