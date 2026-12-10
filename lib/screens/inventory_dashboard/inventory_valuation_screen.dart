import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_dashboard_model.dart';
import '../../services/inventory_dashboard_service.dart';
import '../../services/inventory_report_service.dart';
import 'widgets/report_export_button.dart';

class InventoryValuationScreen extends StatefulWidget {
  const InventoryValuationScreen({super.key});

  @override
  State<InventoryValuationScreen> createState() =>
      _InventoryValuationScreenState();
}

class _InventoryValuationScreenState extends State<InventoryValuationScreen> {
  final InventoryDashboardService _service = InventoryDashboardService();

  final InventoryReportService _reportService = InventoryReportService();

  final TextEditingController _searchController = TextEditingController();

  late Future<InventoryDashboard> _future;

  String _search = '';
  String _filter = 'all';
  String _sort = 'desc';

  // ============================================
  // INICIALIZACIÓN
  // ============================================

  @override
  void initState() {
    super.initState();
    _loadValuation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ============================================
  // CARGA DE DATOS
  // ============================================

  void _loadValuation() {
    _future = _service.getLast30DaysDashboard(limit: 10);
  }

  Future<void> _refresh() async {
    setState(_loadValuation);

    try {
      await _future;
    } catch (_) {
      // FutureBuilder mostrará el error.
    }
  }

  // ============================================
  // FORMATOS
  // ============================================

  String _money(double? value) {
    if (value == null || !value.isFinite) {
      return 'N/D';
    }

    final parts = value.abs().toStringAsFixed(2).split('.');

    final integer = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

    final sign = value < 0 ? '-' : '';

    return 'S/ $sign$integer.${parts[1]}';
  }

  String _quantity(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  String _unit(String value) {
    return value == 'UNIDAD' ? 'UND' : value;
  }

  String _formatDate(DateTime date) {
    final peru = date.toUtc().subtract(const Duration(hours: 5));

    final day = peru.day.toString().padLeft(2, '0');
    final month = peru.month.toString().padLeft(2, '0');
    final hour = peru.hour.toString().padLeft(2, '0');
    final minute = peru.minute.toString().padLeft(2, '0');

    return '$day/$month/${peru.year} $hour:$minute';
  }

  String _normalize(String value) {
    return value
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
  }

  // ============================================
  // ESTADOS DE VALORIZACIÓN
  // ============================================

  bool _isValued(ProductValuation product) {
    return product.inventoryValue != null && product.currentStock >= 0;
  }

  bool _isMissingCost(ProductValuation product) {
    return !product.hasAcquisitionCost || product.acquisitionCost == null;
  }

  bool _hasNegativeStock(ProductValuation product) {
    return product.currentStock < 0;
  }

  String _valuationLabel(ProductValuation product) {
    if (_hasNegativeStock(product)) {
      return 'Stock negativo';
    }

    if (product.currentStock == 0) {
      return 'Sin existencias';
    }

    if (_isMissingCost(product)) {
      return 'Sin costo registrado';
    }

    if (_isValued(product)) {
      return 'Producto valorizado';
    }

    return 'Valorización no disponible';
  }

  Color _valuationColor(ProductValuation product) {
    if (_hasNegativeStock(product)) {
      return Colors.red.shade700;
    }

    if (product.currentStock == 0) {
      return Colors.grey.shade700;
    }

    if (_isMissingCost(product)) {
      return Colors.orange.shade800;
    }

    if (_isValued(product)) {
      return Colors.green.shade700;
    }

    return Colors.grey.shade700;
  }

  // ============================================
  // FILTROS Y ORDENAMIENTO
  // ============================================

  List<ProductValuation> _filterProducts(List<ProductValuation> products) {
    final query = _normalize(_search);

    final result = products.where((product) {
      final matchesSearch =
          _normalize(product.productName).contains(query) ||
          _normalize(product.sku).contains(query);

      if (!matchesSearch) return false;

      switch (_filter) {
        case 'valued':
          return _isValued(product);

        case 'missing':
          return _isMissingCost(product);

        case 'negative':
          return _hasNegativeStock(product);

        default:
          return true;
      }
    }).toList();

    result.sort((a, b) {
      if (_sort == 'name') {
        return a.productName.compareTo(b.productName);
      }

      final aValue = a.inventoryValue;
      final bValue = b.inventoryValue;

      // Los productos sin valor siempre quedan al final.
      if (aValue == null && bValue != null) {
        return 1;
      }

      if (aValue != null && bValue == null) {
        return -1;
      }

      if (aValue != null && bValue != null) {
        final comparison = _sort == 'asc'
            ? aValue.compareTo(bValue)
            : bValue.compareTo(aValue);

        if (comparison != 0) {
          return comparison;
        }
      }

      return a.productName.compareTo(b.productName);
    });

    return result;
  }

  // ============================================
  // ESTILOS GENERALES
  // ============================================

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.04),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );

  // ============================================
  // VALORIZACIÓN TOTAL
  // ============================================

  Widget _buildTotalCard(InventoryDashboard dashboard) {
    final summary = dashboard.summary;
    final coverage = summary.valuationCoveragePercentage;

    final progress = ((coverage ?? 0) / 100).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.navy,
        borderRadius: BorderRadius.circular(16),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  summary.isValuationComplete
                      ? 'Valorización actual'
                      : 'Valorización actual parcial',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),

              const Icon(
                Icons.account_balance_wallet_outlined,
                color: Colors.white,
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            _money(summary.totalInventoryValue),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              const Expanded(
                child: Text(
                  'Cobertura de valorización',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),

              Text(
                coverage == null ? 'N/D' : '${coverage.toStringAsFixed(2)}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation(Colors.white),
          ),

          const SizedBox(height: 12),

          Text(
            '${summary.valuedProducts} de '
            '${summary.totalProducts} productos valorizados',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),

          if (!summary.isValuationComplete) ...[
            const SizedBox(height: 12),

            const Text(
              'El importe no representa el valor '
              'completo del inventario.',
              style: TextStyle(color: Colors.amberAccent, fontSize: 12),
            ),
          ],

          const Divider(height: 28, color: Colors.white24),

          const Text(
            'Stock actual de todos los almacenes',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ============================================
  // INDICADORES
  // ============================================

  Widget _buildSummaryCard({
    required String label,
    required int value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),

          const SizedBox(height: 10),

          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 4),

          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildSummary(InventorySummary summary) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      mainAxisExtent: 135,

      children: [
        _buildSummaryCard(
          label: 'Productos activos',
          value: summary.totalProducts,
          icon: Icons.inventory_2_outlined,
          color: AppTheme.navy,
        ),

        _buildSummaryCard(
          label: 'Productos valorizados',
          value: summary.valuedProducts,
          icon: Icons.check_circle_outline,
          color: Colors.green.shade700,
        ),

        _buildSummaryCard(
          label: 'Sin costo registrado',
          value: summary.productsWithoutCost,
          icon: Icons.info_outline,
          color: Colors.orange.shade800,
        ),

        _buildSummaryCard(
          label: 'Stock negativo',
          value: summary.negativeStockProducts,
          icon: Icons.warning_amber_rounded,
          color: Colors.red.shade700,
        ),
      ],
    );
  }

  // ============================================
  // INFORMACIÓN DEL CÁLCULO
  // ============================================

  Widget _buildCalculationInfo() {
    return Container(
      padding: const EdgeInsets.all(14),

      decoration: BoxDecoration(
        color: AppTheme.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),

      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppTheme.navy, size: 20),

          SizedBox(width: 10),

          Expanded(
            child: Text(
              'La valorización utiliza el stock actual '
              'y el último costo de adquisición registrado. '
              'Los productos sin costo no se consideran '
              'como inventario de valor cero.',
              style: TextStyle(color: AppTheme.navy, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // BUSCADOR
  // ============================================

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,

      onChanged: (value) {
        setState(() => _search = value);
      },

      decoration: InputDecoration(
        hintText: 'Buscar producto o SKU',

        prefixIcon: const Icon(Icons.search),

        suffixIcon: _search.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _search = '');
                },
              ),

        filled: true,
        fillColor: Colors.white,

        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  // ============================================
  // FILTROS
  // ============================================

  Widget _buildFilterChip(String value, String label) {
    final selected = _filter == value;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTheme.navy,
      backgroundColor: Colors.white,

      labelStyle: TextStyle(
        color: selected ? Colors.white : AppTheme.navy,
        fontWeight: FontWeight.w500,
        fontSize: 12,
      ),

      onSelected: (_) {
        setState(() => _filter = value);
      },
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,

      children: [
        _buildFilterChip('all', 'Todos'),
        _buildFilterChip('valued', 'Valorizados'),
        _buildFilterChip('missing', 'Sin costo'),
        _buildFilterChip('negative', 'Stock negativo'),
      ],
    );
  }

  // ============================================
  // ORDENAMIENTO
  // ============================================

  Widget _buildSortSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),

      decoration: _cardDecoration,

      child: Row(
        children: [
          const Icon(Icons.sort, color: AppTheme.navy),

          const SizedBox(width: 12),

          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sort,
                isExpanded: true,

                items: const [
                  DropdownMenuItem(
                    value: 'desc',
                    child: Text('Mayor valor de inventario'),
                  ),

                  DropdownMenuItem(
                    value: 'asc',
                    child: Text('Menor valor de inventario'),
                  ),

                  DropdownMenuItem(
                    value: 'name',
                    child: Text('Nombre del producto'),
                  ),
                ],

                onChanged: (value) {
                  if (value == null) return;

                  setState(() => _sort = value);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // MÉTRICAS DEL PRODUCTO
  // ============================================

  Widget _buildMetric({required String label, required String value}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),

        const SizedBox(height: 5),

        Text(
          value,
          style: const TextStyle(
            color: AppTheme.navy,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ============================================
  // TARJETA DEL PRODUCTO
  // ============================================

  Widget _buildProductCard(ProductValuation product) {
    final color = _valuationColor(product);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,

                decoration: BoxDecoration(
                  color: AppTheme.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),

                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppTheme.navy,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      product.sku,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _money(product.inventoryValue),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: product.inventoryValue == null
                            ? Colors.grey.shade600
                            : AppTheme.navy,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const Text(
                      'Valor actual',
                      style: TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const Divider(height: 28),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildMetric(
                  label: 'Stock actual',
                  value:
                      '${_quantity(product.currentStock)} '
                      '${_unit(product.unitCode)}',
                ),
              ),

              Expanded(
                child: _buildMetric(
                  label: 'Costo de adquisición',
                  value: _money(product.acquisitionCost),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            children: [
              const Icon(
                Icons.warehouse_outlined,
                color: Colors.grey,
                size: 16,
              ),

              const SizedBox(width: 6),

              Expanded(
                child: Text(
                  'Almacenes registrados: '
                  '${product.warehouseCount}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
            ],
          ),

          if (product.lastPurchaseAt != null) ...[
            const SizedBox(height: 8),

            Row(
              children: [
                const Icon(
                  Icons.receipt_long_outlined,
                  color: Colors.grey,
                  size: 16,
                ),

                const SizedBox(width: 6),

                Expanded(
                  child: Text(
                    'Última compra: '
                    '${_formatDate(product.lastPurchaseAt!)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),

            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),

            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isValued(product) && product.currentStock > 0
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
                  color: color,
                  size: 16,
                ),

                const SizedBox(width: 6),

                Flexible(
                  child: Text(
                    _valuationLabel(product),
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // MANEJO DE ERRORES
  // ============================================

  Widget _buildError(Object? error) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),

      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),

          const SizedBox(height: 12),

          const Text(
            'No se pudo cargar la valorización',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          Text(
            '$error',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),

      child: Column(
        children: [
          Icon(Icons.search_off, size: 48, color: Colors.grey),

          SizedBox(height: 12),

          Text(
            'No se encontraron productos',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),

          SizedBox(height: 6),

          Text(
            'Prueba con otro producto o filtro.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ============================================
  // EXPORTACIÓN PDF Y EXCEL
  // ============================================

  String _exportFilterLabel() {
    final filterLabel = switch (_filter) {
      'valued' => 'Valorizados',
      'missing' => 'Sin costo',
      'negative' => 'Stock negativo',
      _ => 'Todos',
    };
    final sortLabel = switch (_sort) {
      'asc' => 'Menor valor',
      'name' => 'Nombre del producto',
      _ => 'Mayor valor',
    };
    final searchLabel = _search.trim().isEmpty
        ? ''
        : ' | Búsqueda: ${_search.trim()}';
    return '$filterLabel | Orden: $sortLabel$searchLabel';
  }

  Widget _buildExportButton() {
    return FutureBuilder<InventoryDashboard>(
      future: _future,
      builder: (context, snapshot) {
        final dashboard = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError ||
            dashboard == null) {
          return const IconButton(
            tooltip: 'Exportar reporte',
            onPressed: null,
            icon: Icon(Icons.file_download_outlined),
          );
        }
        final products = _filterProducts(dashboard.valuationDetails);
        final filterLabel = _exportFilterLabel();
        return ReportExportButton(
          reportTitle: 'Valorización de inventario',
          enabled: products.isNotEmpty,
          fileNameBuilder: (extension) => _reportService.buildFileName(
            report: 'Valorizacion',
            extension: extension,
          ),
          generatePdf: () => _reportService.generateValuationPdf(
            dashboard: dashboard,
            products: products,
            filterLabel: filterLabel,
          ),
          generateExcel: () => _reportService.generateValuationExcel(
            dashboard: dashboard,
            products: products,
            filterLabel: filterLabel,
          ),
        );
      },
    );
  }

  // ============================================
  // PANTALLA PRINCIPAL
  // ============================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,

      appBar: AppBar(
        title: const Text('Valorización de inventario'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,

        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          _buildExportButton(),
        ],
      ),

      body: SafeArea(
        child: FutureBuilder<InventoryDashboard>(
          future: _future,

          builder: (context, snapshot) {
            final dashboard = snapshot.data;

            final products = dashboard == null
                ? <ProductValuation>[]
                : _filterProducts(dashboard.valuationDetails);

            return RefreshIndicator(
              onRefresh: _refresh,

              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),

                padding: const EdgeInsets.all(16),

                children: [
                  const Text(
                    'Valor del inventario',
                    style: TextStyle(
                      color: AppTheme.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Consulta el valor económico actual '
                    'de las existencias de tu organización.',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 20),

                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),

                      child: Center(
                        child: CircularProgressIndicator(color: AppTheme.navy),
                      ),
                    )
                  else if (snapshot.hasError)
                    _buildError(snapshot.error)
                  else if (dashboard != null) ...[
                    _buildTotalCard(dashboard),

                    const SizedBox(height: 16),

                    _buildSummary(dashboard.summary),

                    const SizedBox(height: 16),

                    _buildCalculationInfo(),

                    const SizedBox(height: 16),

                    _buildSearch(),

                    const SizedBox(height: 12),

                    _buildFilters(),

                    const SizedBox(height: 12),

                    _buildSortSelector(),

                    const SizedBox(height: 20),

                    Text(
                      '${products.length} productos encontrados',
                      style: const TextStyle(
                        color: AppTheme.navy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 6),

                    const Text(
                      'Los indicadores superiores corresponden '
                      'al inventario consolidado, independientemente '
                      'de los filtros seleccionados.',
                      style: TextStyle(color: Colors.grey, fontSize: 11),
                    ),

                    const SizedBox(height: 16),

                    if (products.isEmpty)
                      _buildEmpty()
                    else
                      for (final product in products)
                        _buildProductCard(product),

                    const SizedBox(height: 12),

                    Center(
                      child: Text(
                        'Actualizado: '
                        '${_formatDate(dashboard.generatedAt)} '
                        '(Perú)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
