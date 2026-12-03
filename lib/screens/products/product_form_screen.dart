import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/screens/products/photo_attachment_screen.dart';
import 'package:stockfly/services/user_images_service.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/organization.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/products_provider.dart';
import '../../services/organization_service.dart';
import '../../services/product_service.dart';
import 'barcode_scanner_screen.dart';
import 'delete_products_dialog.dart';
import 'product_audit_screen.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? readingProduct ; // argumento opcional, si no es null, se entra en modo edicion
  const ProductFormScreen({super.key,this.readingProduct});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const _skuTakenMessage =
      'El código SKU ya pertenece a otro artículo.';

  final _formKey = GlobalKey<FormState>();
  final _skuController = TextEditingController();
  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();

  Timer? _debounce; // validación de SKU duplicado
  Timer? _genDebounce; // generación automática de SKU
  int _skuCheckId = 0;
  int _genId = 0;

  bool _checkingSku = false;
  bool _generatingSku = false;
  bool _skuTaken = false;
  bool _saving = false;
  bool get _onEditMode => widget.readingProduct != null;

  bool _skuManuallyEdited = false;

  late final bool _isSysadmin;
  String? _organizationId;
  String? _categoryId;
  String? _unitCode;
  List<Organization> _organizations = [];

  final Map<String, String?> _customValues = {};

  XFile? _productImage ;

  /// Solo sysadmin y jefe de planta pueden eliminar, y solo en modo edición.
  bool get _canDelete {
    if (!_onEditMode) return false;
    final role = context.read<AuthProvider>().profile?.role;
    return role == AppRole.sysadmin || role == AppRole.jefePlanta;
  }

  /// Solo sysadmin y jefe de planta ven el historial de auditoría.
  bool get _canAudit {
    if (!_onEditMode) return false;
    final role = context.read<AuthProvider>().profile?.role;
    return role == AppRole.sysadmin || role == AppRole.jefePlanta;
  }

  @override
  void initState () {
    super.initState();

    final profile = context.read<AuthProvider>().profile;
    _isSysadmin = profile?.role == AppRole.sysadmin;
    _organizationId = profile?.organizationId;

    final units = context.read<ProductsProvider>().units;
    if (units.isNotEmpty) {
      _unitCode = units.first.code;
    }

    if (_isSysadmin) {
      _loadOrganizations();
    }

    // AL PULSAR EL PRODUCTO DESDE LA LISTA, la pantalla ya asisgna los valores del Product
    if ( _onEditMode )
    {
      // En edición conservamos el SKU del producto existente.
      _skuManuallyEdited = true;
      _nameController.text = widget.readingProduct!.name ;
      _organizationId = widget.readingProduct!.organizationId ;
      _categoryId = widget.readingProduct!.categoryId ;
      _unitCode = widget.readingProduct!.unitCode ;
      _barcodeController.text = widget.readingProduct!.barcode ?? '' ;
      _skuController.text = widget.readingProduct!.sku ;

      // valores de campos personalizados guardados en el producto
      _customValues.addAll ( widget.readingProduct!.customFields ) ;

      // el SKU de un producto existente no debe regenerarse al tocar un campo
      _skuManuallyEdited = true ;

      //  obtener imagen desde supabase
      GetImageFromSupabase () ;
    }
  }

  Future < void > GetImageFromSupabase () async
  {
    final image = await context.read<UserImagesService>().RecievePhotoFromBucket ( widget.readingProduct!.sku ) ;

    if ( ! mounted ) return;
    setState ( () { _productImage = image ; } ) ;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _genDebounce?.cancel();
    _skuController.dispose();
    _nameController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  // ORGANIZACIONES (solo sysadmin)

  Future<void> _loadOrganizations() async {
    try {
      final all = await context.read<OrganizationService>().listOrganizations();

      if (!mounted) return;

      final active = all
          .where((o) => o.status == OrganizationStatus.active)
          .toList();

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

  // GENERACIÓN AUTOMÁTICA DE SKU  (CAT-NOM-UND-###)

  Future<String?> _buildSku() async {
    final organizationId = _organizationId;
    final name = _nameController.text.trim();
    final categoryId = _categoryId;
    final unitCode = _unitCode;

    if (organizationId == null ||
        name.isEmpty ||
        categoryId == null ||
        unitCode == null) {
      return null;
    }

    ProductCategory? category;
    for (final c in context.read<ProductsProvider>().categories) {
      if (c.id == categoryId) category = c;
    }

    if (category == null) return null;

    final service = context.read<ProductService>();

    final extraValues = <String>[];

    for (final field in context
        .read<ProductsProvider>()
        .activeFieldsFor(organizationId, categoryId: categoryId)) {
      if (!field.includeInSku) continue;

      final value = _customValues[field.key];

      if (value != null && value.isNotEmpty) {
        extraValues.add(value);
      }
    }

    return service.generateSku(
      organizationId: organizationId,
      categoryName: category.name,
      productName: name,
      unitCode: unitCode,
      extraValues: extraValues,
    );
  }

  void _scheduleGenerate({bool immediate = false}) {
    if (_skuManuallyEdited) return;

    _genDebounce?.cancel();

    if (immediate) {
      _generateSku();
    } else {
      _genDebounce = Timer(
        const Duration(milliseconds: 500),
        _generateSku,
      );
    }
  }

  Future<void> _generateSku() async {
    final id = ++_genId;

    setState(() => _generatingSku = true);

    try {
      final sku = await _buildSku();

      if (!mounted || id != _genId) return;

      if (sku == null) {
        setState(() => _generatingSku = false);
        return;
      }

      _debounce?.cancel();
      _skuCheckId++;

      setState(() {
        _skuController.text = sku;
        _skuTaken = false;
        _checkingSku = false;
        _generatingSku = false;
      });
    } catch (_) {
      if (!mounted || id != _genId) return;
      setState(() => _generatingSku = false);
    }
  }

  void _regenerateSku() {
    if (_nameController.text.trim().isEmpty ||
        _categoryId == null ||
        _unitCode == null) {
      _showMessage(
        'Completa nombre y categoría para generar el SKU.',
      );
      return;
    }

    setState(() => _skuManuallyEdited = false);
    _generateSku();
  }

  // VALIDACIÓN DE SKU DUPLICADO (debounce)

  void _onSkuChanged(String value) {
    _debounce?.cancel();
    _genDebounce?.cancel();
    _genId++;
    _skuCheckId++;

    final isEmpty = value.trim().isEmpty;

    setState(() {
      _skuManuallyEdited = !isEmpty;
      _skuTaken = false;
      _generatingSku = false;
      _checkingSku = !isEmpty;
    });

    if (isEmpty) {
      // Si borra el campo, se reanuda la generación automática.
      _scheduleGenerate(immediate: true);
      return;
    }

    _debounce = Timer(
      const Duration(milliseconds: 400),
      _checkSku,
    );
  }

  Future<void> _checkSku() async {
    final organizationId = _organizationId;
    final sku = _skuController.text.trim();

    if (organizationId == null || sku.isEmpty) {
      if (mounted) setState(() => _checkingSku = false);
      return;
    }

    final checkId = ++_skuCheckId;

    try {
      final exists = await context.read<ProductService>().skuExists(
        organizationId: organizationId,
        sku: sku,
      );

      if (!mounted || checkId != _skuCheckId) return;

      setState(() {
        _skuTaken = exists;
        _checkingSku = false;
      });
    } catch (_) {
      if (!mounted || checkId != _skuCheckId) return;
      setState(() => _checkingSku = false);
    }
  }

  // ESCANEO

  Future<void> _scanBarcode() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (code != null && mounted) {
      setState(() => _barcodeController.text = code);
    }
  }

  // ELIMINAR

  Future<void> _delete() async {
    final product = widget.readingProduct!;

    final ok = await showDeleteProductsDialog(context, [product.name]);
    if (!ok || !mounted) return;

    setState(() => _saving = true);

    try {
      await context.read<ProductsProvider>().deleteProducts([product.id]);

      if (!mounted) return;

      _showMessage('Producto eliminado.');
      Navigator.pop(context, false); // false: no es "creado"
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('No se pudo eliminar el producto: $e');
    }
  }

  // GUARDAR

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_skuTaken || _checkingSku || _generatingSku) return;

    final organizationId = _organizationId;

    if (organizationId == null) {
      _showMessage('Selecciona una organización.');
      return;
    }

    if (_unitCode == null) {
      _showMessage('No hay unidades configuradas.');
      return;
    }

    setState(() => _saving = true);

    final autoSku = !_skuManuallyEdited;
    var retries = 0;

    while (true) {
      try {
        final productsProvider = context.read<ProductsProvider>();
        final customFields = _collectCustomFields(organizationId);

        if (_onEditMode) {
          // Actualiza la fila existente; no crea un producto duplicado.
          await productsProvider.updateProduct(
            id: widget.readingProduct!.id,
            organizationId: organizationId,
            sku: _skuController.text,
            name: _nameController.text,
            categoryId: _categoryId!,
            unitCode: _unitCode!,
            customFields: customFields,
            barcode: _barcodeController.text,
          );
        } else {
          await productsProvider.createProduct(
            organizationId: organizationId,
            sku: _skuController.text,
            name: _nameController.text,
            categoryId: _categoryId!,
            unitCode: _unitCode!,
            customFields: customFields,
            barcode: _barcodeController.text,
          );
        }

        //  subir foto a supabase
        if ( _productImage != null )
        {
          try {
            await context.read < UserImagesService > ().UploadPhotoToBucket (
              _skuController.text,
              _productImage! ,
            );

            _showMessage ( "Foto subida correctamente" );
            print ( "Photo upload success" );
          }
          catch ( error )
          {
            _showMessage ( "Error al subir la foto $error" );
            print ( "Photo upload failed: $error" );
          }
        }

        if (!mounted) return;

        Navigator.pop(context, true);
        return;
      } catch (e) {
        if (!mounted) return;

        if (ProductService.isUniqueViolation(e)) {
          if (ProductService.errorMentions(e, 'barcode')) {
            setState(() => _saving = false);
            _showMessage(
              'Ese código de barras ya está registrado en otro producto.',
            );
            return;
          }

          // Otro usuario tomó el mismo correlativo justo antes:
          // si el SKU es automático, se recalcula y se reintenta.
          if (autoSku && retries < 3) {
            retries++;

            try {
              final next = await _buildSku();

              if (!mounted) return;

              if (next != null) {
                setState(() => _skuController.text = next);
                continue;
              }
            } catch (_) {
              // cae al mensaje de SKU duplicado
            }
          }

          if (!mounted) return;

          setState(() {
            _saving = false;
            _skuTaken = true;
          });
          return;
        }

        setState(() => _saving = false);
        _showMessage('No se pudo guardar el producto: $e');
        return;
      }
    }
  }

  Map<String, String> _collectCustomFields(String organizationId) {
    final result = <String, String>{};

    for (final field in context
        .read<ProductsProvider>()
        .activeFieldsFor(organizationId, categoryId: _categoryId)) {
      final value = _customValues[field.key];

      if (value != null && value.isNotEmpty) {
        result[field.key] = value;
      }
    }

    return result;
  }

  List<Widget> _buildCustomFields(ProductsProvider provider) {
    final widgets = <Widget>[];

    for (final field
    in provider.activeFieldsFor(_organizationId, categoryId: _categoryId)) {
      final options = field.options.where((o) => o.isActive).toList();

      String? helper;
      if (options.isEmpty) {
        helper = 'Sin opciones. Agrégalas en Campos personalizados.';
      } else if (field.includeInSku) {
        helper = 'Forma parte del SKU';
      }

      final current = _customValues[field.key];
      final missingCurrent = current != null &&
          current.isNotEmpty &&
          !options.any((o) => o.value == current);

      widgets.add(
        DropdownButtonFormField<String?>(
          key: ValueKey('field-${field.id}'),
          initialValue: current,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: field.isRequired ? '${field.label} *' : field.label,
            prefixIcon: const Icon(Icons.label_outline),
            helperText: helper,
          ),
          items: [
            if (!field.isRequired)
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Ninguno'),
              ),
            if (missingCurrent)
              DropdownMenuItem<String?>(
                value: current,
                child: Text('$current (inactiva)'),
              ),
            ...options.map(
                  (o) => DropdownMenuItem<String?>(
                value: o.value,
                child: Text(o.value, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
          onChanged: _saving
              ? null
              : (value) {
            setState(() => _customValues[field.key] = value);
            _scheduleGenerate(immediate: true);
          },
          validator: (value) {
            if (field.isRequired &&
                options.isNotEmpty &&
                (value == null || value.isEmpty)) {
              return 'Selecciona ${field.label.toLowerCase()}';
            }
            return null;
          },
        ),
      );

      widgets.add(const SizedBox(height: 16));
    }

    return widgets;
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // UI

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductsProvider>();

    final categories = provider.categories
        .where(
          (c) => c.isGlobal || c.organizationId == _organizationId,
    )
        .toList();

    final canSave =
        !_saving && !_skuTaken && !_checkingSku && !_generatingSku;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text(
          _onEditMode ? 'Editar producto' : 'Nuevo producto',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        actions: [
          if (_canAudit)
            IconButton(
              tooltip: 'Historial de movimientos',
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductAuditScreen(
                    productId: widget.readingProduct!.id,
                    productName: widget.readingProduct!.name,
                    productSku: widget.readingProduct!.sku,
                    organizationId: widget.readingProduct!.organizationId,
                  ),
                ),
              ),
            ),
          if (_canDelete)
            IconButton(
              tooltip: 'Eliminar producto',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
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
                if (_isSysadmin) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _organizationId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Organización',
                      prefixIcon: Icon(Icons.business_outlined),
                    ),
                    items: _organizations
                        .map(
                          (o) => DropdownMenuItem<String>(
                        value: o.id,
                        child: Text(
                          o.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) {
                      if (value == null) return;

                      setState(() {
                        _organizationId = value;
                        _categoryId = null;
                        _customValues.clear();
                        _skuTaken = false;
                        _genId++;

                        // La categoría se resetea, así que el SKU
                        // automático anterior ya no es válido.
                        if (!_skuManuallyEdited) {
                          _skuController.clear();
                        }
                      });

                      if (_skuManuallyEdited &&
                          _skuController.text.trim().isNotEmpty) {
                        setState(() => _checkingSku = true);
                        _checkSku();
                      }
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
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _scheduleGenerate(),
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    prefixIcon: Icon(Icons.inventory_2_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa el nombre del producto';
                    }
                    return null;
                  },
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
                      .map(
                        (c) => DropdownMenuItem<String>(
                      value: c.id,
                      child: Text(
                        c.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) {
                    setState(() {
                      _categoryId = value;
                      // Los campos personalizados dependen de la categoría.
                      _customValues.clear();
                    });
                    _scheduleGenerate(immediate: true);
                  },
                  validator: (v) =>
                  v == null ? 'Selecciona una categoría' : null,
                ),

                // UNIDAD (solo al ver un producto existente; al crear se usa
                // la unidad por defecto)
                if (_onEditMode) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _unitCode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Unidad principal',
                      prefixIcon: Icon(Icons.straighten),
                    ),
                    items: provider.units
                        .map(
                          (ProductUnit u) => DropdownMenuItem<String>(
                        value: u.code,
                        child: Text(u.name),
                      ),
                    )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) {
                      setState(() => _unitCode = value);
                      _scheduleGenerate(immediate: true);
                    },
                    validator: (v) =>
                    v == null ? 'Selecciona una unidad' : null,
                  ),
                ],

                const SizedBox(height: 16),

                // CAMPOS PERSONALIZADOS
                ..._buildCustomFields(provider),

                // SKU (autogenerado, editable)
                TextFormField(
                  controller: _skuController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  onChanged: _onSkuChanged,
                  decoration: InputDecoration(
                    labelText: 'SKU',
                    prefixIcon: const Icon(Icons.tag),
                    helperText:
                    'Se genera automáticamente. Puedes editarlo.',
                    errorText: _skuTaken ? _skuTakenMessage : null,
                    errorStyle: const TextStyle(
                      color: AppTheme.red,
                      fontWeight: FontWeight.w600,
                    ),
                    suffixIcon: (_checkingSku || _generatingSku)
                        ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                        : IconButton(
                      tooltip: 'Regenerar SKU',
                      icon: const Icon(Icons.autorenew),
                      onPressed: _saving ? null : _regenerateSku,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa el SKU o completa nombre y '
                          'categoría';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // CÓDIGO DE BARRAS
                TextFormField(
                  controller: _barcodeController,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Código de barras (opcional)',
                    prefixIcon: const Icon(Icons.qr_code_2),
                    suffixIcon: IconButton(
                      tooltip: 'Escanear',
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: _saving ? null : _scanBarcode,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                //  ADJUNTAR FOTO
                SizedBox (
                  height: 100,
                  child: ElevatedButton (
                    onPressed: () async {
                      final imageFromAttachmentScreen = await Navigator.push (
                          context ,
                          MaterialPageRoute ( builder: (_) => PhotoAttachmentScreen () )
                      ) ;

                      if (!mounted) return;
                      setState(() {
                        _productImage = imageFromAttachmentScreen;
                      });
                    } ,

                    style: ElevatedButton.styleFrom(
                      //backgroundColor: AppTheme.green,
                      //foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.camera_alt_rounded,
                          size: 35,
                        ),
                        SizedBox(width: 8),
                        Text(
                          "Toca para cargar foto"
                          ,style: TextStyle(
                          fontSize: 15,
                        ),
                        ),
                      ],
                    ),
                  ),
                ),

                if ( _productImage != null )
                  SizedBox (
                    height: 150 ,
                    width: 300 ,
                    child : Image.file ( File ( _productImage!.path ) ) ,
                  ) ,

                const SizedBox(height: 28),

                //  GUARDAR PRODUCTO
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
                        : const Text(
                      'Guardar',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

                //  ELIMINAR PRODUCTO (solo modo edición)
                if (_canDelete) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Eliminar producto'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.red,
                        side: const BorderSide(color: AppTheme.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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