import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/sale.dart';

class SaleReceiptPdf {
  static String _money(double v) => 'S/ ${v.toStringAsFixed(2)}';

  static String _qty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(3);

  static String _price(double v) {
    var t = v.toStringAsFixed(4);
    while (t.endsWith('0') && t.length - t.indexOf('.') > 3) {
      t = t.substring(0, t.length - 1);
    }
    return t;
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  static Future<Uint8List> build(SaleReceipt s) async {
    pw.Font regular;
    pw.Font bold;

    try {
      regular = await PdfGoogleFonts.robotoRegular();
      bold = await PdfGoogleFonts.robotoBold();
    } catch (_) {
      regular = pw.Font.helvetica();
      bold = pw.Font.helveticaBold();
    }

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    pw.Widget row(String l, String r, {bool strong = false}) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(l,
            style: pw.TextStyle(
                fontSize: 8,
                fontWeight: strong ? pw.FontWeight.bold : null)),
        pw.Text(r,
            style: pw.TextStyle(
                fontSize: 8,
                fontWeight: strong ? pw.FontWeight.bold : null)),
      ],
    );

    final divider = pw.Divider(thickness: 0.5, height: 8);
    final hasCustomer =
        (s.customerDocNumber ?? '').isNotEmpty || (s.customerName ?? '').isNotEmpty;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (s.issuerName.isNotEmpty)
              pw.Text(s.issuerName,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            if (s.issuerRuc.isNotEmpty)
              pw.Text('RUC: ${s.issuerRuc}',
                  textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
            pw.Text(s.storeName,
                textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
            if (s.storeAddress.isNotEmpty)
              pw.Text(s.storeAddress,
                  textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
            divider,
            pw.Text(s.docLabel,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.Text(s.fullNumber,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            if (s.isVoided)
              pw.Text('*** ANULADO ***',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.Text('Documento interno, sin validez tributaria',
                textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 6)),
            pw.SizedBox(height: 4),
            pw.Text('Fecha: ${_date(s.createdAt)}', style: const pw.TextStyle(fontSize: 8)),
            if (hasCustomer) ...[
              if ((s.customerName ?? '').isNotEmpty)
                pw.Text('Cliente: ${s.customerName}', style: const pw.TextStyle(fontSize: 8)),
              if ((s.customerDocNumber ?? '').isNotEmpty)
                pw.Text('${s.customerDocType ?? 'Doc.'}: ${s.customerDocNumber}',
                    style: const pw.TextStyle(fontSize: 8)),
            ],
            divider,
            pw.Text('Precios unitarios sin IGV',
                style: const pw.TextStyle(fontSize: 6)),
            pw.SizedBox(height: 2),
            for (final i in s.items) ...[
              pw.Text(i.productName,
                  style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
              row(
                '${_qty(i.quantity)} ${i.unitCode} x ${_price(i.unitPriceNet)}',
                _money(i.lineNet),
              ),
              pw.SizedBox(height: 3),
            ],
            divider,
            row('Op. gravada (sin IGV)', _money(s.subtotal)),
            row('IGV 18%', _money(s.igv)),
            row('TOTAL', _money(s.total), strong: true),
            divider,
            row('Pago (${s.payment.label})', _money(s.amountReceived)),
            if (s.changeAmount > 0) row('Vuelto', _money(s.changeAmount)),
            if (s.refundedTotal > 0) row('Total devuelto', _money(s.refundedTotal)),
            pw.SizedBox(height: 6),
            pw.Text('¡Gracias por su compra!',
                textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
          ],
        ),
      ),
    );

    return doc.save();
  }
}