import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/business_partner.dart';
import '../../providers/auth_provider.dart';
import '../../services/business_partner_service.dart';
import 'partner_form_screen.dart';

/// Listado de proveedores o clientes según [type].
class PartnersScreen extends StatefulWidget {
  final PartnerType type;

  const PartnersScreen({super.key, required this.type});

  @override
  State<PartnersScreen> createState() => _PartnersScreenState();
}

class _PartnersScreenState extends State<PartnersScreen> {
  late final BusinessPartnerService _service;
  late Future<List<BusinessPartner>> _future;

  final _searchController = TextEditingController();
  String _query = '';

  IconData get _icon => widget.type == PartnerType.supplier
      ? Icons.local_shipping_outlined
      : Icons.storefront_outlined;

  @override
  void initState() {
    super.initState();
    _service = BusinessPartnerService(Supabase.instance.client, widget.type);
    _future = _service.list();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _service.list();
    });
  }

  Future<void> _open([BusinessPartner? partner]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PartnerFormScreen(
          type: widget.type,
          partner: partner,
        ),
      ),
    );

    if (changed == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider>().profile?.role;
    final canManage = role == AppRole.sysadmin || role == AppRole.jefePlanta;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text(
          widget.type.pluralTitle,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: Text('Nuevo ${widget.type.singular}'),
      )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Buscar por razón social, RUC o correo',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<BusinessPartner>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline,
                              size: 48, color: Colors.red),
                          const SizedBox(height: 12),
                          Text(
                            'No se pudieron cargar los ${widget.type.plural}.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text('${snapshot.error}',
                              textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _reload,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final q = _query.trim().toLowerCase();

                final items = (snapshot.data ?? []).where((p) {
                  return q.isEmpty ||
                      p.name.toLowerCase().contains(q) ||
                      p.ruc.contains(q) ||
                      p.email.toLowerCase().contains(q);
                }).toList();

                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _future;
                  },
                  child: items.isEmpty
                      ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 120),
                      Icon(_icon, size: 64, color: AppTheme.navy),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          q.isEmpty
                              ? 'Todavía no hay ${widget.type.plural}.'
                              : 'Sin resultados.',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      if (q.isEmpty && canManage) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: Text(
                            'Usa el botón "Nuevo ${widget.type.singular}" '
                                'para registrar el primero.',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ],
                  )
                      : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      return _PartnerCard(
                        partner: items[index],
                        icon: _icon,
                        onTap: () => _open(items[index]),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PartnerCard extends StatelessWidget {
  final BusinessPartner partner;
  final IconData icon;
  final VoidCallback onTap;

  const _PartnerCard({
    required this.partner,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppTheme.navy.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppTheme.navy),
        ),
        title: Text(
          partner.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.navy,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('RUC: ${partner.ruc.isEmpty ? '—' : partner.ruc}'),
              if (partner.phone.isNotEmpty) Text('Tel: ${partner.phone}'),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}