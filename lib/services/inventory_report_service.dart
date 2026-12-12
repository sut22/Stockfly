import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../models/inventory_dashboard_model.dart';

class InventoryReportService {
  static const PdfColor _navy = PdfColor.fromInt(0xFF142B49);
  static const PdfColor _light = PdfColor.fromInt(0xFFF0F4F8);

  // ============================================
  // FORMATOS GENERALES
  // ============================================

  String _date(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  String _generatedAt() {
    final peru = DateTime.now().toUtc().subtract(const Duration(hours: 5));

    final hour = peru.hour.toString().padLeft(2, '0');
    final minute = peru.minute.toString().padLeft(2, '0');

    return '${_date(peru)} $hour:$minute (Perú)';
  }

  String _money(double? value) {
    if (value == null || !value.isFinite) {
      return 'N/D';
    }

    return 'S/ ${value.toStringAsFixed(2)}';
  }

  String _unit(String value) {
    return value == 'UNIDAD' ? 'UND' : value;
  }

  String _formatCell(Object? value) {
    if (value == null) return 'N/D';

    if (value is num) {
      if (!value.isFinite) return 'N/D';

      return value
          .toStringAsFixed(3)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    }

    return value.toString();
  }

  String _period(DateTime startDate, DateTime endDate) {
    return '${_date(startDate)} - ${_date(endDate)}';
  }

  String buildFileName({required String report, required String extension}) {
    final peru = DateTime.now().toUtc().subtract(const Duration(hours: 5));

    final month = peru.month.toString().padLeft(2, '0');
    final day = peru.day.toString().padLeft(2, '0');
    final hour = peru.hour.toString().padLeft(2, '0');
    final minute = peru.minute.toString().padLeft(2, '0');
    final second = peru.second.toString().padLeft(2, '0');

    return 'Stockfly_${report}_'
        '${peru.year}$month${day}_'
        '$hour$minute$second.$extension';
  }

  // ============================================
  // ESTADOS
  // ============================================

  String _turnoverStatus(ProductTurnover product) {
    if (!product.historyComplete ||
        product.rotationStatus == 'insufficient_history') {
      return 'Historial insuficiente';
    }

    if (!product.hasCalculatedRotation) {
      return 'No calculable';
    }

    if (product.turnoverRate == 0) {
      return 'Sin movimiento neto';
    }

    return 'Con rotación';
  }

  String _valuationStatus(ProductValuation product) {
    if (product.currentStock < 0) {
      return 'Stock negativo';
    }

    if (product.currentStock == 0) {
      return 'Sin existencias';
    }

    if (!product.hasAcquisitionCost || product.acquisitionCost == null) {
      return 'Sin costo';
    }

    if (product.inventoryValue == null) {
      return 'No disponible';
    }

    return 'Valorizado';
  }

  // ============================================
  // DATOS DEL REPORTE DE VENTAS
  // ============================================

  _ReportData _salesData({
    required List<ProductSalesRanking> products,
    required DateTime startDate,
    required DateTime endDate,
    required String channelLabel,
  }) {
    return _ReportData(
      title: 'Reporte de ventas',

      metadata: [
        'Período: ${_period(startDate, endDate)}',
        'Canal seleccionado: $channelLabel',
        'Productos incluidos: ${products.length}',
        'Generado: ${_generatedAt()}',
      ],

      headers: [
        'N°',
        'Producto',
        'SKU',
        'Unidad',
        'Ventas brutas',
        'Devoluciones',
        'Ventas netas',
        'Mostrador neto',
        'Online neto',
      ],

      rows: [
        for (int i = 0; i < products.length; i++)
          [
            i + 1,
            products[i].productName,
            products[i].sku,
            _unit(products[i].unitCode),
            products[i].grossSales,
            products[i].returnedQuantity,
            products[i].netSales,
            products[i].appNetSales,
            products[i].onlineNetSales,
          ],
      ],

      notes: [
        'Ventas netas = ventas brutas menos devoluciones.',
        'Las cantidades conservan su unidad de medida.',
        'Las ventas brutas, devoluciones y ventas netas '
            'corresponden al total de ambos canales.',
        'El filtro de canal determina los productos '
            'incluidos y su orden, no modifica los totales.',
      ],
    );
  }

  // ============================================
  // DATOS DEL REPORTE DE ROTACIÓN
  // ============================================

  _ReportData _turnoverData({
    required List<ProductTurnover> products,
    required DateTime startDate,
    required DateTime endDate,
    required String filterLabel,
  }) {
    final missing = products
        .where(
          (p) =>
              !p.historyComplete || p.rotationStatus == 'insufficient_history',
        )
        .length;

    final calculated = products.where((p) => p.hasCalculatedRotation).length;

    return _ReportData(
      title: 'Reporte de rotación de inventario',

      metadata: [
        'Período: ${_period(startDate, endDate)}',
        'Filtro: $filterLabel',
        'Productos incluidos: ${products.length}',
        'Rotaciones calculadas: $calculated',
        'Historial insuficiente: $missing',
        'Generado: ${_generatedAt()}',
      ],

      headers: [
        'N°',
        'Producto',
        'SKU',
        'Unidad',
        'Ventas netas',
        'Stock actual',
        'Stock promedio',
        'Rotación (veces)',
        'Estado',
      ],

      rows: [
        for (int i = 0; i < products.length; i++)
          [
            i + 1,
            products[i].productName,
            products[i].sku,
            _unit(products[i].unitCode),
            products[i].netSales,
            products[i].currentStock,
            products[i].averageStock,
            products[i].hasCalculatedRotation ? products[i].turnoverRate : null,
            _turnoverStatus(products[i]),
          ],
      ],

      notes: [
        'Rotación = ventas netas del período / '
            'stock promedio ponderado.',
        'El stock actual corresponde al momento '
            'de la consulta.',
        'N/D significa no disponible y no equivale a cero.',
        if (missing > 0)
          'Advertencia: existen productos sin historial '
              'completo para calcular la rotación.',
      ],
    );
  }

  // ============================================
  // DATOS DEL REPORTE DE VALORIZACIÓN
  // ============================================

  _ReportData _valuationData({
    required InventoryDashboard dashboard,
    required List<ProductValuation> products,
    required String filterLabel,
  }) {
    final summary = dashboard.summary;

    final coverage = summary.valuationCoveragePercentage;

    final valued = products
        .where(
          (p) =>
              p.inventoryValue != null &&
              p.inventoryValue!.isFinite &&
              p.currentStock >= 0,
        )
        .toList();

    final double? filteredTotal = valued.isEmpty
        ? null
        : valued.fold<double>(0, (total, p) => total + p.inventoryValue!);

    final snapshotPeru = dashboard.generatedAt.toUtc().subtract(
      const Duration(hours: 5),
    );

    final hour = snapshotPeru.hour.toString().padLeft(2, '0');

    final minute = snapshotPeru.minute.toString().padLeft(2, '0');

    return _ReportData(
      title: 'Reporte de valorización de inventario',

      metadata: [
        'Alcance: stock actual consolidado',
        'Filtro: $filterLabel',
        'Productos incluidos: ${products.length}',
        'Productos activos: ${summary.totalProducts}',
        'Productos valorizados: ${summary.valuedProducts}',
        'Productos sin costo: ${summary.productsWithoutCost}',
        'Cobertura: ${coverage == null ? "N/D" : "${coverage.toStringAsFixed(2)}%"}',
        'Valor consolidado '
            '${summary.isValuationComplete ? "completo" : "parcial"}: '
            '${_money(summary.totalInventoryValue)}',
        'Valor conocido de productos incluidos: '
            '${_money(filteredTotal)}',
        'Datos consultados: '
            '${_date(snapshotPeru)} $hour:$minute (Perú)',
        'Generado: ${_generatedAt()}',
      ],

      headers: [
        'N°',
        'Producto',
        'SKU',
        'Unidad',
        'Stock actual',
        'Costo (PEN)',
        'Valor (PEN)',
        'Almacenes',
        'Estado',
      ],

      rows: [
        for (int i = 0; i < products.length; i++)
          [
            i + 1,
            products[i].productName,
            products[i].sku,
            _unit(products[i].unitCode),
            products[i].currentStock,
            products[i].acquisitionCost,
            products[i].inventoryValue,
            products[i].warehouseCount,
            _valuationStatus(products[i]),
          ],
      ],

      notes: [
        'Valor = stock actual por costo de adquisición.',
        'Se utiliza el último costo de adquisición registrado.',
        'Los indicadores consolidados corresponden '
            'a todos los productos de la organización.',
        'El valor de productos incluidos corresponde '
            'únicamente a las filas exportadas con valor conocido.',
        'N/D no equivale a un valor de cero.',
        if (!summary.isValuationComplete)
          'Advertencia: la valorización es parcial '
              'y no representa el valor completo del inventario.',
      ],
    );
  }

  // ============================================
  // GENERADOR PDF
  // ============================================

  Future<Uint8List> _buildPdf(_ReportData report) async {
    final document = pw.Document(
      title: report.title,
      author: 'Stockfly',
      creator: 'Stockfly',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,

        margin: const pw.EdgeInsets.all(28),

        maxPages: 200,

        header: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),

            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _navy, width: 2)),
            ),

            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,

              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,

                  children: [
                    pw.Text(
                      'STOCKFLY',

                      style: pw.TextStyle(
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        color: _navy,
                      ),
                    ),

                    pw.Text(
                      'Sistema de gestión de inventario',

                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),

                pw.Text(
                  'HU-14',

                  style: const pw.TextStyle(fontSize: 10, color: _navy),
                ),
              ],
            ),
          );
        },

        footer: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 8),

            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300)),
            ),

            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,

              children: [
                pw.Text(
                  'Generado por Stockfly',

                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),

                pw.Text(
                  'Página ${context.pageNumber} '
                  'de ${context.pagesCount}',

                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
          );
        },

        build: (context) => [
          pw.SizedBox(height: 16),

          pw.Text(
            report.title,

            style: pw.TextStyle(
              fontSize: 19,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),

          pw.SizedBox(height: 12),

          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),

            decoration: pw.BoxDecoration(
              color: _light,
              borderRadius: pw.BorderRadius.circular(6),
            ),

            child: pw.Wrap(
              spacing: 24,
              runSpacing: 6,

              children: [
                for (final item in report.metadata)
                  pw.Text(item, style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
          ),

          pw.SizedBox(height: 16),

          if (report.rows.isEmpty)
            pw.Text('No existen productos para los filtros seleccionados.')
          else
            pw.TableHelper.fromTextArray(
              headers: report.headers,

              data: report.rows
                  .map((row) => row.map(_formatCell).toList())
                  .toList(),

              headerDecoration: const pw.BoxDecoration(color: _navy),

              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
              ),

              cellStyle: const pw.TextStyle(fontSize: 8),

              cellPadding: const pw.EdgeInsets.all(6),

              cellAlignment: pw.Alignment.centerLeft,

              oddRowDecoration: const pw.BoxDecoration(color: _light),

              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4),

              columnWidths: {
                0: const pw.FlexColumnWidth(0.5),
                1: const pw.FlexColumnWidth(2.3),
                2: const pw.FlexColumnWidth(1.5),
                3: const pw.FlexColumnWidth(0.8),
              },
            ),

          pw.SizedBox(height: 18),

          pw.Text(
            'Consideraciones del reporte',

            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 11,
              color: _navy,
            ),
          ),

          pw.SizedBox(height: 6),

          for (final note in report.notes)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),

              child: pw.Text(
                '- $note',

                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey800,
                ),
              ),
            ),
        ],
      ),
    );

    return document.save();
  }

  // ============================================
  // GENERADOR EXCEL: UTILIDADES XML
  // ============================================

  String _columnName(int index) {
    var value = index + 1;
    var result = '';

    while (value > 0) {
      value--;

      result = String.fromCharCode(65 + (value % 26)) + result;

      value ~/= 26;
    }

    return result;
  }

  String _cleanXmlText(String value) {
    return value.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  }

  void _writeCell(
    XmlBuilder builder, {
    required int row,
    required int column,
    required Object? value,
    int style = 0,
  }) {
    final reference = '${_columnName(column)}$row';

    final attributes = <String, String>{'r': reference, 's': '$style'};

    if (value is num && value.isFinite) {
      builder.element(
        'c',
        attributes: attributes,

        nest: () {
          builder.element('v', nest: value.toString());
        },
      );

      return;
    }

    attributes['t'] = 'inlineStr';

    builder.element(
      'c',
      attributes: attributes,

      nest: () {
        builder.element(
          'is',

          nest: () {
            builder.element(
              't',

              attributes: {'xml:space': 'preserve'},

              nest: _cleanXmlText(_formatCell(value)),
            );
          },
        );
      },
    );
  }

  // ============================================
  // GENERAR HOJA DE EXCEL
  // ============================================

  String _buildWorksheet(_ReportData report) {
    final builder = XmlBuilder();

    final headerRow = report.metadata.length + 3;

    final lastColumn = _columnName(report.headers.length - 1);

    final lastDataRow = headerRow + report.rows.length;

    final noteTitleRow = lastDataRow + 2;

    builder.processing(
      'xml',
      'version="1.0" encoding="UTF-8" standalone="yes"',
    );

    builder.element(
      'worksheet',

      attributes: {
        'xmlns':
            'http://schemas.openxmlformats.org/'
            'spreadsheetml/2006/main',
      },

      nest: () {
        builder.element(
          'sheetViews',

          nest: () {
            builder.element(
              'sheetView',

              attributes: {'workbookViewId': '0'},

              nest: () {
                builder.element(
                  'pane',

                  attributes: {
                    'ySplit': '$headerRow',
                    'topLeftCell': 'A${headerRow + 1}',
                    'activePane': 'bottomLeft',
                    'state': 'frozen',
                  },
                );
              },
            );
          },
        );

        builder.element(
          'cols',

          nest: () {
            for (int i = 0; i < report.headers.length; i++) {
              final width = switch (i) {
                0 => 7,
                1 => 38,
                2 => 24,
                3 => 12,
                _ => 23,
              };

              builder.element(
                'col',

                attributes: {
                  'min': '${i + 1}',
                  'max': '${i + 1}',
                  'width': '$width',
                  'customWidth': '1',
                },
              );
            }
          },
        );

        builder.element(
          'sheetData',

          nest: () {
            // Título.
            builder.element(
              'row',

              attributes: {'r': '1', 'ht': '30', 'customHeight': '1'},

              nest: () {
                _writeCell(
                  builder,
                  row: 1,
                  column: 0,
                  value: 'STOCKFLY - ${report.title}',
                  style: 1,
                );
              },
            );

            // Información del reporte.
            for (int i = 0; i < report.metadata.length; i++) {
              final row = i + 2;

              builder.element(
                'row',
                attributes: {'r': '$row'},

                nest: () {
                  _writeCell(
                    builder,
                    row: row,
                    column: 0,
                    value: report.metadata[i],
                    style: 2,
                  );
                },
              );
            }

            // Encabezados.
            builder.element(
              'row',

              attributes: {'r': '$headerRow', 'ht': '25', 'customHeight': '1'},

              nest: () {
                for (int i = 0; i < report.headers.length; i++) {
                  _writeCell(
                    builder,
                    row: headerRow,
                    column: i,
                    value: report.headers[i],
                    style: 3,
                  );
                }
              },
            );

            // Productos.
            for (int i = 0; i < report.rows.length; i++) {
              final row = headerRow + i + 1;

              builder.element(
                'row',
                attributes: {'r': '$row'},

                nest: () {
                  for (int j = 0; j < report.rows[i].length; j++) {
                    final value = report.rows[i][j];

                    final isMoney = report.headers[j].contains('(PEN)');

                    final style = value is num ? (isMoney ? 5 : 4) : 0;

                    _writeCell(
                      builder,
                      row: row,
                      column: j,
                      value: value,
                      style: style,
                    );
                  }
                },
              );
            }

            // Consideraciones.
            builder.element(
              'row',
              attributes: {'r': '$noteTitleRow'},

              nest: () {
                _writeCell(
                  builder,
                  row: noteTitleRow,
                  column: 0,
                  value: 'Consideraciones del reporte',
                  style: 3,
                );
              },
            );

            for (int i = 0; i < report.notes.length; i++) {
              final row = noteTitleRow + i + 1;

              builder.element(
                'row',
                attributes: {'r': '$row'},

                nest: () {
                  _writeCell(
                    builder,
                    row: row,
                    column: 0,
                    value: report.notes[i],
                    style: 2,
                  );
                },
              );
            }
          },
        );

        if (report.rows.isNotEmpty) {
          builder.element(
            'autoFilter',
            attributes: {'ref': 'A$headerRow:$lastColumn$lastDataRow'},
          );
        }

        // Combinar celdas de títulos y notas.
        final mergedRanges = <String>[
          'A1:${lastColumn}1',

          for (int i = 0; i < report.metadata.length; i++)
            'A${i + 2}:$lastColumn${i + 2}',

          'A$noteTitleRow:$lastColumn$noteTitleRow',

          for (int i = 0; i < report.notes.length; i++)
            'A${noteTitleRow + i + 1}:'
                '$lastColumn${noteTitleRow + i + 1}',
        ];

        builder.element(
          'mergeCells',

          attributes: {'count': '${mergedRanges.length}'},

          nest: () {
            for (final range in mergedRanges) {
              builder.element('mergeCell', attributes: {'ref': range});
            }
          },
        );
      },
    );

    return builder.buildDocument().toXmlString();
  }

  // ============================================
  // ESTILOS DE EXCEL
  // ============================================

  String get _stylesXml => '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">

  <numFmts count="2">
    <numFmt numFmtId="164" formatCode="#,##0.###"/>
    <numFmt numFmtId="165" formatCode="#,##0.00"/>
  </numFmts>

  <fonts count="4">
    <font>
      <sz val="11"/>
      <name val="Calibri"/>
    </font>

    <font>
      <b/>
      <sz val="18"/>
      <color rgb="FF142B49"/>
      <name val="Calibri"/>
    </font>

    <font>
      <sz val="11"/>
      <color rgb="FF475569"/>
      <name val="Calibri"/>
    </font>

    <font>
      <b/>
      <sz val="11"/>
      <color rgb="FFFFFFFF"/>
      <name val="Calibri"/>
    </font>
  </fonts>

  <fills count="3">
    <fill>
      <patternFill patternType="none"/>
    </fill>

    <fill>
      <patternFill patternType="gray125"/>
    </fill>

    <fill>
      <patternFill patternType="solid">
        <fgColor rgb="FF142B49"/>
        <bgColor indexed="64"/>
      </patternFill>
    </fill>
  </fills>

  <borders count="1">
    <border>
      <left/>
      <right/>
      <top/>
      <bottom/>
      <diagonal/>
    </border>
  </borders>

  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>

  <cellXfs count="6">
    <xf numFmtId="0" fontId="0" fillId="0"
        borderId="0" xfId="0"/>

    <xf numFmtId="0" fontId="1" fillId="0"
        borderId="0" xfId="0" applyFont="1"/>

    <xf numFmtId="0" fontId="2" fillId="0"
        borderId="0" xfId="0" applyFont="1"/>

    <xf numFmtId="0" fontId="3" fillId="2"
        borderId="0" xfId="0"
        applyFont="1" applyFill="1"/>

    <xf numFmtId="164" fontId="0" fillId="0"
        borderId="0" xfId="0" applyNumberFormat="1"/>

    <xf numFmtId="165" fontId="0" fillId="0"
        borderId="0" xfId="0" applyNumberFormat="1"/>
  </cellXfs>

  <cellStyles count="1">
    <cellStyle name="Normal" xfId="0" builtinId="0"/>
  </cellStyles>

</styleSheet>
''';

  // ============================================
  // CONSTRUIR ARCHIVO XLSX
  // ============================================

  Uint8List _buildExcel(_ReportData report) {
    final archive = Archive();

    void addFile(String path, String content) {
      final bytes = utf8.encode(content.trim());

      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addFile('[Content_Types].xml', '''
<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels"
    ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml"
    ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml"
    ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml"
    ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml"
    ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>
''');

    addFile('_rels/.rels', '''
<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"
    Target="xl/workbook.xml"/>
</Relationships>
''');

    addFile('xl/workbook.xml', '''
<?xml version="1.0" encoding="UTF-8"?>
<workbook
  xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
  xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <bookViews>
    <workbookView/>
  </bookViews>
  <sheets>
    <sheet name="Reporte" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>
''');

    addFile('xl/_rels/workbook.xml.rels', '''
<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"
    Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"
    Target="styles.xml"/>
</Relationships>
''');

    addFile('xl/styles.xml', _stylesXml);

    addFile('xl/worksheets/sheet1.xml', _buildWorksheet(report));

    final encoded = ZipEncoder().encode(archive);

    return Uint8List.fromList(encoded);
  }

  // ============================================
  // MÉTODOS PÚBLICOS: PDF
  // ============================================

  Future<Uint8List> generateSalesPdf({
    required List<ProductSalesRanking> products,
    required DateTime startDate,
    required DateTime endDate,
    String channelLabel = 'Todos',
  }) {
    return _buildPdf(
      _salesData(
        products: products,
        startDate: startDate,
        endDate: endDate,
        channelLabel: channelLabel,
      ),
    );
  }

  Future<Uint8List> generateTurnoverPdf({
    required List<ProductTurnover> products,
    required DateTime startDate,
    required DateTime endDate,
    String filterLabel = 'Todos',
  }) {
    return _buildPdf(
      _turnoverData(
        products: products,
        startDate: startDate,
        endDate: endDate,
        filterLabel: filterLabel,
      ),
    );
  }

  Future<Uint8List> generateValuationPdf({
    required InventoryDashboard dashboard,
    required List<ProductValuation> products,
    String filterLabel = 'Todos',
  }) {
    return _buildPdf(
      _valuationData(
        dashboard: dashboard,
        products: products,
        filterLabel: filterLabel,
      ),
    );
  }

  // ============================================
  // MÉTODOS PÚBLICOS: EXCEL
  // ============================================

  Uint8List generateSalesExcel({
    required List<ProductSalesRanking> products,
    required DateTime startDate,
    required DateTime endDate,
    String channelLabel = 'Todos',
  }) {
    return _buildExcel(
      _salesData(
        products: products,
        startDate: startDate,
        endDate: endDate,
        channelLabel: channelLabel,
      ),
    );
  }

  Uint8List generateTurnoverExcel({
    required List<ProductTurnover> products,
    required DateTime startDate,
    required DateTime endDate,
    String filterLabel = 'Todos',
  }) {
    return _buildExcel(
      _turnoverData(
        products: products,
        startDate: startDate,
        endDate: endDate,
        filterLabel: filterLabel,
      ),
    );
  }

  Uint8List generateValuationExcel({
    required InventoryDashboard dashboard,
    required List<ProductValuation> products,
    String filterLabel = 'Todos',
  }) {
    return _buildExcel(
      _valuationData(
        dashboard: dashboard,
        products: products,
        filterLabel: filterLabel,
      ),
    );
  }
}

// ============================================
// MODELO INTERNO DEL DOCUMENTO
// ============================================

class _ReportData {
  final String title;
  final List<String> metadata;
  final List<String> headers;
  final List<List<Object?>> rows;
  final List<String> notes;

  const _ReportData({
    required this.title,
    required this.metadata,
    required this.headers,
    required this.rows,
    required this.notes,
  });
}
