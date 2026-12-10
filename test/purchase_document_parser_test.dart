import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockfly/services/purchase_document_parser.dart';

void main() {
  final parser = PurchaseDocumentParser();

  const excelPath = 'test/fixtures/Cotizacion_Stockfly_001.xlsx';

  const pdfPath = 'test/fixtures/Cotizacion_Stockfly_001.pdf';

  void validatePayload(Map<String, dynamic> payload) {
    expect(payload['template_version'], '1.0');
    expect(payload['document_type'], 'COT');
    expect(payload['document_number'], 'COT-000001');
    expect(payload['issue_date'], '2026-12-10');
    expect(payload['currency_code'], 'PEN');

    // Validar proveedor
    final supplier = payload['supplier'] as Map<String, dynamic>;

    expect(supplier['ruc'], '20999999999');

    expect(supplier['name'].toString().toUpperCase(), 'DISTRIBUIDORA ABC');

    // Validar almacén
    expect(payload['warehouse_name'], 'Almacén Principal');

    // Validar productos
    final items = payload['items'] as List;

    expect(items.length, 3);

    final expectedProducts = [
      {
        'reference_sku': '10000001',
        'product_name': 'Aceite 1L',
        'unit_code': 'UNIDAD',
        'quantity': 20,
        'unit_cost': 8.50,
        'subtotal': 170.00,
      },
      {
        'reference_sku': '10000002',
        'product_name': 'Arroz 1kg',
        'unit_code': 'KG',
        'quantity': 30,
        'unit_cost': 4.50,
        'subtotal': 135.00,
      },
      {
        'reference_sku': '10000029',
        'product_name': 'Leche 1L',
        'unit_code': 'UNIDAD',
        'quantity': 15,
        'unit_cost': 5.50,
        'subtotal': 82.50,
      },
    ];

    for (int i = 0; i < items.length; i++) {
      final actual = items[i];
      final expected = expectedProducts[i];

      expect(actual['reference_sku'], expected['reference_sku']);

      expect(actual['product_name'], expected['product_name']);

      expect(actual['unit_code'], expected['unit_code']);

      expect(actual['quantity'], expected['quantity']);

      expect(actual['unit_cost'], expected['unit_cost']);

      expect(actual['subtotal'], expected['subtotal']);
    }

    // Validar total
    expect(payload['total'], 387.50);
  }

  group('Importación de documentos de compra', () {
    test('01 - Extracción de contenido Excel', () {
      final file = File(excelPath);

      expect(
        file.existsSync(),
        isTrue,
        reason: 'No se encontró el archivo Excel.',
      );

      final bytes = file.readAsBytesSync();
      final sheets = parser.extractExcel(bytes);

      for (final entry in sheets.entries) {
        // ignore: avoid_print
        print('\nHOJA: ${entry.key}');

        for (final row in entry.value) {
          // ignore: avoid_print
          print(row);
        }
      }

      expect(sheets.isNotEmpty, isTrue);
      expect(sheets.containsKey('Cotizacion ABC'), isTrue);
    });

    test('02 - Interpretación completa Excel', () {
      final bytes = File(excelPath).readAsBytesSync();

      final payload = parser.parseDocument(
        bytes: bytes,
        fileName: 'Cotizacion_Stockfly_001.xlsx',
      );

      // ignore: avoid_print
      print(const JsonEncoder.withIndent('  ').convert(payload));

      validatePayload(payload);
    });

    test('03 - Extracción de texto PDF', () {
      final file = File(pdfPath);

      expect(
        file.existsSync(),
        isTrue,
        reason: 'No se encontró el archivo PDF.',
      );

      final bytes = file.readAsBytesSync();
      final text = parser.extractPdfText(bytes);

      // ignore: avoid_print
      print('\nTEXTO EXTRAÍDO DEL PDF:\n$text');

      expect(text.isNotEmpty, isTrue);
      expect(text, contains('20999999999'));
      expect(text, contains('COT-000001'));
    });

    test('04 - Interpretación completa PDF', () {
      final bytes = File(pdfPath).readAsBytesSync();

      final payload = parser.parseDocument(
        bytes: bytes,
        fileName: 'Cotizacion_Stockfly_001.pdf',
      );

      // ignore: avoid_print
      print(const JsonEncoder.withIndent('  ').convert(payload));

      validatePayload(payload);
    });

    test('05 - Comparar Excel y PDF', () {
      final excel = parser.parseDocument(
        bytes: File(excelPath).readAsBytesSync(),
        fileName: 'Cotizacion_Stockfly_001.xlsx',
      );

      final pdf = parser.parseDocument(
        bytes: File(pdfPath).readAsBytesSync(),
        fileName: 'Cotizacion_Stockfly_001.pdf',
      );

      expect(excel['document_number'], pdf['document_number']);

      expect(excel['issue_date'], pdf['issue_date']);
      expect(excel['warehouse_name'], pdf['warehouse_name']);
      expect(excel['currency_code'], pdf['currency_code']);
      expect(excel['supplier']['ruc'], pdf['supplier']['ruc']);
      expect(excel['items'], pdf['items']);
      expect(excel['total'], pdf['total']);
    });

    test('06 - Rechazar archivo vacío', () {
      final emptyBytes = File(excelPath).readAsBytesSync().sublist(0, 0);

      expect(
        () => parser.parseDocument(bytes: emptyBytes, fileName: 'vacio.xlsx'),
        throwsA(isA<FormatException>()),
      );
    });

    test('07 - Rechazar formato incompatible', () {
      final bytes = File(excelPath).readAsBytesSync();

      expect(
        () => parser.parseDocument(bytes: bytes, fileName: 'documento.txt'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
