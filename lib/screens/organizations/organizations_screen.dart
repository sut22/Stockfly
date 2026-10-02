import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/organization.dart';
import '../../services/admin_service.dart';
import '../../services/organization_service.dart';

class OrganizationsScreen extends StatefulWidget {
  const OrganizationsScreen({super.key});

  @override
  State<OrganizationsScreen> createState() =>
      _OrganizationsScreenState();
}

class _OrganizationsScreenState extends State<OrganizationsScreen> {
  late Future<List<Organization>> _organizationsFuture;

  @override
  void initState() {
    super.initState();

    _organizationsFuture =
        context.read<OrganizationService>().listOrganizations();
  }

  void _reloadOrganizations() {
    setState(() {
      _organizationsFuture =
          context.read<OrganizationService>().listOrganizations();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Organizaciones',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<Organization>>(
        future: _organizationsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudieron cargar las organizaciones.\n\n'
                      '${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final organizations = snapshot.data ?? [];

          if (organizations.isEmpty) {
            return const Center(
              child: Text(
                'No hay organizaciones registradas.',
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              _reloadOrganizations();
              await _organizationsFuture;
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: organizations.length,
              itemBuilder: (context, index) {
                final organization = organizations[index];

                return _OrganizationCard(
                  organization: organization,
                  onTap: () => _showStatusDialog(
                    context,
                    organization,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _showStatusDialog(
      BuildContext context,
      Organization organization,
      ) async {
    OrganizationStatus selectedStatus =
        organization.status;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                organization.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: DropdownButtonFormField<OrganizationStatus>(
                initialValue: selectedStatus,
                decoration: const InputDecoration(
                  labelText: 'Estado',
                ),
                items: OrganizationStatus.values
                    .map(
                      (status) => DropdownMenuItem(
                    value: status,
                    child: Text(
                      _statusLabel(status),
                    ),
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
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await context
                          .read<AdminService>()
                          .updateOrganizationStatus(
                        organizationId:
                        organization.id,
                        status:
                        _statusValue(selectedStatus),
                      );

                      if (!dialogContext.mounted) {
                        return;
                      }

                      Navigator.pop(dialogContext);

                      _reloadOrganizations();

                      if (!mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Estado actualizado correctamente.',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!dialogContext.mounted) {
                        return;
                      }

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'No se pudo actualizar el estado: $e',
                          ),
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
  }

  static String _statusValue(
      OrganizationStatus status,
      ) {
    switch (status) {
      case OrganizationStatus.active:
        return 'active';
      case OrganizationStatus.inactive:
        return 'inactive';
      case OrganizationStatus.blocked:
        return 'blocked';
    }
  }

  static String _statusLabel(
      OrganizationStatus status,
      ) {
    switch (status) {
      case OrganizationStatus.active:
        return 'Activa';
      case OrganizationStatus.inactive:
        return 'Inactiva';
      case OrganizationStatus.blocked:
        return 'Bloqueada';
    }
  }
}

class _OrganizationCard extends StatelessWidget {
  final Organization organization;
  final VoidCallback onTap;

  const _OrganizationCard({
    required this.organization,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(
      organization.status,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        leading: CircleAvatar(
          backgroundColor: AppTheme.navy,
          child: const Icon(
            Icons.business_outlined,
            color: Colors.white,
          ),
        ),
        title: Text(
          organization.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _statusLabel(organization.status),
            style: TextStyle(
              color: statusColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right,
        ),
        onTap: onTap,
      ),
    );
  }

  static String _statusLabel(
      OrganizationStatus status,
      ) {
    switch (status) {
      case OrganizationStatus.active:
        return 'Activa';
      case OrganizationStatus.inactive:
        return 'Inactiva';
      case OrganizationStatus.blocked:
        return 'Bloqueada';
    }
  }

  static Color _statusColor(
      OrganizationStatus status,
      ) {
    switch (status) {
      case OrganizationStatus.active:
        return AppTheme.green;
      case OrganizationStatus.inactive:
        return Colors.orange;
      case OrganizationStatus.blocked:
        return AppTheme.red;
    }
  }
}