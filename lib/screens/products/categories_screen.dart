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

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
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
      context.read<ProductsProvider>().loadCategories();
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

  String _organizationLabel(ProductCategory category) {
    if (category.isGlobal) return 'Global (todas las organizaciones)';

    for (final org in _organizations) {
      if (org.id == category.organizationId) return org.name;
    }

    return 'Mi organización';
  }

  /// Los jefes de planta solo editan categorías de su organización;
  /// las globales son de solo lectura para ellos (la RLS también lo impide).
  bool _canEdit(ProductCategory category) {
    return _isSysadmin || !category.isGlobal;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _friendlyError(Object e, {required String fallback}) {
    if (ProductService.isUniqueViolation(e)) {
      return 'Ya existe una categoría con ese nombre.';
    }
    if (ProductService.isForeignKeyViolation(e)) {
      return 'No se puede eliminar: hay productos usando esta categoría.';
    }
    return '$fallback: $e';
  }

  Future<void> _create() async {
    final result = await showDialog<_CategoryFormResult>(
      context: context,
      builder: (_) => _CategoryDialog(
        isSysadmin: _isSysadmin,
        organizations: _organizations
            .where((o) => o.status == OrganizationStatus.active)
            .toList(),
        initialOrganizationId: _myOrganizationId,
      ),
    );

    if (result == null || !mounted) return;

    try {
      await context.read<ProductsProvider>().createCategory(
        name: result.name,
        organizationId: result.organizationId,
      );
      _showMessage('Categoría creada.');
    } catch (e) {
      _showMessage(_friendlyError(e, fallback: 'No se pudo crear'));
    }
  }

  Future<void> _rename(ProductCategory category) async {
    final result = await showDialog<_CategoryFormResult>(
      context: context,
      builder: (_) => _CategoryDialog(
        isSysadmin: false,
        organizations: const [],
        initialOrganizationId: category.organizationId,
        existingName: category.name,
      ),
    );

    if (result == null || !mounted) return;

    try {
      await context.read<ProductsProvider>().renameCategory(
        id: category.id,
        name: result.name,
      );
      _showMessage('Categoría actualizada.');
    } catch (e) {
      _showMessage(_friendlyError(e, fallback: 'No se pudo actualizar'));
    }
  }

  Future<void> _delete(ProductCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar categoría'),
        content: Text('¿Eliminar "${category.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await context.read<ProductsProvider>().deleteCategory(category.id);
      _showMessage('Categoría eliminada.');
    } catch (e) {
      _showMessage(_friendlyError(e, fallback: 'No se pudo eliminar'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();
    final categories = provider.categories;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Categorías',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.green,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Nueva categoría'),
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadCategories,
        child: categories.isEmpty
            ? ListView(
          children: const [
            SizedBox(height: 120),
            Center(child: Text('No hay categorías registradas.')),
          ],
        )
            : ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final category = categories[index];
            final editable = _canEdit(category);

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 1,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppTheme.navy,
                  child: const Icon(
                    Icons.category_outlined,
                    color: Colors.white,
                  ),
                ),
                title: Text(
                  category.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  _isSysadmin || category.isGlobal
                      ? _organizationLabel(category)
                      : 'Categoría de la organización',
                ),
                trailing: editable
                    ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Renombrar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _rename(category),
                    ),
                    IconButton(
                      tooltip: 'Eliminar',
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppTheme.red,
                      ),
                      onPressed: () => _delete(category),
                    ),
                  ],
                )
                    : const Icon(Icons.lock_outline),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CategoryFormResult {
  final String name;
  final String? organizationId;

  const _CategoryFormResult({
    required this.name,
    required this.organizationId,
  });
}

class _CategoryDialog extends StatefulWidget {
  final bool isSysadmin;
  final List<Organization> organizations;
  final String? initialOrganizationId;
  final String? existingName;

  const _CategoryDialog({
    required this.isSysadmin,
    required this.organizations,
    required this.initialOrganizationId,
    this.existingName,
  });

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _nameController;
  String? _organizationId;

  bool get _isEditing => widget.existingName != null;

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(text: widget.existingName ?? '');
    _organizationId = widget.initialOrganizationId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un nombre.')),
      );
      return;
    }

    Navigator.pop(
      context,
      _CategoryFormResult(name: name, organizationId: _organizationId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Renombrar categoría' : 'Nueva categoría'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
              onSubmitted: (_) => _submit(),
            ),
            if (widget.isSysadmin && !_isEditing) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: _organizationId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Alcance'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Global (todas las organizaciones)'),
                  ),
                  ...widget.organizations.map(
                        (o) => DropdownMenuItem<String?>(
                      value: o.id,
                      child: Text(o.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _organizationId = value),
              ),
            ],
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