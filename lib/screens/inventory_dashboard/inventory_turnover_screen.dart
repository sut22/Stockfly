import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_dashboard_model.dart';
import '../../services/inventory_dashboard_service.dart';
import '../../services/inventory_report_service.dart';
import 'widgets/report_export_button.dart';

class InventoryTurnoverScreen extends StatefulWidget {
  final DateTime startDate;
  final DateTime endDate;

  const InventoryTurnoverScreen({
    super.key,
    required this.startDate,
    required this.endDate,
  });

  @override
  State<InventoryTurnoverScreen> createState() =>
      _InventoryTurnoverScreenState();
}

class _InventoryTurnoverScreenState extends State<InventoryTurnoverScreen> {
  final InventoryDashboardService _service = InventoryDashboardService();

  final InventoryReportService _reportService = InventoryReportService();

  final TextEditingController _searchController = TextEditingController();

  late Future<List<ProductTurnover>> _future;

  String _search = '';
  String _filter = 'all';

  // ============================================
  // INICIALIZACIÓN
  // ============================================

  @override
  void initState() {
    super.initState();
    _loadTurnover();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ============================================
  // CARGA DE DATOS
  // ============================================

  void _loadTurnover() {
    _future = _service.getInventoryTurnover(
      startDate: widget.startDate,
      endDate: widget.endDate,
      limit: 1000,
    );
  }

  Future<void> _refresh() async {
    setState(_loadTurnover);

    try {
      await _future;
    } catch (_) {
      // FutureBuilder mostrará el error.
    }
  }

  // ============================================
  // FORMATOS
  // ============================================

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  String _quantity(double? value) {
    if (value == null) return 'N/D';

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

  String _quantityWithUnit(double? value, String unit) {
    if (value == null) return 'N/D';

    return '${_quantity(value)} ${_unit(unit)}';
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
  // ESTADOS DE ROTACIÓN
  // ============================================

  bool _hasRotation(ProductTurnover product) {
    return product.hasCalculatedRotation && product.turnoverRate! > 0;
  }

  bool _hasZeroRotation(ProductTurnover product) {
    return product.hasCalculatedRotation && product.turnoverRate == 0;
  }

  bool _hasInsufficientHistory(ProductTurnover product) {
    return !product.historyComplete ||
        product.rotationStatus == 'insufficient_history';
  }

  String _rotationLabel(ProductTurnover product) {
    if (_hasInsufficientHistory(product)) {
      return 'Historial insuficiente';
    }

    if (_hasRotation(product)) {
      return 'Con rotación';
    }

    if (_hasZeroRotation(product)) {
      return 'Sin movimiento neto';
    }

    return 'Rotación no calculable';
  }

  Color _rotationColor(ProductTurnover product) {
    if (_hasRotation(product)) {
      return Colors.green.shade700;
    }

    if (_hasZeroRotation(product)) {
      return Colors.orange.shade800;
    }

    if (_hasInsufficientHistory(product)) {
      return Colors.orange.shade800;
    }

    return Colors.grey.shade700;
  }

  // ============================================
  // BÚSQUEDA Y FILTROS
  // ============================================

  List<ProductTurnover> _filterProducts(List<ProductTurnover> products) {
    final query = _normalize(_search);

    final result = products.where((product) {
      final matchesSearch =
          _normalize(product.productName).contains(query) ||
          _normalize(product.sku).contains(query);

      if (!matchesSearch) return false;

      switch (_filter) {
        case 'rotation':
          return _hasRotation(product);

        case 'zero':
          return _hasZeroRotation(product);

        case 'missing':
          return _hasInsufficientHistory(product);

        case 'unavailable':
          return !product.hasCalculatedRotation &&
              !_hasInsufficientHistory(product);

        default:
          return true;
      }
    }).toList();

    result.sort((a, b) {
      final aRate = a.hasCalculatedRotation ? a.turnoverRate : null;

      final bRate = b.hasCalculatedRotation ? b.turnoverRate : null;

      if (aRate != null && bRate == null) {
        return -1;
      }

      if (aRate == null && bRate != null) {
        return 1;
      }

      if (aRate != null && bRate != null) {
        final comparison = bRate.compareTo(aRate);

        if (comparison != 0) return comparison;
      }

      final salesComparison = b.netSales.compareTo(a.netSales);

      if (salesComparison != 0) {
        return salesComparison;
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
  // PERÍODO DEL REPORTE
  // ============================================

  Widget _buildPeriod() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Row(
        children: [
          const Icon(Icons.calendar_month_outlined, color: AppTheme.navy),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Período del reporte',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),

                const SizedBox(height: 4),

                Text(
                  '${_formatDate(widget.startDate)} — '
                  '${_formatDate(widget.endDate)}',
                  style: const TextStyle(
                    color: AppTheme.navy,
                    fontWeight: FontWeight.bold,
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
  // ADVERTENCIA DE HISTORIAL
  // ============================================

  Widget _buildHistoryWarning(List<ProductTurnover> products) {
    final missing = products.where(_hasInsufficientHistory).length;

    if (missing == 0) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.history, color: Colors.orange.shade800),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Historial insuficiente',
                  style: TextStyle(
                    color: Colors.orange.shade900,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 6),

                Text(
                  '$missing productos no cuentan con '
                  'historial completo para el período '
                  'seleccionado.',
                  style: const TextStyle(fontSize: 12),
                ),

                const SizedBox(height: 6),

                const Text(
                  'N/D significa que la rotación no puede '
                  'calcularse; no equivale a cero.',
                  style: TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // INDICADORES DEL REPORTE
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

          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildSummary(List<ProductTurnover> products) {
    final calculated = products.where((p) => p.hasCalculatedRotation).length;

    final withRotation = products.where(_hasRotation).length;

    final zeroRotation = products.where(_hasZeroRotation).length;

    final unavailable = products.length - calculated;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      mainAxisExtent: 130,
      children: [
        _buildSummaryCard(
          label: 'Productos consultados',
          value: products.length,
          icon: Icons.inventory_2_outlined,
          color: AppTheme.navy,
        ),

        _buildSummaryCard(
          label: 'Con rotación',
          value: withRotation,
          icon: Icons.trending_up,
          color: Colors.green.shade700,
        ),

        _buildSummaryCard(
          label: 'Sin movimiento neto',
          value: zeroRotation,
          icon: Icons.remove_circle_outline,
          color: Colors.orange.shade800,
        ),

        _buildSummaryCard(
          label: 'Rotación no disponible',
          value: unavailable,
          icon: Icons.history,
          color: Colors.grey.shade700,
        ),
      ],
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
        _buildFilterChip('rotation', 'Con rotación'),
        _buildFilterChip('zero', 'Sin movimiento neto'),
        _buildFilterChip('missing', 'Historial insuficiente'),
        _buildFilterChip('unavailable', 'Otros no calculables'),
      ],
    );
  }

  // ============================================
  // MÉTRICAS POR PRODUCTO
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

  Widget _buildProductCard(ProductTurnover product) {
    final color = _rotationColor(product);

    final rate = product.hasCalculatedRotation
        ? '${product.turnoverRate!.toStringAsFixed(2)}x'
        : 'N/D';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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

              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    rate,
                    style: TextStyle(
                      color: product.hasCalculatedRotation
                          ? color
                          : Colors.grey.shade600,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const Text(
                    'Rotación',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),

          const Divider(height: 28),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildMetric(
                  label: 'Ventas netas',
                  value: _quantityWithUnit(product.netSales, product.unitCode),
                ),
              ),

              Expanded(
                child: _buildMetric(
                  label: 'Stock actual',
                  value: _quantityWithUnit(
                    product.currentStock,
                    product.unitCode,
                  ),
                ),
              ),

              Expanded(
                child: _buildMetric(
                  label: 'Stock promedio',
                  value: _quantityWithUnit(
                    product.averageStock,
                    product.unitCode,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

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
                  product.hasCalculatedRotation
                      ? Icons.analytics_outlined
                      : Icons.info_outline,
                  color: color,
                  size: 16,
                ),

                const SizedBox(width: 6),

                Flexible(
                  child: Text(
                    _rotationLabel(product),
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
  // INFORMACIÓN DEL CÁLCULO
  // ============================================

  Widget _buildFormulaInformation() {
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
              'Rotación = ventas netas del período '
              '÷ stock promedio ponderado. '
              'El stock actual corresponde al momento '
              'de la consulta.',
              style: TextStyle(color: AppTheme.navy, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // ESTADOS DE ERROR Y SIN RESULTADOS
  // ============================================

  Widget _buildError(Object? error) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),

          const SizedBox(height: 12),

          const Text(
            'No se pudo cargar el reporte',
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
          Icon(Icons.search_off, color: Colors.grey, size: 48),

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
  // PANTALLA PRINCIPAL
  // ============================================

  String _exportFilterLabel() {
    final label = switch (_filter) {
      'rotation' => 'Con rotación',
      'zero' => 'Sin movimiento neto',
      'missing' => 'Historial insuficiente',
      'unavailable' => 'Otros no calculables',
      _ => 'Todos',
    };
    final search = _search.trim();
    return search.isEmpty ? label : '$label | Búsqueda: $search';
  }

  Widget _buildExportButton() {
    return FutureBuilder<List<ProductTurnover>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError ||
            !snapshot.hasData) {
          return const IconButton(
            tooltip: 'Exportar reporte',
            onPressed: null,
            icon: Icon(Icons.file_download_outlined),
          );
        }

        final products = _filterProducts(snapshot.data!);
        final label = _exportFilterLabel();

        return ReportExportButton(
          reportTitle: 'Rotación de inventario',
          enabled: products.isNotEmpty,
          fileNameBuilder: (extension) => _reportService.buildFileName(
            report: 'Rotacion',
            extension: extension,
          ),
          generatePdf: () => _reportService.generateTurnoverPdf(
            products: products,
            startDate: widget.startDate,
            endDate: widget.endDate,
            filterLabel: label,
          ),
          generateExcel: () => _reportService.generateTurnoverExcel(
            products: products,
            startDate: widget.startDate,
            endDate: widget.endDate,
            filterLabel: label,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,

      appBar: AppBar(
        title: const Text('Rotación de inventario'),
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
        child: FutureBuilder<List<ProductTurnover>>(
          future: _future,

          builder: (context, snapshot) {
            final allProducts = snapshot.data ?? <ProductTurnover>[];

            final products = _filterProducts(allProducts);

            return RefreshIndicator(
              onRefresh: _refresh,

              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),

                padding: const EdgeInsets.all(16),

                children: [
                  const Text(
                    'Análisis de rotación',
                    style: TextStyle(
                      color: AppTheme.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Evalúa el movimiento de los productos '
                    'de todos los almacenes.',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 20),

                  _buildPeriod(),

                  const SizedBox(height: 16),

                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Center(
                        child: CircularProgressIndicator(color: AppTheme.navy),
                      ),
                    )
                  else if (snapshot.hasError)
                    _buildError(snapshot.error)
                  else ...[
                    _buildHistoryWarning(allProducts),

                    _buildSummary(allProducts),

                    const SizedBox(height: 16),

                    _buildFormulaInformation(),

                    const SizedBox(height: 16),

                    _buildSearch(),

                    const SizedBox(height: 12),

                    _buildFilters(),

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
                      'Ordenados por rotación calculada. '
                      'Hasta 1000 productos por consulta.',
                      style: TextStyle(color: Colors.grey, fontSize: 11),
                    ),

                    const SizedBox(height: 16),

                    if (products.isEmpty)
                      _buildEmpty()
                    else
                      for (final product in products)
                        _buildProductCard(product),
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
