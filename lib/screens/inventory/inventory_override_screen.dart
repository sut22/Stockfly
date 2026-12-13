/*
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/services/inventory_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/inventory_item.dart';

class InventoryOverrideScreen extends StatefulWidget {
  final String organizationId;
  final String warehouseId;
  final String productId;
  final InventoryItem item;
  final String productName;
  final String productSku;

  const InventoryOverrideScreen({
    super.key,
    required this.organizationId,
    required this.warehouseId,
    required this.productId,
    required this.item,
    required this.productName,
    required this.productSku,
  });

  @override
  State<InventoryOverrideScreen> createState() => _InventoryOverrideScreenState();
}

class _InventoryOverrideScreenState extends State<InventoryOverrideScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final _descriptionController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    _amountController = TextEditingController(
      text: widget.item.amount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveOverride() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final newAmount = double.parse(_amountController.text.trim());
      final description = _descriptionController.text.trim();

      await context.read < InventoryService > ().overrideInventoryCountWarehouse (
        organizationId: widget.organizationId,
        warehouseId: widget.warehouseId,
        productId: widget.productId,
        newAmount: newAmount,
        description: description,
      );

      debugPrint('Override $newAmount for ${widget.productId} (description: $description)');

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar ajuste: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajuste de Inventario'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.productName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              Text(
                'SKU: ${widget.productSku} • Stock actual: ${widget.item.amount.toStringAsFixed(0)}',
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Nueva cantidad en almacén',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  final parsed = double.tryParse((val ?? '').trim());
                  if (parsed == null || parsed < 0) {
                    return 'Ingresa una cantidad válida mayor o igual a 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Motivo del ajuste (opcional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _saveOverride,
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Text('Guardar ajuste'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
*/


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/screens/count_dispute/count_dispute_screen.dart';
import 'package:stockfly/services/inventory_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/inventory_item.dart';

class InventoryOverrideScreen extends StatefulWidget {
  final String organizationId;
  final String warehouseId;
  final String productId;
  final InventoryItem item;
  final String productName;
  final String productSku;

  const InventoryOverrideScreen({
    super.key,
    required this.organizationId,
    required this.warehouseId,
    required this.productId,
    required this.item,
    required this.productName,
    required this.productSku,
  });

  @override
  State<InventoryOverrideScreen> createState() => _InventoryOverrideScreenState();
}

class _InventoryOverrideScreenState extends State<InventoryOverrideScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final _descriptionController = TextEditingController();
  bool _saving = false;
  bool _hasDescription = false;

  static const Color _purpleAccent = Color(0xFF8F63F3);
  static const Color _minusRed = Color(0xFFFF8080);
  static const Color _plusGreen = Color(0xFF6EE77B);
  static const Color _lineGreen = Color(0xFF84CC16);

  @override
  void initState() {
    super.initState();

    final initialAmount = widget.item.amount < 0 ? 0.0 : widget.item.amount;
    _amountController = TextEditingController(
      text: _formatAmount(initialAmount),
    );

    _descriptionController.addListener(_onDescriptionChanged);
  }

  void _onDescriptionChanged() {
    final hasText = _descriptionController.text.trim().isNotEmpty;
    if (hasText != _hasDescription) {
      setState(() => _hasDescription = hasText);
    }
  }

  String _formatAmount(double value) {
    final clamped = value < 0 ? 0.0 : value;
    if (clamped == clamped.truncateToDouble()) {
      return clamped.toStringAsFixed(0);
    }
    return clamped.toStringAsFixed(2);
  }

  double _currentAmount() {
    final parsed = double.tryParse(_amountController.text.trim()) ?? 0.0;
    return parsed < 0 ? 0.0 : parsed;
  }

  void _stepAmount(double delta) {
    final next = (_currentAmount() + delta).clamp(0.0, double.infinity);
    setState(() {
      _amountController.text = _formatAmount(next);
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.removeListener(_onDescriptionChanged);
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _uploadManualCount() async {
    if (!_hasDescription) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final newAmount = _currentAmount();
      final description = _descriptionController.text.trim();

      await context.read<InventoryService>().saveManualCount(
        organizationId: widget.organizationId,
        warehouseId: widget.warehouseId,
        productId: widget.productId,
        newAmount: newAmount,
        reason: description,
      );

      debugPrint(
        'Override $newAmount for ${widget.productId} (description: $description)',
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CountDisputeScreen(
            organizationId: widget.organizationId,
            warehouseId: widget.warehouseId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar ajuste: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _hasDescription && !_saving;
    final currentVal = _currentAmount();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Registrar conteo manual',style: TextStyle(fontWeight: FontWeight.bold),),
        //backgroundColor: const Color(0xFFC4B5FD),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                widget.productName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'SKU: ${widget.productSku}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 7),
              /*
              Container(
                height: 5,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: _lineGreen,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 10),
              */
              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey.shade700,
                  ),
                  children: [
                    const TextSpan(text: 'Stock actual: '),
                    TextSpan(
                      text: widget.item.amount.toStringAsFixed(0),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Cantidad contada:',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _StepperButton(
                    label: '-1',
                    color: _minusRed,
                    onTap: currentVal > 0 && !_saving
                        ? () => _stepAmount(-1)
                        : null,
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 110,
                    child: TextFormField(
                      controller: _amountController,
                      enabled: !_saving,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w500,
                        color: Colors.black,
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,2}'),
                        ),
                      ],
                      onChanged: (val) {
                        final parsed = double.tryParse(val.trim());
                        if (parsed != null && parsed < 0) {
                          _amountController.text = '0';
                          _amountController.selection =
                          const TextSelection.collapsed(offset: 1);
                        }
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 8,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Colors.black,
                            width: 1.8,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _purpleAccent,
                            width: 2,
                          ),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Colors.red,
                            width: 1.8,
                          ),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: Colors.red,
                            width: 2,
                          ),
                        ),
                      ),
                      validator: (val) {
                        final parsed = double.tryParse((val ?? '').trim());
                        if (parsed == null || parsed < 0) {
                          return '≥ 0';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  _StepperButton(
                    label: '+1',
                    color: _plusGreen,
                    onTap: !_saving ? () => _stepAmount(1) : null,
                  ),
                ],
              ),
              const SizedBox(height: 7),
              const Text(
                'Esta acción creará una disputa por conteo manual. Al menos dos usuarios deberán registrar conteos manuales para dicha disputa con resultados iguales para que un superior pueda aprobar el cambio y este se vea reflejado en el stock del almacén',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 15),
              TextFormField(
                controller: _descriptionController,
                enabled: !_saving,
                maxLines: 2,
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: 'Motivo del ajuste (obligatorio)',
                  hintStyle: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 16,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Colors.black,
                      width: 1.8,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: _purpleAccent,
                      width: 2,
                    ),
                  ),
                ),
                validator: (val) {
                  if ((val ?? '').trim().isEmpty) {
                    return 'Se necesita rellenar el motivo del ajuste en el inventario';
                  }
                  return null;
                },
              ),
              if (!_hasDescription) ...[
                const SizedBox(height: 8),
                const Text(
                  'Se necesita rellenar el motivo del ajuste en el inventario',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: canSubmit ? _uploadManualCount : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _purpleAccent,
                    disabledBackgroundColor: Colors.grey.shade300,
                    foregroundColor: Colors.black87,
                    disabledForegroundColor: Colors.grey.shade600,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: canSubmit ? Colors.black : Colors.grey.shade400,
                        width: 1.8,
                      ),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                      : const Text(
                    'Registar conteo manual',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _StepperButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onTap != null;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.45,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.black, width: 1.4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}