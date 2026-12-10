import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';

enum ReportExportFormat { pdf, excel }

class ReportExportButton extends StatefulWidget {
  final String reportTitle;
  final String Function(String extension) fileNameBuilder;
  final Future<Uint8List> Function() generatePdf;
  final Uint8List Function() generateExcel;
  final bool enabled;

  const ReportExportButton({
    super.key,
    required this.reportTitle,
    required this.fileNameBuilder,
    required this.generatePdf,
    required this.generateExcel,
    this.enabled = true,
  });

  @override
  State<ReportExportButton> createState() => _ReportExportButtonState();
}

class _ReportExportButtonState extends State<ReportExportButton> {
  bool _isExporting = false;

  // ============================================
  // MENÚ DE EXPORTACIÓN
  // ============================================

  Future<void> _showExportOptions() async {
    if (_isExporting || !widget.enabled) return;

    final format = await showModalBottomSheet<ReportExportFormat>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,

      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),

      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),

            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                const Text(
                  'Exportar reporte',
                  style: TextStyle(
                    color: AppTheme.navy,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 6),

                const Text(
                  'Selecciona el formato del documento.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),

                const SizedBox(height: 16),

                _buildOption(
                  title: 'Exportar PDF',
                  description: 'Visualizar, imprimir y compartir.',
                  icon: Icons.picture_as_pdf_outlined,
                  color: Colors.red.shade700,
                  onTap: () {
                    Navigator.pop(sheetContext, ReportExportFormat.pdf);
                  },
                ),

                const Divider(),

                _buildOption(
                  title: 'Exportar Excel',
                  description: 'Compartir archivo editable XLSX.',
                  icon: Icons.table_chart_outlined,
                  color: Colors.green.shade700,
                  onTap: () {
                    Navigator.pop(sheetContext, ReportExportFormat.excel);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || format == null) return;

    await _export(format);
  }

  // ============================================
  // OPCIÓN DE EXPORTACIÓN
  // ============================================

  Widget _buildOption({
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),

      leading: Container(
        width: 48,
        height: 48,

        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),

        child: Icon(icon, color: color, size: 26),
      ),

      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: AppTheme.navy,
        ),
      ),

      subtitle: Text(description, style: const TextStyle(fontSize: 12)),

      trailing: const Icon(Icons.chevron_right),

      onTap: onTap,
    );
  }

  // ============================================
  // GENERACIÓN DEL DOCUMENTO
  // ============================================

  Future<void> _export(ReportExportFormat format) async {
    if (_isExporting) return;

    setState(() => _isExporting = true);

    try {
      if (format == ReportExportFormat.pdf) {
        await _exportPdf();
      } else {
        await _exportExcel();
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo exportar el reporte: $error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  // ============================================
  // EXPORTACIÓN PDF
  // ============================================

  Future<void> _exportPdf() async {
    final fileName = widget.fileNameBuilder('pdf');
    final reportTitle = widget.reportTitle;

    final bytes = await widget.generatePdf();

    if (bytes.isEmpty) {
      throw Exception('El documento PDF está vacío.');
    }

    if (!mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReportPdfPreviewScreen(
          title: reportTitle,
          fileName: fileName,
          bytes: bytes,
        ),
      ),
    );
  }

  // ============================================
  // EXPORTACIÓN EXCEL
  // ============================================

  Future<void> _exportExcel() async {
    final fileName = widget.fileNameBuilder('xlsx');

    final bytes = widget.generateExcel();

    if (bytes.isEmpty) {
      throw Exception('El documento Excel está vacío.');
    }

    if (!mounted) return;

    final renderObject = context.findRenderObject();

    final shareOrigin = renderObject is RenderBox
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;

    await SharePlus.instance.share(
      ShareParams(
        subject: widget.reportTitle,

        files: [
          XFile.fromData(
            bytes,
            name: fileName,
            mimeType:
                'application/vnd.openxmlformats-'
                'officedocument.spreadsheetml.sheet',
          ),
        ],

        fileNameOverrides: [fileName],
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  // ============================================
  // BOTÓN PRINCIPAL
  // ============================================

  @override
  Widget build(BuildContext context) {
    if (_isExporting) {
      return const Padding(
        padding: EdgeInsets.all(14),

        child: SizedBox(
          width: 20,
          height: 20,

          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    return IconButton(
      tooltip: 'Exportar reporte',
      icon: const Icon(Icons.file_download_outlined),

      onPressed: widget.enabled ? _showExportOptions : null,
    );
  }
}

// ============================================
// PANTALLA DE VISTA PREVIA PDF
// ============================================

class ReportPdfPreviewScreen extends StatelessWidget {
  final String title;
  final String fileName;
  final Uint8List bytes;

  const ReportPdfPreviewScreen({
    super.key,
    required this.title,
    required this.fileName,
    required this.bytes,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,

      appBar: AppBar(
        title: Text(title),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),

      body: PdfPreview(
        build: (_) async => bytes,

        pdfFileName: fileName,

        allowPrinting: true,
        allowSharing: true,

        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,

        maxPageWidth: 900,
      ),
    );
  }
}
