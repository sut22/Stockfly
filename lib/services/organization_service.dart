import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/organization.dart';

class OrganizationService {
  final SupabaseClient _client;

  OrganizationService(this._client);

  Future<List<Organization>> listOrganizations() async {
    final data = await _client
        .from('organizations')
        .select('id, name, status')
        .order('name');

    return data
        .map<Organization>(
          (item) => Organization.fromMap(item),
    )
        .toList();
  }
}