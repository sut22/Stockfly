import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/organization.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import '../../services/organization_service.dart';
import '../../services/product_service.dart';

class CustomFieldsScreen extends StatefulWidget {
  const CustomFieldsScreen({super.key});

  @override
  State<CustomFieldsScreen> createState() => _CustomFieldsScreenState();
}

class _CustomFieldsScreenState extends State<CustomFieldsScreen> {
  late final bool _isSysadmin;
  String? _myOrganizationId;
  List<Organization> _organizations = [];

  @override
  void initState() {
    super.initState();

    final profile = context.read<AuthProvider>().profile;
    _isSysadmin = profile?.role == AppRole.sysadmin;
    _myOrganizationId = profile?.organizationId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProductsProvider>().loadFieldDefinitions();
      if (_isSysadmin) _loadOrganizations();
    });
  }

  Future<void> _loadOrganizations() async {
    try {
      final orgs =
      await context.read<OrganizationService>().listOrganizations();
      if (!mounted) return;
      setState(() => _organizations = orgs);
    } catch (_) {
      // Solo se usa para mostrar nombres; no es crítico.
    }
  }

  String _organizationName(String organizationId) {
    for (final org in _organizations) {
      if (org.id == organizationId) return org.name;
    }
    return 'Organización';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _friendlyError(
      Object e, {
        required String duplicateMessage,
        required String fallback,
      }) {
    if (ProductService.isUniqueViolation(e)) return duplicateMessage;
    return '$fallback: $e';
  }

  // ACCIONES

  Future<void> _createField() async {
    final result = await showDialog<_FieldFormResult>(
      context: context,
      builder: (_) => _FieldDialog(
        isSysadmin: _isSysadmin,
        organizations: _organizations
            .where((o) => o.status == OrganizationStatus.active)
            .toList(),
        initialOrganizationId: _myOrganizationId,
      ),
    );

    if (result == null || !mounted) return;

    final organizationId = result.organizationId;

    if (organizationId == null) {
      _showMessage('Selecciona una organización.');
      return;
    }

    try {
      await context.read<ProductsProvider>().createFieldDefinition(
        organizationId: organizationId,
        label: result.label,
        isRequired: result.isRequired,
        includeInSku: result.includeInSku,
      );
      _showMessage('Campo creado. Ábrelo para agregar sus opciones.');
    } catch (e) {
      _showMessage(
        _friendlyError(
          e,
          duplicateMessage: 'Ya existe un campo con ese nombre.',
          fallback: 'No se pudo crear el campo',
        ),
      );
    }
  }

  Future<void> _editField(ProductFieldDefinition field) async {
    final result = await showDialog<_FieldFormResult>(
      context: context,
      builder: (_) => _FieldDialog(
        isSysadmin: false,
        organizations: const [],
        initialOrganizationId: field.organizationId,
        existing: field,
      ),
    );

    if (result == null || !mounted) return;

    try {
      await context.read<ProductsProvider>().updateFieldDefinition(
        id: field.id,
        label: result.label,
        isRequired: result.isRequired,
        includeInSku: result.includeInSku,
      );
      _showMessage('Campo actualizado.');
    } catch (e) {
      _showMessage('No se pudo actualizar el campo: $e');
    }
  }

  Future<void> _toggleField(ProductFieldDefinition field) async {
    try {
      await context.read<ProductsProvider>().updateFieldDefinition(
        id: field.id,
        isActive: !field.isActive,
      );
    } catch (e) {
      _showMessage('No se pudo cambiar el estado del campo: $e');
    }
  }

  Future<void> _addOption(ProductFieldDefinition field) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _OptionDialog(fieldLabel: field.label),
    );

    if (value == null || !mounted) return;

    try {
      await context.read<ProductsProvider>().addFieldOption(
        fieldId: field.id,
        value: value,
      );
    } catch (e) {
      _showMessage(
        _friendlyError(
          e,
          duplicateMessage: 'Esa opción ya existe en "${field.label}".',
          fallback: 'No se pudo agregar la opción',
        ),
      );
    }
  }

  Future<void> _toggleOption(ProductFieldOption option, bool active) async {
    try {
      await context.read<ProductsProvider>().setFieldOptionActive(
        id: option.id,
        isActive: active,
      );
    } catch (e) {
      _showMessage('No se pudo actualizar la opción: $e');
    }
  }

  // UI

  String _summary(ProductFieldDefinition field) {
    final parts = <String>[
      'Lista desplegable',
      if (field.isRequired) 'Obligatorio',
      if (field.includeInSku) 'En el SKU',
      if (!field.isActive) 'Inactivo',
      if (_isSysadmin) _organizationName(field.organizationId),
    ];

    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();
    final fields = provider.fieldDefinitions;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Campos personalizados',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: _createField,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo campo'),
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadFieldDefinitions,
        child: fields.isEmpty
            ? ListView(
          children: const [
            SizedBox(height: 120),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'No hay campos personalizados.\n\n'
                    'Crea uno (por ejemplo "Marca") y agrégale opciones '
                    'para que aparezca en el formulario de productos.',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        )
            : ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          itemCount: fields.length,
          itemBuilder: (context, index) {
            final field = fields[index];

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 1,
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: CircleAvatar(
                  backgroundColor:
                  field.isActive ? AppTheme.navy : Colors.grey,
                  child: const Icon(Icons.tune, color: Colors.white),
                ),
                title: Text(
                  field.label,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: field.isActive ? null : Colors.grey,
                  ),
                ),
                subtitle: Text(_summary(field)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  if (field.options.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Sin opciones todavía.'),
                      ),
                    ),
                  ...field.options.map(
                        (option) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(option.value),
                      subtitle:
                      option.isActive ? null : const Text('Inactiva'),
                      trailing: Switch(
                        value: option.isActive,
                        onChanged: (v) => _toggleOption(option, v),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () => _addOption(field),
                          icon: const Icon(Icons.add),
                          label: const Text('Agregar opción'),
                        ),
                        TextButton.icon(
                          onPressed: () => _editField(field),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Editar campo'),
                        ),
                        TextButton.icon(
                          onPressed: () => _toggleField(field),
                          icon: Icon(
                            field.isActive
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          label: Text(
                            field.isActive ? 'Desactivar' : 'Activar',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// DIÁLOGO DE CAMPO

class _FieldFormResult {
  final String label;
  final bool isRequired;
  final bool includeInSku;
  final String? organizationId;

  const _FieldFormResult({
    required this.label,
    required this.isRequired,
    required this.includeInSku,
    required this.organizationId,
  });
}

class _FieldDialog extends StatefulWidget {
  final bool isSysadmin;
  final List<Organization> organizations;
  final String? initialOrganizationId;
  final ProductFieldDefinition? existing;

  const _FieldDialog({
    required this.isSysadmin,
    required this.organizations,
    required this.initialOrganizationId,
    this.existing,
  });

  @override
  State<_FieldDialog> createState() => _FieldDialogState();
}

class _FieldDialogState extends State<_FieldDialog> {
  late final TextEditingController _labelController;
  late bool _isRequired;
  late bool _includeInSku;
  String? _organizationId;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();

    _labelController = TextEditingController(
      text: widget.existing?.label ?? '',
    );
    _isRequired = widget.existing?.isRequired ?? false;
    _includeInSku = widget.existing?.includeInSku ?? false;
    _organizationId = widget.initialOrganizationId;

    if (widget.isSysadmin &&
        _organizationId == null &&
        widget.organizations.isNotEmpty) {
      _organizationId = widget.organizations.first.id;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _labelController.text.trim();

    if (label.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el nombre del campo.')),
      );
      return;
    }

    Navigator.pop(
      context,
      _FieldFormResult(
        label: label,
        isRequired: _isRequired,
        includeInSku: _includeInSku,
        organizationId: _organizationId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Editar campo' : 'Nuevo campo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.isSysadmin && !_isEditing) ...[
              DropdownButtonFormField<String>(
                initialValue: _organizationId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Organización'),
                items: widget.organizations
                    .map(
                      (o) => DropdownMenuItem<String>(
                    value: o.id,
                    child: Text(o.name, overflow: TextOverflow.ellipsis),
                  ),
                )
                    .toList(),
                onChanged: (value) => setState(() => _organizationId = value),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _labelController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre del campo',
                hintText: 'Ej. Marca',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Obligatorio'),
              value: _isRequired,
              onChanged: (v) => setState(() => _isRequired = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incluir en el SKU'),
              subtitle: const Text('Solo afecta a productos nuevos'),
              value: _includeInSku,
              onChanged: (v) => setState(() => _includeInSku = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

// DIÁLOGO DE OPCIÓN

class _OptionDialog extends StatefulWidget {
  final String fieldLabel;

  const _OptionDialog({required this.fieldLabel});

  @override
  State<_OptionDialog> createState() => _OptionDialogState();
}

class _OptionDialogState extends State<_OptionDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();

    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un valor.')),
      );
      return;
    }

    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Nueva opción para "${widget.fieldLabel}"'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Valor',
          hintText: 'Ej. Gloria',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Agregar'),
        ),
      ],
    );
  }
}