import 'package:supabase_flutter/supabase_flutter.dart';

class AdminService {
  final SupabaseClient _client;

  AdminService(this._client);

  Future<void> createCorporateUser({
    required String email,
    required String password,
    required String fullName,
    required String organizationName,
    required String role,
  }) async {
    final session = _client.auth.currentSession;

    if (session == null) {
      throw Exception(
        'No hay una sesión activa. Inicia sesión nuevamente.',
      );
    }

    await _client.functions.invoke(
      'create-corporate-user',
      headers: {
        'Authorization': 'Bearer ${session.accessToken}',
      },
      body: {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'organization_name': organizationName.trim(),
        'role': role,
      },
    );
  }

  Future<void> updateOrganizationStatus({
    required String organizationId,
    required String status,
  }) async {
    final session = _client.auth.currentSession;

    if (session == null) {
      throw Exception(
        'No hay una sesión activa. Inicia sesión nuevamente.',
      );
    }

    await _client.functions.invoke(
      'block-organization',
      headers: {
        'Authorization': 'Bearer ${session.accessToken}',
      },
      body: {
        'organization_id': organizationId,
        'status': status,
      },
    );
  }
}