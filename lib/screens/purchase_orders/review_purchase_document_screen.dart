import 'package:flutter/material.dart';

import '../../services/purchase_document_service.dart';

class ReviewPurchaseDocumentScreen extends StatefulWidget {
  final String documentId;

  const ReviewPurchaseDocumentScreen({super.key, required this.documentId});

  @override
  State<ReviewPurchaseDocumentScreen> createState() =>
      _ReviewPurchaseDocumentScreenState();
}

class _ReviewPurchaseDocumentScreenState
    extends State<ReviewPurchaseDocumentScreen> {
  final PurchaseDocumentService _service = PurchaseDocumentService();

  static const Color _navy = Color(0xFF142B49);

  Map<String, dynamic>? _detail;

  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _warehouses = [];

  final List<_PurchaseItemDraft> _items = [];

  final TextEditingController _numberController = TextEditingController();

  final TextEditingController _dateController = TextEditingController();

  final TextEditingController _totalController = TextEditingController();

  final TextEditingController _notesController = TextEditingController();

  String? _supplierId;
  String? _warehouseId;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _totalConfirmed = false;

  String? _error;

  Map<String, dynamic> get _document =>
      Map<String, dynamic>.from(_detail?['document'] as Map? ?? {});

  String get _status => _document['status']?.toString() ?? '';

  String get _updatedAt => _document['updated_at'].toString();

  bool get _canEdit => _status == 'imported' || _status == 'needs_review';

  bool get _isValidated => _status == 'validated';

  bool get _isConverted => _status == 'converted';

  bool get _busy => _isLoading || _isSaving;

  double? _parseNumber(String value) {
    final number = double.tryParse(value.trim().replaceAll(',', '.'));

    if (number == null || !number.isFinite) {
      return null;
    }

    return number;
  }

  String _money(num value) => 'S/ ${value.toStringAsFixed(2)}';

  double get _calculatedTotal {
    return _items.fold<double>(0, (total, item) {
      final quantity = _parseNumber(item.quantity.text) ?? 0;

      final cost = _parseNumber(item.cost.text) ?? 0;

      final subtotal = (quantity * cost * 100).roundToDouble() / 100;

      return total + subtotal;
    });
  }

  double get _documentTotal => _parseNumber(_totalController.text) ?? 0;

  double get _difference => _calculatedTotal - _documentTotal;

  bool get _allConfirmed =>
      _items.isNotEmpty && _items.every((item) => item.confirmed);

  @override
  void initState() {
    super.initState();
    _loadDocument();
  }

  @override
  void dispose() {
    _numberController.dispose();
    _dateController.dispose();
    _totalController.dispose();
    _notesController.dispose();

    for (final item in _items) {
      item.dispose();
    }

    super.dispose();
  }

  // ==========================================
  // CARGAR DOCUMENTO
  // ==========================================

  Future<void> _loadDocument() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final detail = await _service.getDocumentDetail(widget.documentId);

      final products = await _service.getProducts();
      final suppliers = await _service.getSuppliers();
      final warehouses = await _service.getWarehouses();

      if (!mounted) return;

      final document = Map<String, dynamic>.from(detail['document'] as Map);

      final rows = List<Map<String, dynamic>>.from(detail['items'] as List);

      for (final item in _items) {
        item.dispose();
      }

      setState(() {
        _detail = detail;

        _products = products;
        _suppliers = suppliers;
        _warehouses = warehouses;

        _supplierId = document['supplier_id']?.toString();

        _warehouseId = document['warehouse_id']?.toString();

        _numberController.text = document['document_number']?.toString() ?? '';

        _dateController.text = document['issue_date']?.toString() ?? '';

        _totalController.text = document['document_total']?.toString() ?? '';

        _notesController.text = document['notes']?.toString() ?? '';

        _items.clear();

        _items.addAll(rows.map((row) => _PurchaseItemDraft.fromMap(row)));

        _totalConfirmed =
            document['status'] == 'validated' ||
            document['status'] == 'converted';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ==========================================
  // MOSTRAR MENSAJES
  // ==========================================

  void _showMessage(String message, {bool success = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  // ==========================================
  // VALIDAR CAMPOS LOCALES
  // ==========================================

  void _checkFields({required bool requireConfirmation}) {
    if (_supplierId == null || _warehouseId == null) {
      throw const FormatException('Selecciona proveedor y almacén.');
    }

    if (_numberController.text.trim().isEmpty) {
      throw const FormatException('Ingresa el número del documento.');
    }

    final dateText = _dateController.text.trim();
    final date = DateTime.tryParse(dateText);

    if (date == null ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateText) ||
        date.toIso8601String().substring(0, 10) != dateText) {
      throw const FormatException('Ingresa una fecha válida: AAAA-MM-DD.');
    }

    final total = _parseNumber(_totalController.text);

    if (total == null || total < 0) {
      throw const FormatException('El total del documento no es válido.');
    }

    if (_items.isEmpty) {
      throw const FormatException('El documento no contiene productos.');
    }

    for (final item in _items) {
      final quantity = _parseNumber(item.quantity.text);

      final cost = _parseNumber(item.cost.text);

      if (item.productId == null) {
        throw FormatException('Selecciona un producto para ${item.rawName}.');
      }

      if (quantity == null || quantity <= 0) {
        throw FormatException('Cantidad inválida: ${item.rawName}.');
      }

      if (cost == null || cost < 0) {
        throw FormatException('Costo inválido: ${item.rawName}.');
      }

      if (requireConfirmation) {
        if (item.supplierSku.text.trim().isEmpty) {
          throw FormatException('Confirma el SKU de ${item.rawName}.');
        }

        if (!item.confirmed) {
          throw FormatException('Confirma el producto ${item.rawName}.');
        }
      }
    }

    if (requireConfirmation) {
      if (!_totalConfirmed) {
        throw const FormatException('Debes confirmar el total del documento.');
      }

      if (_difference.abs() >= 0.005) {
        throw const FormatException(
          'El total calculado no coincide con el documento.',
        );
      }
    }
  }

  // ==========================================
  // GUARDAR CABECERA Y PRODUCTOS
  // ==========================================

  Future<void> _persistChanges() async {
    final document = _document;

    final headerChanged =
        _supplierId != document['supplier_id'] ||
        _warehouseId != document['warehouse_id'] ||
        _numberController.text.trim() != document['document_number'] ||
        _dateController.text.trim() != document['issue_date'] ||
        _documentTotal != (document['document_total'] as num?)?.toDouble() ||
        _notesController.text.trim() != (document['notes']?.toString() ?? '');

    if (headerChanged) {
      _detail = await _service.updateDocumentHeader(
        documentId: widget.documentId,
        expectedUpdatedAt: _updatedAt,
        supplierId: _supplierId!,
        warehouseId: _warehouseId!,
        documentType: document['document_type'].toString(),
        documentNumber: _numberController.text.trim(),
        issueDate: _dateController.text.trim(),
        documentTotal: _documentTotal,
        notes: _notesController.text.trim(),
      );
    }

    // Cada actualización utiliza el updated_at
    // devuelto por la operación anterior.

    for (final item in _items) {
      _detail = await _service.updateDocumentItem(
        documentId: widget.documentId,
        itemId: item.id,
        expectedUpdatedAt: _updatedAt,
        productId: item.productId!,
        quantity: _parseNumber(item.quantity.text)!,
        unitCost: _parseNumber(item.cost.text)!,
        supplierSku: item.supplierSku.text.trim(),
        productConfirmed: item.confirmed,
        supplierConfirmed: item.confirmed,
        supplierSkuConfirmed:
            item.confirmed && item.supplierSku.text.trim().isNotEmpty,
      );
    }
  }

  // ==========================================
  // GUARDAR BORRADOR
  // ==========================================

  Future<void> _saveDraft() async {
    if (_busy || !_canEdit) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      _checkFields(requireConfirmation: false);

      await _persistChanges();

      if (!mounted) return;

      _showMessage('Cambios guardados correctamente.', success: true);

      await _loadDocument();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ==========================================
  // VALIDAR DOCUMENTO
  // ==========================================

  Future<void> _validateDocument() async {
    if (_busy || !_canEdit) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      _checkFields(requireConfirmation: true);

      await _persistChanges();

      _detail = await _service.validateDocument(
        documentId: widget.documentId,
        expectedUpdatedAt: _updatedAt,
        totalConfirmed: true,
      );

      if (!mounted) return;

      if (_status == 'validated') {
        _showMessage('Documento validado correctamente.', success: true);

        await _loadDocument();
      } else {
        final errors = _document['validation_errors'];

        setState(() {
          _error = 'El documento requiere revisión.\n$errors';
        });
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ==========================================
  // GENERAR ORDEN DE COMPRA
  // ==========================================

  Future<void> _generateOrder() async {
    if (_busy || !_isValidated) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Generar orden de compra'),
        content: Text(
          'Se generará una orden pendiente por '
          '${_money(_documentTotal)}.\n\n'
          'El inventario se actualizará cuando '
          'se registre la recepción.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Generar orden'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final result = await _service.convertToPurchaseOrder(
        documentId: widget.documentId,
        expectedUpdatedAt: _updatedAt,
      );

      if (!mounted) return;

      final orderId = result['purchase_order_id'].toString();

      _showMessage('Orden generada: ${orderId.substring(0, 8)}', success: true);

      setState(() {
        _isSaving = false;
      });

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ==========================================
  // INVALIDAR CONFIRMACIONES
  // ==========================================

  void _invalidateItem(_PurchaseItemDraft item) {
    setState(() {
      item.confirmed = false;
      _totalConfirmed = false;
    });
  }

  // ==========================================
  // COMPONENTES DE INTERFAZ
  // ==========================================

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: _navy),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    bool numeric = false,
    bool enabled = true,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        enabled: enabled && !_busy && _canEdit,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String? selectedId,
    required List<Map<String, dynamic>> options,
    required ValueChanged<String?> onChanged,
    bool showSku = false,
  }) {
    final exists = options.any((item) => item['id'].toString() == selectedId);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label-$selectedId'),
        initialValue: exists ? selectedId : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        items: options.map((item) {
          final name = item['name'].toString();

          return DropdownMenuItem<String>(
            value: item['id'].toString(),
            child: Text(
              showSku ? '$name (${item['sku']})' : name,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }).toList(),
        onChanged: _busy || !_canEdit ? null : onChanged,
      ),
    );
  }

  // ==========================================
  // CABECERA DEL DOCUMENTO
  // ==========================================

  Widget _buildHeader() {
    return _section(
      title: 'Información del documento',
      icon: Icons.description_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _status == 'validated'
                ? 'Documento validado'
                : _isConverted
                ? 'Orden generada'
                : 'Pendiente de revisión',
            style: TextStyle(
              color: _isValidated || _isConverted
                  ? Colors.green
                  : Colors.orange.shade800,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),

          _field(label: 'Número de documento', controller: _numberController),

          _field(
            label: 'Fecha de emisión (AAAA-MM-DD)',
            controller: _dateController,
          ),

          _dropdown(
            label: 'Proveedor',
            selectedId: _supplierId,
            options: _suppliers,
            onChanged: (value) {
              setState(() {
                _supplierId = value;

                for (final item in _items) {
                  item.confirmed = false;
                  item.supplierSku.clear();
                }

                _totalConfirmed = false;
              });
            },
          ),

          _dropdown(
            label: 'Almacén de destino',
            selectedId: _warehouseId,
            options: _warehouses,
            onChanged: (value) {
              setState(() {
                _warehouseId = value;
              });
            },
          ),

          _field(label: 'Observaciones', controller: _notesController),

          Text(
            'Archivo: '
            '${_document['original_file_name'] ?? '—'}',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TARJETA DE PRODUCTO
  // ==========================================

  Widget _buildItem(_PurchaseItemDraft item) {
    final quantity = _parseNumber(item.quantity.text) ?? 0;

    final cost = _parseNumber(item.cost.text) ?? 0;

    final subtotal = (quantity * cost * 100).roundToDouble() / 100;

    return _section(
      title: item.rawName,
      icon: Icons.inventory_2_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SKU del documento: ${item.rawSku}',
            style: TextStyle(color: Colors.grey.shade700),
          ),

          const SizedBox(height: 8),

          Text(
            item.productId != null
                ? 'Producto identificado'
                : 'Producto pendiente de identificar',
            style: TextStyle(
              color: item.productId != null ? Colors.green : Colors.orange,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 14),

          _dropdown(
            label: 'Producto del catálogo',
            selectedId: item.productId,
            options: _products,
            showSku: true,
            onChanged: (value) {
              setState(() {
                item.productId = value;
                item.confirmed = false;
                item.supplierSku.clear();
                _totalConfirmed = false;
              });
            },
          ),

          _field(
            label: 'SKU del proveedor',
            controller: item.supplierSku,
            onChanged: (_) => _invalidateItem(item),
          ),

          const Text(
            'Verifica que el SKU corresponda '
            'realmente al proveedor seleccionado.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),

          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: _field(
                  label: 'Cantidad',
                  controller: item.quantity,
                  numeric: true,
                  onChanged: (_) => _invalidateItem(item),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  label: 'Costo unitario (S/)',
                  controller: item.cost,
                  numeric: true,
                  onChanged: (_) => _invalidateItem(item),
                ),
              ),
            ],
          ),

          if (item.currentSupplierCost != null)
            Text(
              'Costo anterior del proveedor: '
              '${_money(item.currentSupplierCost!)}',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),

          const SizedBox(height: 12),

          Row(
            children: [
              const Expanded(
                child: Text(
                  'Subtotal',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                _money(subtotal),
                style: const TextStyle(
                  color: _navy,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const Divider(),

          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: _navy,
            title: const Text(
              'Confirmar producto, proveedor y SKU',
              style: TextStyle(fontSize: 13),
            ),
            value: item.confirmed,
            onChanged: !_canEdit || _busy
                ? null
                : (value) {
                    setState(() {
                      item.confirmed = value ?? false;
                    });
                  },
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RESUMEN DE TOTALES
  // ==========================================

  Widget _buildTotals() {
    return _section(
      title: 'Resumen de la cotización',
      icon: Icons.calculate_outlined,
      child: Column(
        children: [
          _field(
            label: 'Total del documento (S/)',
            controller: _totalController,
            numeric: true,
            onChanged: (_) {
              setState(() {
                _totalConfirmed = false;
              });
            },
          ),

          Row(
            children: [
              const Expanded(child: Text('Total calculado')),
              Text(
                _money(_calculatedTotal),
                style: const TextStyle(
                  fontSize: 22,
                  color: _navy,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              const Expanded(child: Text('Diferencia')),
              Text(
                _money(_difference),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _difference.abs() < 0.005 ? Colors.green : Colors.red,
                ),
              ),
            ],
          ),

          const Divider(),

          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: _navy,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Confirmo el total del documento'),
            value: _totalConfirmed,
            onChanged: !_canEdit || _busy
                ? null
                : (value) {
                    setState(() {
                      _totalConfirmed = value ?? false;
                    });
                  },
          ),
        ],
      ),
    );
  }

  // ==========================================
  // BOTONES DE ACCIÓN
  // ==========================================

  Widget _buildActions() {
    if (_isConverted) {
      return const Center(
        child: Text(
          'Este documento ya tiene una orden de compra.',
          style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
        ),
      );
    }

    if (_isValidated) {
      return SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: _busy ? null : _generateOrder,
          icon: const Icon(Icons.shopping_cart_checkout),
          label: const Text('Generar orden de compra'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _navy,
            foregroundColor: Colors.white,
          ),
        ),
      );
    }

    if (!_canEdit) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        Text(
          '${_items.where((item) => item.confirmed).length}'
          ' de ${_items.length} productos confirmados',
          style: TextStyle(color: Colors.grey.shade700),
        ),

        const SizedBox(height: 12),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _saveDraft,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar borrador'),
          ),
        ),

        const SizedBox(height: 12),

        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton.icon(
            onPressed:
                _busy ||
                    !_allConfirmed ||
                    !_totalConfirmed ||
                    _difference.abs() >= 0.005
                ? null
                : _validateDocument,
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Validar documento'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _navy,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // INTERFAZ PRINCIPAL
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: const Text('Revisar documento'),
          actions: [
            IconButton(
              tooltip: 'Recargar documento',
              onPressed: _busy
                  ? null
                  : () async {
                      final reload = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Recargar documento'),
                          content: const Text(
                            'Los cambios locales no '
                            'guardados se perderán.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Cancelar'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Recargar'),
                            ),
                          ],
                        ),
                      );

                      if (!mounted || reload != true) {
                        return;
                      }

                      await _loadDocument();
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: _navy))
            : SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_isSaving)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(),
                        ),

                      if (_error != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _error!,
                            style: TextStyle(color: Colors.red.shade800),
                          ),
                        ),

                      if (_detail != null) ...[
                        const Text(
                          'Revisar orden de compra',
                          style: TextStyle(
                            color: _navy,
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 8),

                        const Text(
                          'Verifica los datos extraídos '
                          'antes de generar la orden.',
                        ),

                        const SizedBox(height: 24),

                        _buildHeader(),

                        Text(
                          'Productos (${_items.length})',
                          style: const TextStyle(
                            fontSize: 19,
                            color: _navy,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 12),

                        ..._items.map(_buildItem),

                        _buildTotals(),

                        _buildActions(),

                        const SizedBox(height: 24),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

// ==========================================
// MODELO EDITABLE DE PRODUCTO
// ==========================================

class _PurchaseItemDraft {
  final String id;
  final String rawName;
  final String rawSku;

  String? productId;

  final TextEditingController quantity;
  final TextEditingController cost;
  final TextEditingController supplierSku;

  final double? currentSupplierCost;

  bool confirmed;

  _PurchaseItemDraft({
    required this.id,
    required this.rawName,
    required this.rawSku,
    required this.productId,
    required this.quantity,
    required this.cost,
    required this.supplierSku,
    required this.currentSupplierCost,
    required this.confirmed,
  });

  factory _PurchaseItemDraft.fromMap(Map<String, dynamic> map) {
    final suggestedSku =
        map['supplier_sku'] ??
        map['current_supplier_sku'] ??
        map['raw_supplier_sku'] ??
        map['reference_supplier_sku'] ??
        '';

    return _PurchaseItemDraft(
      id: map['id'].toString(),
      rawName:
          map['raw_product_name']?.toString() ??
          map['product_name']?.toString() ??
          'Producto',
      rawSku: map['raw_sku']?.toString() ?? '—',
      productId: map['product_id']?.toString(),
      quantity: TextEditingController(text: map['quantity']?.toString() ?? ''),
      cost: TextEditingController(text: map['unit_cost']?.toString() ?? ''),
      supplierSku: TextEditingController(text: suggestedSku.toString()),
      currentSupplierCost: double.tryParse(
        map['current_supplier_unit_cost'].toString(),
      ),
      confirmed:
          map['validation_status'] == 'validated' &&
          map['supplier_confirmed'] == true &&
          map['supplier_sku_confirmed'] == true,
    );
  }

  void dispose() {
    quantity.dispose();
    cost.dispose();
    supplierSku.dispose();
  }
}
