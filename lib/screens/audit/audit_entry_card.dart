// lib/screens/audit/audit_entry_card.dart

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/movement_audit_entry.dart';

/// Tarjeta de solo lectura de un movimiento de auditoría.
/// [showProduct] muestra el producto (auditoría general).
class AuditEntryCard extends StatelessWidget {
  final MovementAuditEntry entry;
  final bool showProduct;

  const AuditEntryCard({
    super.key,
    required this.entry,
    this.showProduct = false,
  });

  static IconData iconFor(AuditOperation op) {
    switch (op) {
      case AuditOperation.purchase:
        return Icons.local_shipping_outlined;
      case AuditOperation.sale:
        return Icons.point_of_sale;
      case AuditOperation.entry:
        return Icons.arrow_downward_rounded;
      case AuditOperation.exit:
        return Icons.arrow_upward_rounded;
      case AuditOperation.waste:
        return Icons.delete_outline_rounded;
      case AuditOperation.adjustment:
        return Icons.rule;
    }
  }

  static Color colorFor(AuditOperation op) {
    switch (op) {
      case AuditOperation.purchase:
        return Colors.teal;
      case AuditOperation.sale:
        return Colors.blue;
      case AuditOperation.entry:
        return Colors.green;
      case AuditOperation.exit:
        return Colors.orange;
      case AuditOperation.waste:
        return Colors.red;
      case AuditOperation.adjustment:
        return Colors.purple;
    }
  }

  String _qty() {
    final v = entry.signedQuantity;
    final text = v == v.roundToDouble() ? v.toInt().toString() : '$v';

    if (entry.operation == AuditOperation.adjustment) return 'Conteo: $text';
    return v > 0 ? '+$text' : text;
  }

  @override
  Widget build(BuildContext context) {
    final color = colorFor(entry.operation);
    final confirmed = entry.status == 'confirmed';
    final hasNotes = entry.notes.isNotEmpty;
    final hasProduct = showProduct && entry.productName != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(iconFor(entry.operation), color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.operation.label,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navy,
                      ),
                    ),
                    if (hasProduct)
                      Text(
                        '${entry.productName}'
                            '${(entry.productSku ?? '').isEmpty ? '' : ' · ${entry.productSku}'}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                _qty(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _line(Icons.schedule, entry.formattedDateTime),
          _line(Icons.person_outline, entry.userName),
          _line(
            entry.operation == AuditOperation.sale
                ? Icons.storefront_outlined
                : Icons.warehouse_outlined,
            entry.location,
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: hasNotes
                  ? Colors.grey.shade100
                  : Colors.orange.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Justificación: ',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: hasNotes
                        ? entry.notes
                        : 'Sin justificación registrada',
                    style: hasNotes
                        ? null
                        : TextStyle(color: Colors.orange.shade800),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: (confirmed ? Colors.green : Colors.orange)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                entry.statusLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: confirmed
                      ? Colors.green.shade700
                      : Colors.orange.shade700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: Colors.grey.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: Colors.grey.shade800, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}