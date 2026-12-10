import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

class PurchaseDocumentParser {
  static const int maxFileSize = 20 * 1024 * 1024;

  // ==========================================
  // VALIDACIÓN DEL ARCHIVO
  // ==========================================

  void validateFile(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('El documento está vacío.');
    }

    if (bytes.length > maxFileSize) {
      throw const FormatException('El documento supera los 20 MB permitidos.');
    }
  }

  // ==========================================
  // MÉTODO PRINCIPAL DE IMPORTACIÓN
  // ==========================================

  Map<String, dynamic> parseDocument({
    required Uint8List bytes,
    required String fileName,
  }) {
    validateFile(bytes);

    final extension = fileName.split('.').last.toLowerCase();

    switch (extension) {
      case 'xlsx':
        return parseExcelQuotation(bytes);

      case 'pdf':
        return parsePdfQuotation(bytes);

      default:
        throw const FormatException(
          'Formato no compatible. '
          'Selecciona un archivo Excel (.xlsx) o PDF.',
        );
    }
  }

  // ==========================================
  // EXTRACCIÓN DE TEXTO PDF
  // ==========================================

  String extractPdfText(Uint8List bytes) {
    validateFile(bytes);

    final document = sf.PdfDocument(inputBytes: bytes);

    try {
      final extractor = sf.PdfTextExtractor(document);

      final text = extractor.extractText().trim();
      if (text.isEmpty) {
        throw const FormatException(
          'El PDF no contiene texto seleccionable. '
          'Puede tratarse de un documento escaneado.',
        );
      }

      return text;
    } finally {
      document.dispose();
    }
  }

  // ==========================================
  // EXTRACCIÓN DE ARCHIVOS XLSX
  // ==========================================

  Map<String, List<List<String>>> extractExcel(Uint8List bytes) {
    validateFile(bytes);

    final archive = ZipDecoder().decodeBytes(bytes);

    final files = <String, ArchiveFile>{
      for (final file in archive.files)
        if (file.isFile) file.name: file,
    };

    XmlDocument? readXml(String path) {
      final file = files[path];

      if (file == null) return null;

      return XmlDocument.parse(utf8.decode(file.content));
    }

    final workbook = readXml('xl/workbook.xml');

    if (workbook == null) {
      throw const FormatException('El archivo no es un documento XLSX válido.');
    }

    // TEXTOS COMPARTIDOS

    final sharedStrings = <String>[];

    final sharedXml = readXml('xl/sharedStrings.xml');

    if (sharedXml != null) {
      for (final item in sharedXml.findAllElements('si')) {
        sharedStrings.add(
          item.findAllElements('t').map((element) => element.innerText).join(),
        );
      }
    }

    // RELACIONES ENTRE HOJAS

    final relationships = <String, String>{};

    final relationshipsXml = readXml('xl/_rels/workbook.xml.rels');

    if (relationshipsXml != null) {
      for (final relation in relationshipsXml.findAllElements('Relationship')) {
        final id = relation.getAttribute('Id');
        final target = relation.getAttribute('Target');

        if (id == null || target == null) continue;

        relationships[id] = target.startsWith('/')
            ? target.substring(1)
            : Uri.parse('xl/workbook.xml').resolve(target).path;
      }
    }

    final result = <String, List<List<String>>>{};

    // RECORRER HOJAS

    for (final sheet in workbook.findAllElements('sheet')) {
      final name = sheet.getAttribute('name') ?? 'Hoja';

      final relationshipId = sheet.getAttribute(
        'id',
        namespaceUri:
            'http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships',
      );

      final path = relationships[relationshipId];

      if (path == null) continue;

      final sheetXml = readXml(path);

      if (sheetXml == null) continue;

      final rows = <List<String>>[];

      // RECORRER FILAS

      for (final row in sheetXml.findAllElements('row')) {
        final values = <String>[];

        // RECORRER CELDAS

        for (final cell in row.findElements('c')) {
          final reference = cell.getAttribute('r') ?? '';
          final type = cell.getAttribute('t') ?? '';

          final column = reference.isEmpty
              ? values.length
              : _columnIndex(reference);

          if (column < 0 || column >= 16384) {
            throw const FormatException(
              'El archivo contiene una columna inválida.',
            );
          }

          while (values.length <= column) {
            values.add('');
          }

          final value = cell.getElement('v')?.innerText ?? '';

          if (type == 's') {
            final index = int.tryParse(value);

            values[column] =
                index != null && index >= 0 && index < sharedStrings.length
                ? sharedStrings[index]
                : '';
          } else if (type == 'inlineStr') {
            values[column] = cell
                .findAllElements('t')
                .map((element) => element.innerText)
                .join();
          } else {
            values[column] = value;
          }
        }

        if (values.any((value) => value.trim().isNotEmpty)) {
          rows.add(values);
        }
      }

      result[name] = rows;
    }

    if (result.isEmpty || result.values.every((rows) => rows.isEmpty)) {
      throw const FormatException(
        'No se encontraron datos en el archivo Excel.',
      );
    }

    return result;
  }

  // ==========================================
  // INTERPRETAR COTIZACIÓN EXCEL
  // ==========================================

  Map<String, dynamic> parseExcelQuotation(Uint8List bytes) {
    final sheets = extractExcel(bytes);

    final rows = sheets['Cotizacion ABC'];

    if (rows == null) {
      throw const FormatException('No se encontró la hoja Cotizacion ABC.');
    }

    final items = <Map<String, dynamic>>[];

    String? supplierName;
    String? ruc;
    String? documentNumber;
    String? issueDate;
    String? warehouseName;
    String? currency;

    double? total;

    bool readingItems = false;

    for (final row in rows) {
      String cell(int index) {
        return index < row.length ? row[index].trim() : '';
      }

      final first = cell(0);
      final second = cell(1);
      final fourth = cell(3);
      final fifth = cell(4);
      final sixth = cell(5);

      // PROVEEDOR

      if (second.toUpperCase() == 'DISTRIBUIDORA ABC') {
        supplierName = second;
      }

      // RUC

      if (second.toUpperCase().startsWith('RUC:')) {
        ruc = second.substring(4).trim();
      }

      // NÚMERO DE DOCUMENTO

      if (first.toUpperCase() == 'COTIZACIÓN') {
        documentNumber = fifth;
      }

      // ALMACÉN

      if (first.toLowerCase().startsWith('almacén:')) {
        warehouseName = first.substring(first.indexOf(':') + 1).trim();
      }

      // FECHA

      if (fourth.toLowerCase() == 'fecha:') {
        issueDate = _normalizeDate(fifth);
      }

      // MONEDA

      if (fourth.toLowerCase() == 'moneda:') {
        currency = fifth.toUpperCase();
      }

      // INICIO DE TABLA

      if (first.toUpperCase() == 'SKU' && second.toUpperCase() == 'PRODUCTO') {
        readingItems = true;
        continue;
      }

      // FIN DE TABLA

      if (fourth.toUpperCase() == 'SUBTOTAL') {
        readingItems = false;
        continue;
      }

      // DESCUENTO

      if (fourth.toUpperCase() == 'DESCUENTO') {
        if (_parseAmount(sixth) != 0) {
          throw const FormatException('Esta versión no admite descuentos.');
        }

        continue;
      }

      // TOTAL DEL DOCUMENTO

      if (fourth.toUpperCase() == 'TOTAL') {
        total = _parseAmount(sixth);
        readingItems = false;
        continue;
      }

      // PRODUCTOS

      if (readingItems) {
        if (!RegExp(r'^\d{8}$').hasMatch(first)) {
          throw FormatException('SKU inválido en la tabla: $first');
        }

        items.add({
          'reference_sku': first,
          'product_name': second,
          'unit_code': cell(2).toUpperCase(),
          'quantity': _parseAmount(fourth),
          'unit_cost': _parseAmount(fifth),
          'subtotal': _parseAmount(sixth),
        });
      }
    }

    return _buildQuotationPayload(
      supplierName: supplierName,
      ruc: ruc,
      documentNumber: documentNumber,
      issueDate: issueDate,
      warehouseName: warehouseName,
      currency: currency,
      items: items,
      total: total,
    );
  }

  // ==========================================
  // INTERPRETAR COTIZACIÓN PDF
  // ==========================================

  Map<String, dynamic> parsePdfQuotation(Uint8List bytes) {
    final text = extractPdfText(bytes);

    final normalizedText = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    String? find(String pattern) {
      return RegExp(
        pattern,
        caseSensitive: false,
      ).firstMatch(normalizedText)?.group(1)?.trim();
    }

    // PROVEEDOR

    final supplierName = find(r'(DISTRIBUIDORA ABC)');

    // RUC

    final ruc = find(r'RUC\s*:\s*(\d{11})\b');

    // NÚMERO DE DOCUMENTO

    final documentNumber = find(r'\b(COT-\d+)\b');

    // FECHA

    final issueDate = find(r'Fecha\s*:\s*(\d{4}-\d{2}-\d{2})');

    // ALMACÉN

    final warehouseName = find(
      r'Almacén\s*:\s*(.+?)'
      r'(?=\s+(?:Moneda|Destino|Pago|SKU|Fecha)'
      r'\s*:?\s*|$)',
    );

    // MONEDA

    final currency = find(r'Moneda\s*:\s*(PEN)\b')?.toUpperCase();

    // DESCUENTO

    final discountText = find(r'\bDescuento\s+S/\s*([\d.,]+)');

    if (discountText != null && _parseAmount(discountText) != 0) {
      throw const FormatException('Esta versión no admite descuentos.');
    }

    // TOTAL

    final totalText = find(r'\bTOTAL\s+S/\s*([\d.,]+)');

    // PRODUCTOS

    final items = <Map<String, dynamic>>[];

    final tableHeader = RegExp(
      r'SKU\s+PRODUCTO\s+UNIDAD\s+CANTIDAD'
      r'\s+COSTO\s+UNITARIO\s+SUBTOTAL',
      caseSensitive: false,
    ).firstMatch(normalizedText);

    if (tableHeader == null) {
      throw const FormatException(
        'No se encontró la tabla de productos del PDF.',
      );
    }

    final tableContent = normalizedText.substring(tableHeader.end);

    final tableEnd = RegExp(
      r'\bSubtotal\s+S/',
      caseSensitive: false,
    ).firstMatch(tableContent);

    if (tableEnd == null) {
      throw const FormatException('No se encontró el final de la tabla.');
    }

    final productText = tableContent.substring(0, tableEnd.start).trim();

    final itemPattern = RegExp(
      r'\b(\d{8})\s+'
      r'(.+?)\s+'
      r'(UNIDAD|KG|CAJA)\s+'
      r'([\d.,]+)\s+'
      r'S/\s*([\d.,]+)\s+'
      r'S/\s*([\d.,]+)',
      caseSensitive: false,
    );

    int lastEnd = 0;

    for (final match in itemPattern.allMatches(productText)) {
      if (productText.substring(lastEnd, match.start).trim().isNotEmpty) {
        throw const FormatException(
          'Existen datos de productos que no se '
          'pudieron interpretar.',
        );
      }

      items.add({
        'reference_sku': match.group(1)!,
        'product_name': match.group(2)!.trim(),
        'unit_code': match.group(3)!.toUpperCase(),
        'quantity': _parseAmount(match.group(4)!),
        'unit_cost': _parseAmount(match.group(5)!),
        'subtotal': _parseAmount(match.group(6)!),
      });

      lastEnd = match.end;
    }

    if (productText.substring(lastEnd).trim().isNotEmpty) {
      throw const FormatException(
        'No se pudieron interpretar todos los productos.',
      );
    }

    return _buildQuotationPayload(
      supplierName: supplierName,
      ruc: ruc,
      documentNumber: documentNumber,
      issueDate: issueDate,
      warehouseName: warehouseName,
      currency: currency,
      items: items,
      total: totalText == null ? null : _parseAmount(totalText),
    );
  }

  // ==========================================
  // NORMALIZAR IMPORTES
  // ==========================================

  double _parseAmount(String value) {
    var clean = value
        .replaceAll('S/', '')
        .replaceAll(RegExp(r'\s+'), '')
        .trim();

    if (clean.contains(',') && clean.contains('.')) {
      if (clean.lastIndexOf(',') > clean.lastIndexOf('.')) {
        clean = clean.replaceAll('.', '').replaceAll(',', '.');
      } else {
        clean = clean.replaceAll(',', '');
      }
    } else if (clean.contains(',')) {
      clean = clean.replaceAll(',', '.');
    }

    final amount = double.tryParse(clean);

    if (amount == null || !amount.isFinite || amount < 0) {
      throw FormatException('Importe inválido: $value');
    }

    return amount;
  }

  // ==========================================
  // NORMALIZAR FECHA
  // ==========================================

  String _normalizeDate(String value) {
    final clean = value.trim();

    // FECHA ISO: YYYY-MM-DD

    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
      final date = DateTime.tryParse(clean);

      if (date != null && _formatDate(date) == clean) {
        return clean;
      }
    }

    // FECHA SERIAL DE EXCEL (SISTEMA 1900)

    final serial = double.tryParse(clean);

    if (serial != null &&
        serial.isFinite &&
        serial >= 61 &&
        serial <= 2958465 &&
        serial == serial.truncateToDouble()) {
      final date = DateTime.utc(
        1899,
        12,
        30,
      ).add(Duration(days: serial.toInt()));

      return _formatDate(date);
    }

    // FECHA DD/MM/YYYY

    final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(clean);

    if (match != null) {
      final day = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final year = int.parse(match.group(3)!);

      final date = DateTime.utc(year, month, day);

      if (date.year == year && date.month == month && date.day == day) {
        return _formatDate(date);
      }
    }

    throw FormatException('Fecha inválida: $value');
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  // ==========================================
  // CONSTRUIR PAYLOAD PARA SUPABASE
  // ==========================================

  Map<String, dynamic> _buildQuotationPayload({
    required String? supplierName,
    required String? ruc,
    required String? documentNumber,
    required String? issueDate,
    required String? warehouseName,
    required String? currency,
    required List<Map<String, dynamic>> items,
    required double? total,
  }) {
    // VALIDAR PROVEEDOR

    if (supplierName == null ||
        supplierName.trim().isEmpty ||
        ruc == null ||
        !RegExp(r'^\d{11}$').hasMatch(ruc)) {
      throw const FormatException('No se pudo identificar al proveedor.');
    }

    // VALIDAR DOCUMENTO

    if (documentNumber == null || documentNumber.trim().isEmpty) {
      throw const FormatException('No se encontró el número de cotización.');
    }

    // VALIDAR FECHA

    if (issueDate == null) {
      throw const FormatException('No se encontró la fecha del documento.');
    }

    final normalizedDate = _normalizeDate(issueDate);

    // VALIDAR ALMACÉN

    if (warehouseName == null || warehouseName.trim().isEmpty) {
      throw const FormatException('No se encontró el almacén de destino.');
    }

    // VALIDAR MONEDA

    if (currency != 'PEN') {
      throw const FormatException('La moneda debe ser PEN.');
    }

    // VALIDAR PRODUCTOS

    if (items.isEmpty) {
      throw const FormatException('No se encontraron productos.');
    }

    if (items.length > 500) {
      throw const FormatException(
        'El documento supera los 500 productos permitidos.',
      );
    }

    // VALIDAR TOTAL

    if (total == null) {
      throw const FormatException('No se encontró el total del documento.');
    }

    if (!total.isFinite || total < 0 || total > 999999999999.99) {
      throw const FormatException('El total del documento no es válido.');
    }

    double calculatedTotal = 0;

    final seenSkus = <String>{};

    for (final item in items) {
      final sku = item['reference_sku'] as String;
      final name = item['product_name'] as String;
      final unit = item['unit_code'] as String;

      final quantity = item['quantity'] as double;
      final unitCost = item['unit_cost'] as double;
      final subtotal = item['subtotal'] as double;

      if (name.trim().isEmpty) {
        throw FormatException('El producto $sku no tiene descripción.');
      }

      if (!seenSkus.add(sku)) {
        throw FormatException('El SKU $sku está duplicado.');
      }

      if (!['UNIDAD', 'KG', 'CAJA'].contains(unit)) {
        throw FormatException('Unidad de medida inválida para $name.');
      }

      if (quantity <= 0 || quantity > 99999999999) {
        throw FormatException('Cantidad inválida para $name.');
      }

      if (unitCost < 0 || unitCost > 999999999999) {
        throw FormatException('Costo unitario inválido para $name.');
      }

      final calculatedSubtotal = (quantity * unitCost * 100).round() / 100;

      if (calculatedSubtotal > 999999999999.99) {
        throw FormatException('El subtotal supera el límite para $name.');
      }

      if ((calculatedSubtotal - subtotal).abs() > 0.001) {
        throw FormatException('Subtotal incorrecto para $name.');
      }

      calculatedTotal += calculatedSubtotal;
    }

    calculatedTotal = (calculatedTotal * 100).round() / 100;

    if ((calculatedTotal - total).abs() > 0.001) {
      throw const FormatException('El total no coincide con los productos.');
    }

    // ESTRUCTURA FINAL

    return {
      'template_version': '1.0',
      'document_type': 'COT',
      'document_number': documentNumber.trim(),
      'issue_date': normalizedDate,
      'currency_code': currency,
      'supplier': {'ruc': ruc, 'name': supplierName.trim()},
      'warehouse_name': warehouseName.trim(),
      'items': items,
      'total': total,
    };
  }

  // ==========================================
  // CONVERTIR COLUMNA EXCEL A ÍNDICE
  // A = 0, B = 1, AA = 26
  // ==========================================

  int _columnIndex(String reference) {
    final letters = RegExp(r'^[A-Za-z]+').firstMatch(reference)?.group(0);

    if (letters == null) return 0;

    int index = 0;

    for (final code in letters.toUpperCase().codeUnits) {
      index = index * 26 + code - 64;
    }

    return index - 1;
  }
}
