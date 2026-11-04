import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Devuelve true si el usuario confirma.
Future<bool> showDeleteProductsDialog(
    BuildContext context,
    List<String> names,
    ) async {
  final single = names.length == 1;
  final preview = names.take(5).toList();
  final extra = names.length - preview.length;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded,
          color: AppTheme.red, size: 40),
      title: Text(single ? 'Eliminar producto' : 'Eliminar ${names.length} productos'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(single
                ? '¿Seguro que quieres eliminar "${names.first}"?'
                : '¿Seguro que quieres eliminar estos productos?'),
            if (!single) ...[
              const SizedBox(height: 8),
              for (final n in preview) Text('• $n'),
              if (extra > 0) Text('… y $extra más'),
            ],
            const SizedBox(height: 12),
            Text(
              'Dejarán de aparecer en el listado. El historial de '
                  'movimientos se conserva.',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );

  return confirmed == true;
}