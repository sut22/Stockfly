import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../services/inventory_service.dart';

class ProductInventoryAlertSettings extends StatefulWidget {
  final String productId;
  final String organizationId;
  final String warehouseId;
  final String? productName; // Optional fallback name
  final String? productSku;  // Optional fallback SKU
  final double? initialIdealAmount;
  final double? initialAlertThreshold;

  const ProductInventoryAlertSettings({
    super.key,
    required this.productId,
    required this.organizationId,
    required this.warehouseId,
    this.productName,
    this.productSku,
    this.initialIdealAmount,
    this.initialAlertThreshold,
  });

  @override
  State<ProductInventoryAlertSettings> createState() =>
      _ProductInventoryAlertSettingsState();
}

class _ProductInventoryAlertSettingsState
    extends State<ProductInventoryAlertSettings> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _idealController;

  double _alertThreshold = 10.0;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    // Use passed initial values if valid (> 0), otherwise use intelligent fallbacks
    final initialIdeal = (widget.initialIdealAmount != null && widget.initialIdealAmount! > 0)
        ? widget.initialIdealAmount!
        : 50.0;

    final initialThreshold = (widget.initialAlertThreshold != null && widget.initialAlertThreshold! > 0)
        ? widget.initialAlertThreshold!
        : 10.0;

    _idealController = TextEditingController(text: initialIdeal.toStringAsFixed(0));

    // Ensure threshold doesn't exceed the initial ideal amount
    _alertThreshold = initialThreshold > initialIdeal ? initialIdeal : initialThreshold;
  }

  @override
  void dispose() {
    _idealController.dispose();
    super.dispose();
  }

  double get _currentIdealAmount {
    return double.tryParse(_idealController.text.trim()) ?? 1.0;
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final inventoryService = context.read<InventoryService>();
      final ideal = _currentIdealAmount;
      final threshold = _alertThreshold > ideal ? ideal : _alertThreshold;

      await inventoryService.updateInventorySettings(
        organizationId: widget.organizationId,
        warehouseId: widget.warehouseId,
        productId: widget.productId,
        idealAmount: ideal,
        alertThreshold: threshold,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configuración de inventario actualizada.')),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.productName ?? 'Producto ID: ${widget.productId.substring(0, 8)}...';
    final sku = widget.productSku ?? 'SKU no disponible';
    final idealMax = _currentIdealAmount < 1.0 ? 1.0 : _currentIdealAmount;

    if (_alertThreshold > idealMax) {
      _alertThreshold = idealMax;
    }

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Configuración de Alertas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Header Card
              Container(
                padding: const EdgeInsets.all(16),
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
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppTheme.navy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.tune, color: AppTheme.navy),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppTheme.navy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: $sku',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Ideal Amount Input Card
              Container(
                padding: const EdgeInsets.all(20),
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
                    const Text(
                      'Cantidad Ideal',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Define el stock óptimo que este almacén debe mantener para este producto.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _idealController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Cantidad ideal',
                        prefixIcon: Icon(Icons.inventory_2_outlined),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Por favor ingresa la cantidad ideal.';
                        }
                        final n = double.tryParse(value);
                        if (n == null || n <= 0) {
                          return 'Ingresa un número válido mayor a 0.';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Alert Threshold Slider Card
              Container(
                padding: const EdgeInsets.all(20),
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Umbral de Alerta',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: AppTheme.navy,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_alertThreshold.toStringAsFixed(0)} un.',
                            style: const TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Cuando el stock actual caiga por debajo de este valor, se marcará como stock bajo.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    Slider(
                      value: _alertThreshold,
                      min: 1.0,
                      max: idealMax,
                      divisions: idealMax > 1 ? idealMax.toInt() : 1,
                      label: _alertThreshold.toStringAsFixed(0),
                      activeColor: Colors.orange,
                      onChanged: (val) {
                        setState(() {
                          _alertThreshold = val;
                        });
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          Text('1 un.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          Text('Máx (Ideal)', style: TextStyle(color: Colors.grey, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isLoading ? null : _saveSettings,
                  child: _isLoading
                      ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                      : const Text(
                    'Guardar Configuración',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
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