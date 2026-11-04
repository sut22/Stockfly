import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/business_partner.dart';

class BusinessPartnerService {
  final SupabaseClient _client;
  final PartnerType type;

  BusinessPartnerService(this._client, this.type);

  Future<List<BusinessPartner>> list() async {
    final data = await _client
        .from(type.table)
        .select()
        .eq('is_active', true)
        .order('name');

    return data
        .map<BusinessPartner>((item) => BusinessPartner.fromMap(item))
        .toList();
  }

  Future<void> create({
    required String organizationId,
    required String ruc,
    required String name,
    String? email,
    String? phone,
  }) async {
    await _client.from(type.table).insert({
      'organization_id': organizationId,
      'ruc': ruc.trim(),
      'name': name.trim(),
      'contact_email': _nullIfEmpty(email),
      'phone': _nullIfEmpty(phone),
      'is_active': true,
    });
  }

  Future<void> update({
    required String id,
    required String ruc,
    required String name,
    String? email,
    String? phone,
  }) async {
    final updated = await _client
        .from(type.table)
        .update({
      'ruc': ruc.trim(),
      'name': name.trim(),
      'contact_email': _nullIfEmpty(email),
      'phone': _nullIfEmpty(phone),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    })
        .eq('id', id)
        .select('id');

    // Si la RLS bloquea el UPDATE no hay error, solo 0 filas.
    if (updated.isEmpty) {
      throw Exception('No se pudo actualizar (permisos).');
    }
  }

  static String? _nullIfEmpty(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  /// 23505 = unique_violation
  static bool isUniqueViolation(Object error) {
    return error is PostgrestException && error.code == '23505';
  }
}