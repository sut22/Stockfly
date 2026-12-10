import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/purchase_document_service.dart';
import 'review_purchase_document_screen.dart';

class ImportPurchaseDocumentScreen extends StatefulWidget {
  const ImportPurchaseDocumentScreen({super.key});

  @override
  State<ImportPurchaseDocumentScreen> createState() =>
      _ImportPurchaseDocumentScreenState();
}

class _ImportPurchaseDocumentScreenState
    extends State<ImportPurchaseDocumentScreen> {
  final PurchaseDocumentService _service = PurchaseDocumentService();

  static const Color _navy = Color(0xFF142B49);

  Uint8List? _fileBytes;
  String? _fileName;

  Map<String, dynamic>? _payload;
  Map<String, dynamic>? _importedDetail;

  bool _isReading = false;
  bool _isImporting = false;

  String? _errorMessage;

  PurchaseDocumentImportException? _partialImport;

  bool get _isBusy => _isReading || _isImporting;
  // ==========================================
  // ABRIR FORMULARIO DE REVISIÓN
  // ==========================================

  Future<void> _openReview(String documentId) async {
    if (!mounted) return;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewPurchaseDocumentScreen(documentId: documentId),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      Navigator.pop(context, true);
    }
  }

  // ==========================================
  // RECUPERAR DOCUMENTOS PENDIENTES
  // ==========================================

  Future<void> _showPendingDocuments() async {
    if (_isBusy) return;

    setState(() {
      _isReading = true;
      _errorMessage = null;
    });

    List<Map<String, dynamic>> documents = [];

    try {
      documents = await _service.getPendingDocuments();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
      });

      return;
    } finally {
      if (mounted) {
        setState(() {
          _isReading = false;
        });
      }
    }

    if (!mounted) return;

    final selectedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.65,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Documentos pendientes',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: _navy,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Continúa revisando una cotización '
                    'previamente importada.',
                  ),

                  const SizedBox(height: 16),

                  Expanded(
                    child: documents.isEmpty
                        ? const Center(
                            child: Text('No hay documentos pendientes.'),
                          )
                        : ListView.separated(
                            itemCount: documents.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, index) {
                              final document = documents[index];

                              final validated =
                                  document['status'] == 'validated';

                              return ListTile(
                                leading: Icon(
                                  validated
                                      ? Icons.verified_outlined
                                      : Icons.description_outlined,
                                  color: _navy,
                                  size: 30,
                                ),
                                title: Text(
                                  document['document_number'].toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${document['supplier_name']}\n'
                                  '${_money(document['document_total'])}'
                                  ' · '
                                  '${validated ? 'Validado' : 'Por revisar'}',
                                ),
                                isThreeLine: true,
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () {
                                  Navigator.pop(
                                    context,
                                    document['id'].toString(),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted || selectedId == null) return;

    await _openReview(selectedId);
  }
  // ==========================================
  // SELECCIONAR DOCUMENTO
  // ==========================================

  Future<void> _pickDocument() async {
    if (_isBusy || _partialImport != null) return;

    setState(() {
      _isReading = true;
      _errorMessage = null;
    });

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'pdf'],
      );

      // El usuario canceló la selección.
      if (result.isEmpty) return;

      final file = result.first;

      // Obtener la ruta del archivo.
      final path = file.path;

      if (path == null || path.isEmpty) {
        throw const FormatException(
          'No se pudo obtener la ruta del documento.',
        );
      }

      final localFile = File(path);

      // Verificar que el archivo exista.
      if (!await localFile.exists()) {
        throw const FormatException('No se encontró el archivo seleccionado.');
      }

      // Obtener tamaño real del archivo.
      final fileSize = await localFile.length();

      if (fileSize == 0) {
        throw const FormatException('El documento está vacío.');
      }

      if (fileSize > 20 * 1024 * 1024) {
        throw const FormatException(
          'El documento supera los 20 MB permitidos.',
        );
      }

      // Leer contenido directamente desde la ruta.
      final bytes = await localFile.readAsBytes();

      // Interpretar documento.
      final payload = _service.parseDocument(bytes: bytes, fileName: file.name);

      if (!mounted) return;

      setState(() {
        _fileBytes = bytes;
        _fileName = file.name;
        _payload = payload;
        _importedDetail = null;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _fileBytes = null;
        _fileName = null;
        _payload = null;
        _errorMessage = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isReading = false;
        });
      }
    }
  }

  // ==========================================
  // QUITAR DOCUMENTO
  // ==========================================

  void _removeDocument() {
    if (_isBusy || _partialImport != null) return;

    setState(() {
      _fileBytes = null;
      _fileName = null;
      _payload = null;
      _importedDetail = null;
      _errorMessage = null;
    });
  }

  // ==========================================
  // IMPORTAR DOCUMENTO EN SUPABASE
  // ==========================================

  Future<void> _importDocument() async {
    final bytes = _fileBytes;
    final name = _fileName;
    final payload = _payload;

    if (bytes == null ||
        name == null ||
        payload == null ||
        _isBusy ||
        _partialImport != null ||
        _importedDetail != null) {
      return;
    }

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    String? documentToReview;

    try {
      // 1. Comprobar si el documento ya existe.

      final existing = await _service.findExistingDocument(payload);

      if (!mounted) return;

      if (existing != null) {
        final document = Map<String, dynamic>.from(existing['document'] as Map);

        final status = document['status'].toString();

        if (status == 'converted') {
          throw Exception(
            'Este documento ya fue convertido '
            'en una orden de compra.',
          );
        }

        if (status == 'cancelled') {
          throw Exception('Este documento fue cancelado.');
        }

        final continueReview = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Documento previamente importado'),
            content: Text(
              'La cotización '
              '${document['document_number']} '
              'ya se encuentra registrada.\n\n'
              '¿Deseas continuar con su revisión?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continuar revisión'),
              ),
            ],
          ),
        );

        if (!mounted) return;

        if (continueReview == true) {
          documentToReview = document['id'].toString();
        }
      } else {
        // 2. Importar únicamente si no existe.

        final detail = await _service.importDocument(
          bytes: bytes,
          fileName: name,
        );

        if (!mounted) return;

        final document = Map<String, dynamic>.from(detail['document'] as Map);

        setState(() {
          _importedDetail = detail;
        });

        documentToReview = document['id'].toString();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Documento importado correctamente.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on PurchaseDocumentImportException catch (error) {
      if (!mounted) return;

      setState(() {
        _partialImport = error;
        _errorMessage =
            '${error.message}\n'
            'Documento registrado: ${error.documentId}';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isImporting = false;
        });
      }
    }

    if (!mounted || documentToReview == null) return;

    await _openReview(documentToReview);
  }

  // ==========================================
  // FORMATO MONETARIO
  // ==========================================

  String _money(dynamic value) {
    final amount = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());

    if (amount == null) return '—';

    return 'S/ ${amount.toStringAsFixed(2)}';
  }

  String _quantity(dynamic value) {
    final amount = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());

    if (amount == null) return '—';

    if (amount == amount.truncateToDouble()) {
      return amount.toInt().toString();
    }

    return amount.toString();
  }

  // ==========================================
  // TARJETA GENERAL
  // ==========================================

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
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
                Icon(icon, color: _navy, size: 22),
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

  // ==========================================
  // SELECTOR DE ARCHIVO
  // ==========================================

  Widget _buildFileSelector() {
    return InkWell(
      onTap: _isBusy || _partialImport != null || _importedDetail != null
          ? null
          : _pickDocument,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade400),
        ),
        child: Column(
          children: [
            if (_isReading)
              const CircularProgressIndicator(color: _navy)
            else
              const Icon(Icons.upload_file_outlined, size: 48, color: _navy),
            const SizedBox(height: 14),
            Text(
              _isReading
                  ? 'Interpretando documento...'
                  : 'Seleccionar documento',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: _navy,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Excel (.xlsx) o PDF (.pdf)',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Tamaño máximo: 20 MB',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // ARCHIVO SELECCIONADO
  // ==========================================

  Widget _buildSelectedFile() {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: const Icon(Icons.task_outlined, color: Colors.green, size: 34),
        title: Text(
          _fileName ?? '',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: const Text(
          'Documento interpretado',
          style: TextStyle(color: Colors.green),
        ),
        trailing: IconButton(
          onPressed:
              _isBusy || _partialImport != null || _importedDetail != null
              ? null
              : _removeDocument,
          icon: const Icon(Icons.close),
        ),
      ),
    );
  }

  // ==========================================
  // CAMPO DE INFORMACIÓN
  // ==========================================

  Widget _infoField(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Text(
              value?.toString() ?? '—',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // INFORMACIÓN GENERAL
  // ==========================================

  Widget _buildDocumentInformation() {
    final payload = _payload!;

    final supplier = Map<String, dynamic>.from(payload['supplier'] as Map);

    return _section(
      title: 'Información del documento',
      icon: Icons.description_outlined,
      child: Column(
        children: [
          _infoField('Proveedor', supplier['name']),
          _infoField('RUC', supplier['ruc']),
          _infoField('Número de cotización', payload['document_number']),
          _infoField('Fecha de emisión', payload['issue_date']),
          _infoField('Moneda', payload['currency_code']),
          _infoField('Almacén de destino', payload['warehouse_name']),
        ],
      ),
    );
  }

  // ==========================================
  // PRODUCTOS EXTRAÍDOS
  // ==========================================

  Widget _buildProducts() {
    final payload = _payload!;

    final items = List<Map<String, dynamic>>.from(payload['items'] as List);

    return _section(
      title: 'Productos extraídos (${items.length})',
      icon: Icons.inventory_2_outlined,
      child: Column(
        children: [
          ...items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _navy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.inventory_2_outlined, color: _navy),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['product_name'].toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'SKU: ${item['reference_sku']}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Unidad: ${item['unit_code']}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${_quantity(item['quantity'])}'
                          ' × ${_money(item['unit_cost'])}',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _money(item['subtotal']),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total del documento',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                _money(payload['total']),
                style: const TextStyle(
                  color: _navy,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // MENSAJE DE ERROR
  // ==========================================

  Widget _buildError() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage ?? '',
              style: TextStyle(color: Colors.red.shade800),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // RESULTADO DE IMPORTACIÓN
  // ==========================================

  Widget _buildImportResult() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.green),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Documento registrado',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'El archivo original fue guardado y '
            'Supabase devolvió el detalle del documento.',
          ),
          const SizedBox(height: 8),
          const Text(
            'La orden de compra todavía no ha sido '
            'generada. Los productos requieren revisión.',
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () {
                      final document = Map<String, dynamic>.from(
                        _importedDetail!['document'] as Map,
                      );

                      _openReview(document['id'].toString());
                    },
              icon: const Icon(Icons.edit_document),
              label: const Text('Continuar revisión'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _navy,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // INTERFAZ PRINCIPAL
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isBusy,
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: const Text('Importar documento'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Importar orden de compra',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Selecciona una cotización para '
                  'completar automáticamente los datos '
                  'de tu orden de compra.',
                  style: TextStyle(color: Colors.grey.shade700, height: 1.5),
                ),
                const SizedBox(height: 24),

                _buildFileSelector(),

                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _showPendingDocuments,
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('Documentos pendientes'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _navy,
                      side: const BorderSide(color: _navy),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                if (_errorMessage != null) _buildError(),

                if (_fileName != null) ...[
                  _buildSelectedFile(),
                  const SizedBox(height: 16),
                ],

                if (_payload != null) ...[
                  _buildDocumentInformation(),
                  _buildProducts(),
                ],

                if (_importedDetail != null) _buildImportResult(),

                if (_payload != null &&
                    _importedDetail == null &&
                    _partialImport == null)
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _isBusy ? null : _importDocument,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _navy,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isImporting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        _isImporting
                            ? 'Importando documento...'
                            : 'Importar y revisar productos',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
