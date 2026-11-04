import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/business_partner.dart';
import '../../models/organization.dart';
import '../../providers/auth_provider.dart';
import '../../services/business_partner_service.dart';
import '../../services/organization_service.dart';
import 'supplier_catalog_screen.dart';

/// Sin [partner]: registro nuevo.
/// Con [partner]: muestra el detalle (solo lectura) y permite editarlo.
/// Devuelve true con Navigator.pop si se guardó algo.
class PartnerFormScreen extends StatefulWidget {
  final PartnerType type;
  final BusinessPartner? partner;

  const PartnerFormScreen({super.key, required this.type, this.partner});

  @override
  State<PartnerFormScreen> createState() => _PartnerFormScreenState();
}

class _PartnerFormScreenState extends State<PartnerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _rucController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  late final BusinessPartnerService _service;
  late final bool _isSysadmin;
  late final bool _canManage;

  String? _organizationId;
  List<Organization> _organizations = [];

  bool get _isNew => widget.partner == null;
  late bool _editing = _isNew;
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    _service = BusinessPartnerService(Supabase.instance.client, widget.type);

    final profile = context.read<AuthProvider>().profile;
    _isSysadmin = profile?.role == AppRole.sysadmin;
    _canManage =
        profile?.role == AppRole.sysadmin || profile?.role == AppRole.jefePlanta;
    _organizationId = widget.partner?.organizationId ?? profile?.organizationId;

    _fillFromPartner();

    if (_isSysadmin && _isNew) _loadOrganizations();
  }

  @override
  void dispose() {
    _rucController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _fillFromPartner() {
    final p = widget.partner;
    if (p == null) return;

    _rucController.text = p.ruc;
    _nameController.text = p.name;
    _emailController.text = p.email;
    _phoneController.text = p.phone;
  }

  Future<void> _loadOrganizations() async {
    try {
      final all = await context.read<OrganizationService>().listOrganizations();
      if (!mounted) return;

      final active =
      all.where((o) => o.status == OrganizationStatus.active).toList();

      setState(() {
        _organizations = active;
        if (active.isNotEmpty &&
            !active.any((o) => o.id == _organizationId)) {
          _organizationId = active.first.id;
        }
      });
    } catch (e) {
      _showMessage('No se pudieron cargar las organizaciones: $e');
    }
  }

  void _showMessage(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  void _cancelEdit() {
    setState(() {
      _fillFromPartner();
      _editing = false;
    });
    _formKey.currentState?.reset();
  }

  /// Diálogo de confirmación antes de guardar.
  Future<bool> _confirmSave() async {
    final action = _isNew ? 'registrar' : 'guardar los cambios de';

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('¿Confirmar ${_isNew ? 'registro' : 'cambios'}?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Vas a $action este ${widget.type.singular}:'),
              const SizedBox(height: 12),
              _summaryLine('RUC', _rucController.text.trim()),
              _summaryLine('Razón social', _nameController.text.trim()),
              _summaryLine('Correo', _emailController.text.trim()),
              _summaryLine('Teléfono', _phoneController.text.trim()),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Revisar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    return ok == true;
  }

  Widget _summaryLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: value.isEmpty ? '—' : value),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final organizationId = _organizationId;

    if (_isNew && organizationId == null) {
      _showMessage('Selecciona una organización.');
      return;
    }

    if (!await _confirmSave() || !mounted) return;

    setState(() => _saving = true);

    try {
      if (_isNew) {
        await _service.create(
          organizationId: organizationId!,
          ruc: _rucController.text,
          name: _nameController.text,
          email: _emailController.text,
          phone: _phoneController.text,
        );
      } else {
        await _service.update(
          id: widget.partner!.id,
          ruc: _rucController.text,
          name: _nameController.text,
          email: _emailController.text,
          phone: _phoneController.text,
        );
      }

      if (!mounted) return;

      _showMessage(
        _isNew
            ? '${_capitalize(widget.type.singular)} registrado correctamente.'
            : 'Cambios guardados correctamente.',
        color: AppTheme.green,
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);

      if (BusinessPartnerService.isUniqueViolation(e)) {
        _showMessage(
          'Ya existe un ${widget.type.singular} con ese RUC en la organización.',
          color: AppTheme.red,
        );
      } else {
        _showMessage('No se pudo guardar: $e', color: AppTheme.red);
      }
    }
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final fieldsEnabled = _editing && !_saving;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text(
          _isNew
              ? 'Nuevo ${widget.type.singular}'
              : (_editing
              ? 'Editar ${widget.type.singular}'
              : _capitalize(widget.type.singular)),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          if (!_isNew && !_editing && _canManage)
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => setState(() => _editing = true),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isSysadmin && _isNew) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _organizationId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Organización',
                      prefixIcon: Icon(Icons.business_outlined),
                    ),
                    items: _organizations
                        .map((o) => DropdownMenuItem<String>(
                      value: o.id,
                      child: Text(o.name, overflow: TextOverflow.ellipsis),
                    ))
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _organizationId = value),
                    validator: (v) =>
                    v == null ? 'Selecciona una organización' : null,
                  ),
                  const SizedBox(height: 16),
                ],

                // RUC
                TextFormField(
                  controller: _rucController,
                  enabled: fieldsEnabled,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'RUC',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return 'Ingresa el RUC';
                    if (v.length != 11) return 'El RUC debe tener 11 dígitos';
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // RAZÓN SOCIAL
                TextFormField(
                  controller: _nameController,
                  enabled: fieldsEnabled,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Razón social',
                    prefixIcon: Icon(Icons.business_center_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa la razón social';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // CORREO
                TextFormField(
                  controller: _emailController,
                  enabled: fieldsEnabled,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Correo de contacto (opcional)',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return null;
                    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);
                    return ok ? null : 'Ingresa un correo válido';
                  },
                ),

                const SizedBox(height: 16),

                // TELÉFONO
                TextFormField(
                  controller: _phoneController,
                  enabled: fieldsEnabled,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Teléfono (opcional)',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return null;
                    final digits = v.replaceAll(RegExp(r'\D'), '');
                    return digits.length >= 6
                        ? null
                        : 'Ingresa un teléfono válido';
                  },
                ),

                const SizedBox(height: 28),

                // CATÁLOGO DE PRODUCTOS (solo proveedores ya registrados)
                if (!_isNew &&
                    !_editing &&
                    widget.type == PartnerType.supplier) ...[
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SupplierCatalogScreen(
                              supplier: widget.partner!,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.navy,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text(
                        'Catálogo de productos',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],

                if (_editing)
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : Text(
                        _isNew ? 'Registrar' : 'Guardar cambios',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                if (_editing && !_isNew) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: _saving ? null : _cancelEdit,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancelar edición'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}