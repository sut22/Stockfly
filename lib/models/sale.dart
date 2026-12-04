double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

class PosProduct {
  final String productId;
  final String sku;
  final String name;
  final String unitCode;
  final String? barcode;
  final double? salePrice;
  final double stock;

  const PosProduct({
    required this.productId,
    required this.sku,
    required this.name,
    required this.unitCode,
    required this.stock,
    this.barcode,
    this.salePrice,
  });

  factory PosProduct.fromMap(Map<String, dynamic> m) => PosProduct(
    productId: m['product_id'] as String,
    sku: m['sku'] as String? ?? '',
    name: m['name'] as String? ?? '',
    unitCode: m['unit_code'] as String? ?? '',
    barcode: m['barcode'] as String?,
    salePrice: (m['sale_price'] as num?)?.toDouble(),
    stock: _d(m['stock']),
  );
}

enum SalePayment { cash, yapePlin, card }

extension SalePaymentX on SalePayment {
  String get value => switch (this) {
    SalePayment.cash => 'cash',
    SalePayment.yapePlin => 'yape_plin',
    SalePayment.card => 'card',
  };

  String get label => switch (this) {
    SalePayment.cash => 'Efectivo',
    SalePayment.yapePlin => 'Yape/Plin',
    SalePayment.card => 'Tarjeta',
  };

  static SalePayment parse(String? v) => SalePayment.values.firstWhere(
        (p) => p.value == v,
    orElse: () => SalePayment.cash,
  );
}

class SaleLineReceipt {
  final String id;
  final String productName;
  final String productSku;
  final String unitCode;
  final double quantity;
  final double returnedQuantity;
  final double unitPriceNet;
  final double lineNet;
  final double lineTotal;

  const SaleLineReceipt({
    required this.id,
    required this.productName,
    required this.productSku,
    required this.unitCode,
    required this.quantity,
    required this.returnedQuantity,
    required this.unitPriceNet,
    required this.lineNet,
    required this.lineTotal,
  });

  /// Cantidad que todavía se puede devolver.
  double get remaining => quantity - returnedQuantity;

  factory SaleLineReceipt.fromMap(Map<String, dynamic> m) => SaleLineReceipt(
    id: m['id']?.toString() ?? '',
    productName: m['product_name'] as String? ?? '',
    productSku: m['product_sku'] as String? ?? '',
    unitCode: m['unit_code'] as String? ?? '',
    quantity: _d(m['quantity']),
    returnedQuantity: _d(m['returned_quantity']),
    unitPriceNet: _d(m['unit_price_net']),
    lineNet: _d(m['line_net']),
    lineTotal: _d(m['line_total']),
  );
}

class SaleReturnRecord {
  final String id;
  final String kind; // void | return
  final String reason;
  final double refundTotal;
  final DateTime createdAt;
  final String userName;

  const SaleReturnRecord({
    required this.id,
    required this.kind,
    required this.reason,
    required this.refundTotal,
    required this.createdAt,
    required this.userName,
  });

  bool get isVoid => kind == 'void';

  factory SaleReturnRecord.fromMap(Map<String, dynamic> m) => SaleReturnRecord(
    id: m['id']?.toString() ?? '',
    kind: m['kind'] as String? ?? 'return',
    reason: m['reason'] as String? ?? '',
    refundTotal: _d(m['refund_total']),
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
    userName: m['user_name'] as String? ?? '',
  );
}

class SaleReceipt {
  final String id;
  final String docType;
  final String series;
  final int number;
  final String status; // completed | voided
  final DateTime createdAt;
  final String storeName;
  final String storeAddress;
  final String issuerName;
  final String issuerRuc;
  final String? customerDocType;
  final String? customerDocNumber;
  final String? customerName;
  final double subtotal;
  final double igv;
  final double total;
  final SalePayment payment;
  final double amountReceived;
  final double changeAmount;
  final List<SaleLineReceipt> items;
  final List<SaleReturnRecord> returns;

  const SaleReceipt({
    required this.id,
    required this.docType,
    required this.series,
    required this.number,
    required this.status,
    required this.createdAt,
    required this.storeName,
    required this.storeAddress,
    required this.issuerName,
    required this.issuerRuc,
    required this.subtotal,
    required this.igv,
    required this.total,
    required this.payment,
    required this.amountReceived,
    required this.changeAmount,
    required this.items,
    this.returns = const [],
    this.customerDocType,
    this.customerDocNumber,
    this.customerName,
  });

  String get fullNumber => '$series-${number.toString().padLeft(6, '0')}';

  String get docLabel => docType == 'factura' ? 'FACTURA' : 'BOLETA DE VENTA';

  bool get isVoided => status == 'voided';

  double get refundedTotal => returns.fold(0, (s, r) => s + r.refundTotal);

  bool get hasPendingItems => items.any((i) => i.remaining > 0);

  factory SaleReceipt.fromMap(Map<String, dynamic> m) {
    final store = m['stores'] is Map ? m['stores'] as Map : const {};
    final rawItems = m['sale_items'] is List ? m['sale_items'] as List : const [];
    final rawReturns = m['returns'] is List ? m['returns'] as List : const [];

    return SaleReceipt(
      id: m['id'] as String,
      docType: m['doc_type'] as String? ?? 'boleta',
      series: m['series'] as String? ?? '',
      number: (m['number'] as num?)?.toInt() ?? 0,
      status: m['status'] as String? ?? 'completed',
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      storeName: store['name']?.toString() ?? '',
      storeAddress: store['address']?.toString() ?? '',
      issuerName: store['issuer_name']?.toString() ?? '',
      issuerRuc: store['issuer_ruc']?.toString() ?? '',
      customerDocType: m['customer_doc_type'] as String?,
      customerDocNumber: m['customer_doc_number'] as String?,
      customerName: m['customer_name'] as String?,
      subtotal: _d(m['subtotal']),
      igv: _d(m['igv']),
      total: _d(m['total']),
      payment: SalePaymentX.parse(m['payment_method'] as String?),
      amountReceived: _d(m['amount_received']),
      changeAmount: _d(m['change_amount']),
      items: rawItems
          .map((e) => SaleLineReceipt.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      returns: rawReturns
          .map((e) => SaleReturnRecord.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

/// Fila del historial de ventas.
class SaleSummary {
  final String id;
  final String docType;
  final String series;
  final int number;
  final String status;
  final double total;
  final double refundedTotal;
  final SalePayment payment;
  final String? customerName;
  final String? customerDocNumber;
  final String userName;
  final DateTime createdAt;

  const SaleSummary({
    required this.id,
    required this.docType,
    required this.series,
    required this.number,
    required this.status,
    required this.total,
    required this.refundedTotal,
    required this.payment,
    required this.userName,
    required this.createdAt,
    this.customerName,
    this.customerDocNumber,
  });

  String get fullNumber => '$series-${number.toString().padLeft(6, '0')}';

  bool get isVoided => status == 'voided';

  factory SaleSummary.fromMap(Map<String, dynamic> m) => SaleSummary(
    id: m['id'] as String,
    docType: m['doc_type'] as String? ?? 'boleta',
    series: m['series'] as String? ?? '',
    number: (m['number'] as num?)?.toInt() ?? 0,
    status: m['status'] as String? ?? 'completed',
    total: _d(m['total']),
    refundedTotal: _d(m['refunded_total']),
    payment: SalePaymentX.parse(m['payment_method'] as String?),
    customerName: m['customer_name'] as String?,
    customerDocNumber: m['customer_doc_number'] as String?,
    userName: m['user_name'] as String? ?? '',
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
  );
}