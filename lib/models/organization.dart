enum OrganizationStatus {
  active,
  inactive,
  blocked,
}

class Organization {
  final String id;
  final String name;
  final OrganizationStatus status;

  const Organization({
    required this.id,
    required this.name,
    required this.status,
  });

  factory Organization.fromMap(Map<String, dynamic> map) {
    return Organization(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      status: _statusFromString(
        map['status'] as String? ?? 'active',
      ),
    );
  }

  static OrganizationStatus _statusFromString(String value) {
    switch (value) {
      case 'inactive':
        return OrganizationStatus.inactive;
      case 'blocked':
        return OrganizationStatus.blocked;
      case 'active':
      default:
        return OrganizationStatus.active;
    }
  }
}