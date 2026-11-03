import 'dart:async';
import 'dart:math';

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
import 'barcode_scanner_screen.dart';

const int _maxVariants = 200;

/// Minúsculas, sin tildes y sin espacios repetidos.
/// "  Azúl " y "azul" se consideran el mismo valor.
String _norm(String value) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';

  final buffer = StringBuffer();

  for (final ch in value.trim().toLowerCase().split('')) {
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }

  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

class _VariantRow {
  final String id;
  final Map<String, String> combo;
  String sku = '';
  String barcode = '';
  bool skuEdited = false;
  String? issue;

  /// null = usa la unidad por defecto del formulario.
  String? unitCode;

  _VariantRow({required this.id, required this.combo});
}

class VariantsFormScreen extends StatefulWidget {
  const VariantsFormScreen({super.key});

  @override
  State<VariantsFormScreen> createState() => _VariantsFormScreenState();
}

class _VariantsFormScreenState extends State<VariantsFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  late final bool _isSysadmin;
  String? _organizationId;
  String? _categoryId;
  String? _unitCode;
  List<Organization> _organizations = [];

  /// Keys de los campos que varían, en el orden elegido.
  final List<String> _axes = [];

  /// key del campo -> valores elegidos (conserva el orden de selección).
  final Map<String, Set<String>> _selected = {};

  /// Combinaciones generadas (id = valores unidos por "|").
  final Map<String, _VariantRow> _rows = {};

  /// Combinaciones que el usuario quitó a mano.
  final Set<String> _excluded = {};

  Timer? _debounce;
  int _token = 0;
  bool _working = false;
  bool _saving = false;
  bool _tooMany = false;
  String? _groupNameIssue;

  @override
  void initState() {
    super.initState();

    final profile = context.read<AuthProvider>().profile;
    _isSysadmin = profile?.role == AppRole.sysadmin;
    _organizationId = profile?.organizationId;

    final units = context.read<ProductsProvider>().units;
    if (units.isNotEmpty) _unitCode = units.first.code;

    if (_isSysadmin) _loadOrganizations();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadOrganizations() async {
    try {
      final all = await context.read<OrganizationService>().listOrganizations();
      if (!mounted) return;

      final active =
      all.where((o) => o.status == OrganizationStatus.active).toList();

      setState(() {
        _organizations = active;
        if (active.isNotEmpty) _organizationId = active.first.id;
      });
    } catch (e) {
      _showMessage('No se pudieron cargar las organizaciones: $e');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  ProductCategory? get _category {
    final id = _categoryId;
    if (id == null) return null;

    for (final c in context.read<ProductsProvider>().categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // COMBINACIONES
  // ---------------------------------------------------------------------

  String _sig(Map<String, String> combo) =>
      _axes.map((k) => combo[k] ?? '').join('|');

  List<Map<String, String>> _combos() {
    _tooMany = false;

    if (_axes.isEmpty) return [];

    var total = 1;
    for (final key in _axes) {
      final count = _selected[key]?.length ?? 0;
      if (count == 0) return [];
      total *= count;
    }

    if (total > _maxVariants) {
      _tooMany = true;
      return [];
    }

    var result = <Map<String, String>>[{}];

    for (final key in _axes) {
      result = [
        for (final combo in result)
          for (final v in _selected[key]!) {...combo, key: v},
      ];
    }

    return result;
  }

  void _recompute() {
    final combos = _combos();
    final all = <String>{};
    final next = <String, _VariantRow>{};

    for (final combo in combos) {
      final id = _sig(combo);
      all.add(id);

      if (_excluded.contains(id)) continue;

      next[id] = _rows[id] ?? _VariantRow(id: id, combo: combo);
    }

    _excluded.retainAll(all);

    setState(() {
      _rows
        ..clear()
        ..addAll(next);
    });

    _scheduleRefresh();
  }

  /// "Polo básico · Negro · S": nombre base + valores de cada eje.
  String _fullName(_VariantRow row) {
    final values = _axes.map((k) => row.combo[k] ?? '').join(' · ');
    final base = _nameController.text.trim();

    return base.isEmpty ? values : '$base · $values';
  }

  void _resetSkus() {
    for (final row in _rows.values) {
      row.skuEdited = false;
    }
  }

  void _resetVariants() {
    _axes.clear();
    _selected.clear();
    _rows.clear();
    _excluded.clear();
    _tooMany = false;
    _groupNameIssue = null;
  }

  // ---------------------------------------------------------------------
  // SKU + VALIDACIÓN DE DUPLICADOS
  // ---------------------------------------------------------------------

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _refresh);
  }

  int _maxCorrelative(List<String> existing, String prefix) {
    final pattern = RegExp(
      '^${RegExp.escape(prefix)}-(\\d+)\$',
      caseSensitive: false,
    );

    var max = 0;

    for (final sku in existing) {
      final match = pattern.firstMatch(sku);
      if (match != null) {
        final n = int.tryParse(match.group(1)!) ?? 0;
        if (n > max) max = n;
      }
    }

    return max;
  }

  /// 1) Asigna SKU a las filas que no fueron editadas a mano.
  /// 2) Valida: SKU y código de barras repetidos (en la lista y en la base)
  ///    y nombre de grupo repetido.
  Future<void> _refresh() async {
    final token = ++_token;

    final org = _organizationId;
    final category = _category;
    final unit = _unitCode;
    final name = _nameController.text.trim();

    if (org == null || category == null || unit == null || name.isEmpty) {
      if (mounted) setState(() => _working = false);
      return;
    }

    final rows = _rows.values.toList();

    setState(() => _working = true);

    try {
      final service = context.read<ProductService>();

      // ---- 1) SKU ----------------------------------------------------
      if (rows.isNotEmpty) {
        final prefixes = <String, String>{
          for (final r in rows)
            r.id: ProductService.buildSkuPrefix(
              categoryName: category.name,
              productName: name,
              unitCode: r.unitCode ?? unit,
              extraValues: [for (final k in _axes) r.combo[k] ?? ''],
            ),
        };

        final existing = await service.skusWithPrefixes(
          org,
          prefixes.values.toSet().toList(),
        );

        final counters = <String, int>{};

        for (final r in rows) {
          if (r.skuEdited) continue;

          final prefix = prefixes[r.id]!;
          final n =
              (counters[prefix] ?? _maxCorrelative(existing, prefix)) + 1;

          counters[prefix] = n;
          r.sku = '$prefix-${n.toString().padLeft(3, '0')}';
        }
      }

      // ---- 2) Validación ---------------------------------------------
      final skuCount = <String, int>{};
      final barcodeCount = <String, int>{};

      for (final r in rows) {
        final sku = r.sku.trim().toUpperCase();
        if (sku.isNotEmpty) skuCount[sku] = (skuCount[sku] ?? 0) + 1;

        final code = r.barcode.trim();
        if (code.isNotEmpty) barcodeCount[code] = (barcodeCount[code] ?? 0) + 1;
      }

      final takenSkus = skuCount.isEmpty
          ? <String>{}
          : await service.existingSkus(org, skuCount.keys.toList());

      final takenCodes = barcodeCount.isEmpty
          ? <String>{}
          : await service.existingBarcodes(barcodeCount.keys.toList());

      final groupTaken = await service.groupNameExists(org, name);

      if (!mounted || token != _token) return;

      setState(() {
        for (final r in rows) {
          final sku = r.sku.trim().toUpperCase();
          final code = r.barcode.trim();

          if (sku.isEmpty) {
            r.issue = 'Falta el SKU.';
          } else if ((skuCount[sku] ?? 0) > 1) {
            r.issue = 'SKU repetido en esta lista.';
          } else if (takenSkus.contains(sku)) {
            r.issue = 'Ese SKU ya existe en otro producto.';
          } else if (code.isNotEmpty && (barcodeCount[code] ?? 0) > 1) {
            r.issue = 'Código de barras repetido en esta lista.';
          } else if (code.isNotEmpty && takenCodes.contains(code)) {
            r.issue = 'Ese código de barras ya está registrado.';
          } else {
            r.issue = null;
          }
        }

        _groupNameIssue =
        groupTaken ? 'Ya existe un producto con variantes con ese nombre.' : null;

        _working = false;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() => _working = false);
      _showMessage('No se pudo validar: $e');
    }
  }

  // ---------------------------------------------------------------------
  // EJES Y OPCIONES
  // ---------------------------------------------------------------------

  void _toggleAxis(ProductFieldDefinition field, bool on) {
    setState(() {
      if (on) {
        _axes.add(field.key);
        _selected.putIfAbsent(field.key, () => <String>{});
      } else {
        _axes.remove(field.key);
        _selected.remove(field.key);
      }
    });

    _recompute();
  }

  Future<void> _openPicker(ProductFieldDefinition field) async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _OptionPickerSheet(
        fieldId: field.id,
        initial: {...?_selected[field.key]},
      ),
    );

    if (result == null || !mounted) return;

    setState(() => _selected[field.key] = result);
    _recompute();
  }

  void _removeValue(String key, String value) {
    setState(() => _selected[key]?.remove(value));
    _recompute();
  }

  Future<void> _createField(
      List<ProductFieldDefinition> allFields,
      ) async {
    final organizationId = _organizationId;
    final category = _category;

    if (organizationId == null || category == null) return;

    final taken = context
        .read<ProductsProvider>()
        .fieldDefinitions
        .where((f) => f.organizationId == organizationId)
        .map((f) => _norm(f.label))
        .toSet();

    final result = await showDialog<_NewFieldResult>(
      context: context,
      builder: (_) => _NewFieldDialog(
        takenLabels: taken,
        categoryName: category.name,
      ),
    );

    if (result == null || !mounted) return;

    try {
      final provider = context.read<ProductsProvider>();

      await provider.createFieldDefinition(
        organizationId: organizationId,
        label: result.label,
        isRequired: false,
        includeInSku: false,
        categoryId: result.onlyThisCategory ? category.id : null,
      );

      // El nuevo campo pasa a ser un eje automáticamente.
      for (final f in provider.fieldDefinitions) {
        if (f.organizationId == organizationId &&
            _norm(f.label) == _norm(result.label)) {
          _toggleAxis(f, true);
          break;
        }
      }
    } catch (e) {
      _showMessage(
        ProductService.isUniqueViolation(e)
            ? 'Ya existe un campo con ese nombre.'
            : 'No se pudo crear el campo: $e',
      );
    }
  }

  // ---------------------------------------------------------------------
  // FILAS
  // ---------------------------------------------------------------------

  Future<void> _editRow(_VariantRow row) async {
    final result = await showDialog<_RowEdit>(
      context: context,
      builder: (_) => _RowEditDialog(
        title: _fullName(row),
        sku: row.sku,
        barcode: row.barcode,
        generate: _generateBarcode,
        units: context.read<ProductsProvider>().units,
        unitCode: row.unitCode ?? _unitCode,
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      if (result.sku.toUpperCase() != row.sku.toUpperCase()) {
        row.skuEdited = true;
      }
      row.sku = result.sku.toUpperCase();
      row.barcode = result.barcode;
      row.unitCode = result.unitCode == _unitCode ? null : result.unitCode;
    });

    _scheduleRefresh();
  }

  // ---- Código de barras por variante ----

  /// Genera un EAN-13 de uso interno (prefijo 20, reservado para códigos
  /// internos de tienda) con dígito verificador válido. No repite ninguno de
  /// los códigos que ya están en la lista; la validación contra la base de
  /// datos marca en rojo cualquier choque.
  String _generateBarcode() {
    final used = _rows.values.map((r) => r.barcode.trim()).toSet();
    final random = Random.secure();

    while (true) {
      final buffer = StringBuffer('20');
      for (var i = 0; i < 10; i++) {
        buffer.write(random.nextInt(10));
      }

      final digits = buffer.toString();

      var sum = 0;
      for (var i = 0; i < 12; i++) {
        final d = int.parse(digits[i]);
        sum += i.isEven ? d : d * 3;
      }

      final code = '$digits${(10 - sum % 10) % 10}';

      if (!used.contains(code)) return code;
    }
  }

  Future<void> _scanRow(_VariantRow row) async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (code == null || !mounted) return;

    setState(() => row.barcode = code.trim());
    _scheduleRefresh();
  }

  void _generateRow(_VariantRow row) {
    setState(() => row.barcode = _generateBarcode());
    _scheduleRefresh();
  }

  void _clearBarcode(_VariantRow row) {
    setState(() => row.barcode = '');
    _scheduleRefresh();
  }

  void _generateMissingBarcodes() {
    setState(() {
      for (final row in _rows.values) {
        if (row.barcode.trim().isEmpty) {
          row.barcode = _generateBarcode();
        }
      }
    });

    _scheduleRefresh();
  }

  void _removeRow(_VariantRow row) {
    setState(() {
      _excluded.add(row.id);
      _rows.remove(row.id);
    });

    _scheduleRefresh();
  }

  // ---------------------------------------------------------------------
  // GUARDAR
  // ---------------------------------------------------------------------

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final organizationId = _organizationId;
    final categoryId = _categoryId;
    final unitCode = _unitCode;

    if (organizationId == null || categoryId == null || unitCode == null) {
      _showMessage(
        'Completa organización y categoría (y verifica que existan unidades).',
      );
      return;
    }

    if (_axes.isEmpty) {
      _showMessage('Elige al menos un campo que varíe.');
      return;
    }

    if (_rows.isEmpty) {
      _showMessage('No hay variantes para guardar.');
      return;
    }

    setState(() => _saving = true);

    // Revalida justo antes de guardar, sin esperar el debounce.
    _debounce?.cancel();
    await _refresh();

    if (!mounted) return;

    if (_groupNameIssue != null ||
        _rows.values.any((r) => r.issue != null)) {
      setState(() => _saving = false);
      _showMessage('Corrige los duplicados marcados en rojo.');
      return;
    }

    try {
      await context.read<ProductsProvider>().createVariants(
        organizationId: organizationId,
        name: _nameController.text.trim(),
        categoryId: categoryId,
        unitCode: unitCode,
        axes: List<String>.from(_axes),
        variants: [
          for (final r in _rows.values)
            {
              'sku': r.sku.trim().toUpperCase(),
              'name': _fullName(r),
              'unit_code': r.unitCode ?? unitCode,
              'barcode': r.barcode.trim().isEmpty ? null : r.barcode.trim(),
              'custom_fields': r.combo,
            },
        ],
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _saving = false);

      if (ProductService.isUniqueViolation(e)) {
        // Otro usuario ganó la carrera: se vuelve a validar y se marca la fila.
        _showMessage(
          'Alguien más registró un SKU, código o grupo igual. Revisa las filas marcadas.',
        );
        _refresh();
      } else {
        _showMessage('No se pudieron guardar las variantes: $e');
      }
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();

    final categories = provider.categories
        .where((c) => c.isGlobal || c.organizationId == _organizationId)
        .toList();

    final availableFields = _categoryId == null
        ? <ProductFieldDefinition>[]
        : provider.activeFieldsFor(_organizationId, categoryId: _categoryId);

    final rows = _rows.values.toList();
    final hasIssues =
        _groupNameIssue != null || rows.any((r) => r.issue != null);

    final canSave =
        !_saving && !_working && rows.isNotEmpty && !hasIssues;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Producto con variantes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isSysadmin) ...[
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
                        : (value) {
                      if (value == null) return;
                      setState(() {
                        _organizationId = value;
                        _categoryId = null;
                        _resetVariants();
                      });
                    },
                    validator: (v) =>
                    v == null ? 'Selecciona una organización' : null,
                  ),
                  const SizedBox(height: 16),
                ],

                // NOMBRE
                TextFormField(
                  controller: _nameController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    _resetSkus();
                    _scheduleRefresh();
                  },
                  decoration: InputDecoration(
                    labelText: 'Nombre del producto',
                    hintText: 'Ej. Polo básico',
                    helperText:
                    'Sin talla, color ni otras variantes: se agregan solos.',
                    helperMaxLines: 2,
                    prefixIcon: const Icon(Icons.inventory_2_outlined),
                    errorText: _groupNameIssue,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ingresa el nombre del producto'
                      : null,
                ),

                const SizedBox(height: 16),

                // CATEGORÍA
                DropdownButtonFormField<String>(
                  key: ValueKey('category-$_organizationId'),
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Categoría',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: categories
                      .map((c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(c.name, overflow: TextOverflow.ellipsis),
                  ))
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) {
                    setState(() {
                      _categoryId = value;
                      _resetVariants(); // los campos dependen de la categoría
                    });
                  },
                  validator: (v) =>
                  v == null ? 'Selecciona una categoría' : null,
                ),


                // QUÉ VARÍA
                if (_categoryId != null) ...[
                  const SizedBox(height: 24),
                  const Text(
                    '¿Qué varía en este producto?',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final f in availableFields)
                        FilterChip(
                          label: Text(f.label),
                          selected: _axes.contains(f.key),
                          onSelected: _saving ? null : (on) => _toggleAxis(f, on),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: const Text('Crear campo'),
                        onPressed:
                        _saving ? null : () => _createField(availableFields),
                      ),
                    ],
                  ),
                ],

                // VALORES POR EJE
                for (final key in _axes)
                  ..._buildAxisCard(availableFields, key),

                // VISTA PREVIA
                if (_axes.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Vista previa (${rows.length})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.navy,
                          ),
                        ),
                      ),
                      if (_working)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  if (rows.any((r) => r.barcode.trim().isEmpty))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _saving ? null : _generateMissingBarcodes,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Generar códigos faltantes'),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (_tooMany)
                    const Text(
                      'Demasiadas combinaciones (máximo $_maxVariants). '
                          'Quita algunos valores.',
                      style: TextStyle(color: AppTheme.red),
                    )
                  else if (rows.isEmpty)
                    Text(
                      'Elige al menos un valor en cada campo para ver las combinaciones.',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  for (final row in rows) _buildRowCard(row),
                ],

                const SizedBox(height: 28),

                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: canSave ? _save : null,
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
                      rows.isEmpty
                          ? 'Guardar'
                          : 'Guardar ${rows.length} variantes',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAxisCard(
      List<ProductFieldDefinition> fields,
      String key,
      ) {
    ProductFieldDefinition? field;
    for (final f in fields) {
      if (f.key == key) field = f;
    }
    if (field == null) return const [];

    final values = _selected[key] ?? <String>{};
    final current = field;

    return [
      const SizedBox(height: 12),
      Card(
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                current.label,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 8),
              if (values.isEmpty)
                Text(
                  'Aún no elegiste valores.',
                  style: TextStyle(color: Colors.grey.shade600),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final v in values)
                      InputChip(
                        label: Text(v),
                        onDeleted: _saving ? null : () => _removeValue(key, v),
                      ),
                  ],
                ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _saving ? null : () => _openPicker(current),
                icon: const Icon(Icons.search),
                label: const Text('Buscar, elegir o crear'),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildRowCard(_VariantRow row) {
    final hasIssue = row.issue != null;
    final hasBarcode = row.barcode.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasIssue ? AppTheme.red : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            dense: true,
            title: Text(
              _fullName(row),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SKU: ${row.sku.isEmpty ? '…' : row.sku}'),
                if (row.unitCode != null)
                  Text(
                    'Unidad: ${context.read<ProductsProvider>().unitName(row.unitCode!)}',
                  ),
                Text(
                  hasBarcode
                      ? 'Código: ${row.barcode}'
                      : 'Sin código de barras',
                  style: hasBarcode
                      ? null
                      : TextStyle(color: Colors.grey.shade600),
                ),
                if (hasIssue)
                  Text(
                    row.issue!,
                    style: const TextStyle(
                      color: AppTheme.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Escribir o editar SKU / código',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _saving ? null : () => _editRow(row),
                ),
                IconButton(
                  tooltip: 'Quitar esta combinación',
                  icon: const Icon(Icons.close, color: AppTheme.red),
                  onPressed: _saving ? null : () => _removeRow(row),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: _saving ? null : () => _scanRow(row),
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text('Escanear'),
                ),
                TextButton.icon(
                  onPressed: _saving ? null : () => _generateRow(row),
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(hasBarcode ? 'Regenerar' : 'Generar'),
                ),
                if (hasBarcode)
                  TextButton.icon(
                    onPressed: _saving ? null : () => _clearBarcode(row),
                    icon: const Icon(Icons.backspace_outlined, size: 18),
                    label: const Text('Quitar'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// SELECTOR CON BÚSQUEDA Y CREACIÓN
// =========================================================================

class _OptionPickerSheet extends StatefulWidget {
  final String fieldId;
  final Set<String> initial;

  const _OptionPickerSheet({required this.fieldId, required this.initial});

  @override
  State<_OptionPickerSheet> createState() => _OptionPickerSheetState();
}

class _OptionPickerSheetState extends State<_OptionPickerSheet> {
  late final Set<String> _selected = {...widget.initial};
  final _search = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ProductFieldDefinition? _field(ProductsProvider provider) {
    for (final f in provider.fieldDefinitions) {
      if (f.id == widget.fieldId) return f;
    }
    return null;
  }

  Future<void> _create(ProductFieldDefinition field, String raw) async {
    final value = raw.trim();
    if (value.isEmpty) return;

    setState(() => _busy = true);

    try {
      await context.read<ProductsProvider>().addFieldOption(
        fieldId: field.id,
        value: value,
      );

      if (!mounted) return;

      setState(() {
        _selected.add(value);
        _search.clear();
      });
    } catch (e) {
      _message(
        ProductService.isUniqueViolation(e)
            ? 'Esa opción ya existe.'
            : 'No se pudo crear la opción: $e',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reactivate(ProductFieldOption option) async {
    setState(() => _busy = true);

    try {
      await context.read<ProductsProvider>().setFieldOptionActive(
        id: option.id,
        isActive: true,
      );

      if (!mounted) return;

      setState(() {
        _selected.add(option.value);
        _search.clear();
      });
    } catch (e) {
      _message('No se pudo reactivar la opción: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();
    final field = _field(provider);

    if (field == null) return const SizedBox.shrink();

    final raw = _search.text.trim();
    final q = _norm(raw);

    final active = field.options.where((o) => o.isActive).toList();
    final matches = q.isEmpty
        ? active
        : active.where((o) => _norm(o.value).contains(q)).toList();

    ProductFieldOption? exact;
    for (final o in field.options) {
      if (_norm(o.value) == q) exact = o;
    }

    final canCreate = q.isNotEmpty && exact == null;
    final inactiveExact = exact != null && !exact.isActive;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      field.label,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.pop(context, _selected),
                    child: Text('Listo (${_selected.length})'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (canCreate && !_busy) _create(field, raw);
                },
                decoration: InputDecoration(
                  hintText: 'Escribe para buscar o crear',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: raw.isEmpty
                      ? null
                      : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_search.clear),
                  ),
                ),
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),

            // Crear (no existe) o reactivar (existe pero está inactiva)
            if (canCreate)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.green,
                  child: Icon(Icons.add, color: Colors.white),
                ),
                title: Text('Crear "$raw"'),
                subtitle: Text('Se agregará a ${field.label}'),
                onTap: _busy ? null : () => _create(field, raw),
              ),
            if (inactiveExact)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.orange,
                  child: Icon(Icons.restore, color: Colors.white),
                ),
                title: Text('"${exact.value}" existe pero está inactiva'),
                subtitle: const Text('Toca para reactivarla y elegirla'),
                onTap: _busy ? null : () => _reactivate(exact!),
              ),

            if (q.isEmpty && active.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == active.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(active.map((o) => o.value));
                    }
                  }),
                  child: Text(
                    _selected.length == active.length
                        ? 'Quitar todas'
                        : 'Seleccionar todas',
                  ),
                ),
              ),

            Expanded(
              child: matches.isEmpty && !canCreate && !inactiveExact
                  ? const Center(child: Text('Sin opciones todavía.'))
                  : ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final option = matches[index];
                  final checked = _selected.contains(option.value);

                  return CheckboxListTile(
                    value: checked,
                    title: Text(option.value),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selected.add(option.value);
                      } else {
                        _selected.remove(option.value);
                      }
                    }),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// DIÁLOGOS
// =========================================================================

class _NewFieldResult {
  final String label;
  final bool onlyThisCategory;

  const _NewFieldResult({required this.label, required this.onlyThisCategory});
}

class _NewFieldDialog extends StatefulWidget {
  final Set<String> takenLabels; // ya normalizados
  final String categoryName;

  const _NewFieldDialog({
    required this.takenLabels,
    required this.categoryName,
  });

  @override
  State<_NewFieldDialog> createState() => _NewFieldDialogState();
}

class _NewFieldDialogState extends State<_NewFieldDialog> {
  final _controller = TextEditingController();
  bool _onlyThisCategory = true;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _controller.text.trim();

    if (label.isEmpty) {
      setState(() => _error = 'Ingresa el nombre del campo.');
      return;
    }

    if (widget.takenLabels.contains(_norm(label))) {
      setState(() => _error =
      'Ya existe un campo con ese nombre (puede estar inactivo en Campos personalizados).');
      return;
    }

    Navigator.pop(
      context,
      _NewFieldResult(label: label, onlyThisCategory: _onlyThisCategory),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo campo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Nombre del campo',
                hintText: 'Ej. Talla',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Solo en "${widget.categoryName}"'),
              subtitle: const Text('Si lo apagas, aparecerá en todas las categorías'),
              value: _onlyThisCategory,
              onChanged: (v) => setState(() => _onlyThisCategory = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Crear')),
      ],
    );
  }
}

class _RowEdit {
  final String sku;
  final String barcode;
  final String? unitCode;

  const _RowEdit({
    required this.sku,
    required this.barcode,
    required this.unitCode,
  });
}

class _RowEditDialog extends StatefulWidget {
  final String title;
  final String sku;
  final String barcode;
  final String Function() generate;
  final List<ProductUnit> units;
  final String? unitCode;

  const _RowEditDialog({
    required this.title,
    required this.sku,
    required this.barcode,
    required this.generate,
    required this.units,
    required this.unitCode,
  });

  @override
  State<_RowEditDialog> createState() => _RowEditDialogState();
}

class _RowEditDialogState extends State<_RowEditDialog> {
  late final _sku = TextEditingController(text: widget.sku);
  late final _barcode = TextEditingController(text: widget.barcode);
  late String? _unit = widget.unitCode;

  @override
  void dispose() {
    _sku.dispose();
    _barcode.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (code != null && mounted) setState(() => _barcode.text = code);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _unit,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Unidad',
                helperText: 'Si la cambias, el SKU se regenera.',
              ),
              items: widget.units
                  .map((u) => DropdownMenuItem<String>(
                value: u.code,
                child: Text(u.name),
              ))
                  .toList(),
              onChanged: (value) => setState(() => _unit = value),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _sku,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'SKU'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _barcode,
              decoration: InputDecoration(
                labelText: 'Código de barras (opcional)',
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Generar',
                      icon: const Icon(Icons.auto_awesome),
                      onPressed: () =>
                          setState(() => _barcode.text = widget.generate()),
                    ),
                    IconButton(
                      tooltip: 'Escanear',
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: _scan,
                    ),
                  ],
                ),
              ),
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
          onPressed: () => Navigator.pop(
            context,
            _RowEdit(
              sku: _sku.text.trim(),
              barcode: _barcode.text.trim(),
              unitCode: _unit,
            ),
          ),
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}