import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../core/theme/app_theme.dart';
import '../../services/purchase_document_service.dart';
import '../../services/purchase_document_parser.dart';

class PurchaseDocumentViewerScreen extends StatefulWidget {
  final String filePath;
  final String fileName;
  final String sourceFormat;

  const PurchaseDocumentViewerScreen({
    super.key,
    required this.filePath,
    required this.fileName,
    required this.sourceFormat,
  });

  @override
  State<PurchaseDocumentViewerScreen> createState() =>
      _PurchaseDocumentViewerScreenState();
}

class _PurchaseDocumentViewerScreenState
    extends State<PurchaseDocumentViewerScreen> {
  final PurchaseDocumentService _service = PurchaseDocumentService();

  final PurchaseDocumentParser _parser = PurchaseDocumentParser();

  final PdfViewerController _pdfController = PdfViewerController();

  Uint8List? _bytes;

  Map<String, List<List<String>>> _sheets = {};

  String? _selectedSheet;
  String? _error;

  bool _isLoading = true;
  bool _isSharing = false;

  int _currentPage = 1;
  int _totalPages = 0;

  bool get _isPdf => widget.sourceFormat.toLowerCase() == 'pdf';

  bool get _isExcel => widget.sourceFormat.toLowerCase() == 'xlsx';

  @override
  void initState() {
    super.initState();
    _loadDocument();
  }

  @override
  void dispose() {
    _pdfController.dispose();
    super.dispose();
  }

  // ==========================================
  // DESCARGAR ARCHIVO PRIVADO
  // ==========================================

  Future<void> _loadDocument() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _bytes = null;
    });

    try {
      final bytes = await _service.downloadOriginalFile(widget.filePath);

      if (bytes.isEmpty) {
        throw const FormatException('El archivo original está vacío.');
      }

      Map<String, List<List<String>>> sheets = {};

      if (_isExcel) {
        sheets = _parser.extractExcel(bytes);

        if (sheets.isEmpty) {
          throw const FormatException(
            'El archivo no contiene hojas disponibles.',
          );
        }
      } else if (!_isPdf) {
        throw const FormatException(
          'El formato del documento no es compatible.',
        );
      }

      if (!mounted) return;

      setState(() {
        _bytes = bytes;
        _sheets = sheets;

        _selectedSheet = sheets.isNotEmpty ? sheets.keys.first : null;

        _currentPage = 1;
        _totalPages = 0;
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
  // COMPARTIR ARCHIVO ORIGINAL
  // ==========================================

  Future<void> _shareDocument() async {
    final bytes = _bytes;

    if (bytes == null || _isSharing) return;

    setState(() {
      _isSharing = true;
    });

    try {
      final mimeType = _isPdf
          ? 'application/pdf'
          : 'application/vnd.openxmlformats-officedocument'
                '.spreadsheetml.sheet';

      final box = context.findRenderObject() as RenderBox?;

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: mimeType, name: widget.fileName),
          ],
          fileNameOverrides: [widget.fileName],
          subject: widget.fileName,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo compartir el documento: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
  }

  // ==========================================
  // VISOR PDF
  // ==========================================

  Widget _buildPdfViewer() {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Página anterior',
                onPressed: _currentPage > 1
                    ? () => _pdfController.previousPage()
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),

              Text(
                _totalPages == 0
                    ? 'Cargando páginas...'
                    : 'Página $_currentPage de $_totalPages',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),

              IconButton(
                tooltip: 'Página siguiente',
                onPressed: _currentPage < _totalPages
                    ? () => _pdfController.nextPage()
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),

        Expanded(
          child: SfPdfViewer.memory(
            _bytes!,
            controller: _pdfController,
            enableDoubleTapZooming: true,
            enableTextSelection: true,
            canShowScrollHead: true,
            canShowScrollStatus: true,

            onDocumentLoaded: (details) {
              if (!mounted) return;

              setState(() {
                _totalPages = details.document.pages.count;
              });
            },

            onPageChanged: (details) {
              if (!mounted) return;

              setState(() {
                _currentPage = details.newPageNumber;
              });
            },

            onDocumentLoadFailed: (details) {
              if (!mounted) return;

              setState(() {
                _error = '${details.error}\n${details.description}';
              });
            },
          ),
        ),
      ],
    );
  }

  // ==========================================
  // VISOR EXCEL
  // ==========================================

  Widget _buildExcelViewer() {
    final rows = _sheets[_selectedSheet] ?? [];

    if (rows.isEmpty) {
      return const Center(child: Text('Esta hoja no contiene información.'));
    }

    final columnCount = rows.fold<int>(
      0,
      (maximum, row) => row.length > maximum ? row.length : maximum,
    );

    if (columnCount == 0) {
      return const Center(child: Text('No hay celdas disponibles.'));
    }

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String>(
            key: ValueKey(_selectedSheet),
            initialValue: _selectedSheet,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Hoja del documento',
              prefixIcon: Icon(Icons.table_chart_outlined),
              border: OutlineInputBorder(),
            ),
            items: _sheets.keys.map((sheet) {
              return DropdownMenuItem<String>(value: sheet, child: Text(sheet));
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedSheet = value;
              });
            },
          ),
        ),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: Colors.blue.shade50,
          child: const Text(
            'Vista de datos del archivo Excel. '
            'El archivo original conserva su formato.',
            style: TextStyle(fontSize: 12),
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStatePropertyAll(Colors.grey.shade200),
                border: TableBorder.all(color: Colors.grey.shade300),
                columns: [
                  const DataColumn(label: Text('#')),

                  for (int i = 0; i < columnCount; i++)
                    DataColumn(label: Text(_columnName(i))),
                ],

                rows: [
                  for (int rowIndex = 0; rowIndex < rows.length; rowIndex++)
                    DataRow(
                      cells: [
                        DataCell(Text('${rowIndex + 1}')),

                        for (int col = 0; col < columnCount; col++)
                          DataCell(
                            Text(
                              col < rows[rowIndex].length
                                  ? rows[rowIndex][col]
                                  : '',
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _columnName(int index) {
    var number = index + 1;
    var result = '';

    while (number > 0) {
      number--;

      result = String.fromCharCode(65 + number % 26) + result;

      number ~/= 26;
    }

    return result;
  }

  // ==========================================
  // MENSAJE DE ERROR
  // ==========================================

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),

            const SizedBox(height: 16),

            const Text(
              'No se pudo abrir el documento',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Text(_error ?? '', textAlign: TextAlign.center),

            const SizedBox(height: 20),

            ElevatedButton.icon(
              onPressed: _loadDocument,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // INTERFAZ PRINCIPAL
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,

      appBar: AppBar(
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,

        title: const Text('Documento original'),

        actions: [
          IconButton(
            tooltip: 'Compartir archivo',
            onPressed: _bytes == null || _isLoading || _isSharing
                ? null
                : _shareDocument,

            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),

      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.all(16),

              child: Row(
                children: [
                  Icon(
                    _isPdf
                        ? Icons.picture_as_pdf_outlined
                        : Icons.table_chart_outlined,
                    color: _isPdf ? Colors.red : Colors.green,
                    size: 32,
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.fileName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),

                        const SizedBox(height: 4),

                        const Text(
                          'Archivo original de la compra',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _buildError()
                  : _bytes == null
                  ? const Center(child: Text('Archivo no disponible.'))
                  : _isPdf
                  ? _buildPdfViewer()
                  : _buildExcelViewer(),
            ),
          ],
        ),
      ),
    );
  }
}
