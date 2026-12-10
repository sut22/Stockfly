import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_dashboard_model.dart';
import '../../services/inventory_dashboard_service.dart';
import 'sales_ranking_screen.dart';
import 'inventory_turnover_screen.dart';
import 'inventory_valuation_screen.dart';

class InventoryDashboardScreen extends StatefulWidget {
  const InventoryDashboardScreen({super.key});

  @override
  State<InventoryDashboardScreen> createState() =>
      _InventoryDashboardScreenState();
}

class _InventoryDashboardScreenState extends State<InventoryDashboardScreen> {
  final InventoryDashboardService _service = InventoryDashboardService();

  static const Color _onlineColor = Color(0xFF00A4B5);

  late Future<InventoryDashboard> _dashboardFuture;

  late DateTime _startDate;
  late DateTime _endDate;

  String _selectedPeriod = '30';

  @override
  void initState() {
    super.initState();

    _endDate = InventoryDashboardService.todayInPeru;

    _startDate = DateTime(_endDate.year, _endDate.month, _endDate.day - 29);

    _loadDashboard();
  }

  // ============================================
  // CARGA DE DATOS
  // ============================================

  void _loadDashboard() {
    _dashboardFuture = _service.getDashboard(
      startDate: _startDate,
      endDate: _endDate,
      limit: 10,
    );
  }

  Future<void> _refreshDashboard() async {
    setState(_loadDashboard);

    try {
      await _dashboardFuture;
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

  String _money(double? value) {
    if (value == null) return 'No disponible';

    return 'S/ ${value.toStringAsFixed(2)}';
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
    switch (value) {
      case 'UNIDAD':
        return 'UND';
      default:
        return value;
    }
  }

  // ============================================
  // FILTROS DE FECHA
  // ============================================

  Future<void> _changePeriod(String? value) async {
    if (value == null) return;

    final today = InventoryDashboardService.todayInPeru;

    if (value == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: today,
        initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
        helpText: 'Seleccionar período',
        saveText: 'Aplicar',
      );

      if (!mounted || range == null) return;

      final days =
          DateTime.utc(range.end.year, range.end.month, range.end.day)
              .difference(
                DateTime.utc(
                  range.start.year,
                  range.start.month,
                  range.start.day,
                ),
              )
              .inDays +
          1;

      if (days > 366) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('El período no puede superar los 366 días.'),
          ),
        );

        return;
      }

      setState(() {
        _selectedPeriod = value;
        _startDate = range.start;
        _endDate = range.end;

        _loadDashboard();
      });

      return;
    }

    final days = int.parse(value);

    setState(() {
      _selectedPeriod = value;
      _endDate = today;

      _startDate = DateTime(today.year, today.month, today.day - days + 1);

      _loadDashboard();
    });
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

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: AppTheme.navy,
        fontSize: 17,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  // ============================================
  // FILTRO DEL DASHBOARD
  // ============================================

  Widget _buildPeriodSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_outlined, color: AppTheme.navy),
              const SizedBox(width: 12),

              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedPeriod,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: '1', child: Text('Hoy')),
                      DropdownMenuItem(
                        value: '7',
                        child: Text('Últimos 7 días'),
                      ),
                      DropdownMenuItem(
                        value: '30',
                        child: Text('Últimos 30 días'),
                      ),
                      DropdownMenuItem(
                        value: 'custom',
                        child: Text('Período personalizado'),
                      ),
                    ],
                    onChanged: _changePeriod,
                  ),
                ),
              ),
            ],
          ),

          const Divider(),

          Text(
            '${_formatDate(_startDate)} — '
            '${_formatDate(_endDate)}',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
          ),

          const SizedBox(height: 4),

          const Text(
            'Zona horaria: Perú',
            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ============================================
  // INDICADORES
  // ============================================

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),

          const SizedBox(height: 12),

          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 4),

          Text(
            title,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildMetrics(InventorySummary summary) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      mainAxisExtent: 156,
      children: [
        _buildMetricCard(
          title: 'Productos activos',
          value: '${summary.totalProducts}',
          icon: Icons.inventory_2_outlined,
          color: AppTheme.navy,
        ),

        _buildMetricCard(
          title: 'Productos con stock',
          value: '${summary.productsWithStock}',
          icon: Icons.warehouse_outlined,
          color: Colors.green.shade700,
        ),

        _buildMetricCard(
          title: 'Productos sin stock',
          value: '${summary.productsWithoutStock}',
          icon: Icons.remove_shopping_cart_outlined,
          color: Colors.orange.shade800,
        ),

        _buildMetricCard(
          title: 'Stock negativo',
          value: '${summary.negativeStockProducts}',
          icon: Icons.warning_amber_rounded,
          color: Colors.red.shade700,
        ),
      ],
    );
  }

  // ============================================
  // VALORIZACIÓN
  // ============================================
  Future<void> _openInventoryValuation() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const InventoryValuationScreen(),
      ),
    );
  }
  Widget _buildValuationCard(InventoryDashboard dashboard) {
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
            '${summary.valuedProducts} productos valorizados',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),

          const SizedBox(height: 4),

          Text(
            '${summary.productsWithoutCost} productos '
            'sin costo de adquisición registrado',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),

          if (!summary.isValuationComplete) ...[
            const SizedBox(height: 12),

            const Text(
              'El importe no representa el valor completo '
              'del inventario.',
              style: TextStyle(color: Colors.amberAccent, fontSize: 12),
            ),
          ],

          const Divider(height: 28, color: Colors.white24),

          const Text(
            'Stock actual de todos los almacenes',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _openInventoryValuation,

              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(
                  color: Colors.white54,
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),

              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Ver detalle de valorización',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  SizedBox(width: 8),

                  Icon(
                    Icons.chevron_right,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // RANKING DE VENTAS
  // ============================================

  Widget _buildLegend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),

        const SizedBox(width: 6),

        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _buildSalesBar(ProductSalesRanking product, double maximum) {
    final ratio = maximum > 0
        ? (product.netSales / maximum).clamp(0.0, 1.0).toDouble()
        : 0.0;

    final canStack =
        product.appNetSales >= 0 &&
        product.onlineNetSales >= 0 &&
        product.netSales > 0 &&
        (product.appNetSales + product.onlineNetSales - product.netSales)
                .abs() <
            0.000001;

    final appRatio = canStack
        ? (product.appNetSales / product.netSales).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  product.productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              const SizedBox(width: 8),

              Text(
                '${_quantity(product.netSales)} '
                '${_unit(product.unitCode)}',
                style: const TextStyle(
                  color: AppTheme.navy,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth * ratio;

              return Container(
                height: 12,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Stack(
                  children: [
                    if (canStack) ...[
                      Container(width: width, color: _onlineColor),

                      Container(width: width * appRatio, color: AppTheme.navy),
                    ] else
                      Container(width: width, color: Colors.grey.shade600),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 6),

          Text(
            'Mostrador: ${_quantity(product.appNetSales)}'
            '  ·  Online: ${_quantity(product.onlineNetSales)}',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),

          if (product.returnedQuantity > 0)
            Text(
              'Devoluciones: '
              '${_quantity(product.returnedQuantity)}',
              style: TextStyle(color: Colors.orange.shade800, fontSize: 11),
            ),
        ],
      ),
    );
  }

  Future<void> _openSalesRanking() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            SalesRankingScreen(startDate: _startDate, endDate: _endDate),
      ),
    );
  }

  Widget _buildSalesRanking(List<ProductSalesRanking> products) {
    final topProducts = products
        .where((product) => product.netSales > 0)
        .take(5)
        .toList();

    final maximum = topProducts.fold<double>(
      0,
      (current, product) =>
          product.netSales > current ? product.netSales : current,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _sectionTitle('Productos más vendidos')),

              TextButton(
                onPressed: _openSalesRanking,
                style: TextButton.styleFrom(foregroundColor: AppTheme.navy),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ver todo',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          const Text(
            'Top 5 según cantidades netas del período',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),

          const SizedBox(height: 20),

          if (topProducts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No hay ventas netas positivas '
                  'en el período seleccionado.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else ...[
            for (final product in topProducts) _buildSalesBar(product, maximum),

            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _buildLegend('Mostrador', AppTheme.navy),
                _buildLegend('Tienda online', _onlineColor),
                _buildLegend('Neto sin desglose gráfico', Colors.grey.shade600),
              ],
            ),

            const SizedBox(height: 12),

            const Text(
              'Las cantidades conservan su unidad de medida. '
              'El ranking compara cantidades numéricas, '
              'no volúmenes equivalentes.',
              style: TextStyle(color: Colors.grey, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
  Future<void> _openInventoryTurnover() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InventoryTurnoverScreen(
          startDate: _startDate,
          endDate: _endDate,
        ),
      ),
    );
  }
  // ============================================
  // ROTACIÓN
  // ============================================

  Widget _buildTurnoverCard(InventoryDashboard dashboard) {
    final calculated = dashboard.turnoverRanking
        .where((product) => product.hasCalculatedRotation)
        .toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.sync,
                color: AppTheme.navy,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: _sectionTitle('Rotación de inventario'),
              ),

              TextButton(
                onPressed: _openInventoryTurnover,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.navy,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ver todo',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    SizedBox(width: 4),

                    Icon(
                      Icons.chevron_right,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (!dashboard.history.isComplete)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.history, color: Colors.orange.shade800),

                  const SizedBox(width: 10),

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

                        const Text(
                          'No existe historial completo '
                          'para el período seleccionado.',
                          style: TextStyle(fontSize: 12),
                        ),

                        if (dashboard.history.availableFrom != null) ...[
                          const SizedBox(height: 6),

                          Text(
                            'Historial desde: '
                            '${_formatDate(dashboard.history.availableFrom!.toUtc().subtract(const Duration(hours: 5)))}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

          if (calculated.isNotEmpty) ...[
            const SizedBox(height: 12),

            const Text(
              'Mayor rotación calculada',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 8),

            for (final product in calculated.take(3))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.swap_vert, color: AppTheme.navy),
                title: Text(
                  product.productName,
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  'Stock promedio: '
                  '${_quantity(product.averageStock!)} '
                  '${_unit(product.unitCode)}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Text(
                  '${product.turnoverRate!.toStringAsFixed(2)}x',
                  style: const TextStyle(
                    color: AppTheme.navy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ] else ...[
            const SizedBox(height: 12),

            const Text(
              'No hay tasas de rotación calculables '
              'en los resultados disponibles.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================
  // MANEJO DE ERRORES
  // ============================================

  Widget _buildError(Object? error) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 52),

          const SizedBox(height: 16),

          const Text(
            'No se pudo cargar el dashboard',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          Text(
            '$error',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: _refreshDashboard,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ],
      ),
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
        title: const Text('Dashboard de inventario'),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,

        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _refreshDashboard,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: SafeArea(
        child: FutureBuilder<InventoryDashboard>(
          future: _dashboardFuture,
          builder: (context, snapshot) {
            return RefreshIndicator(
              onRefresh: _refreshDashboard,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Análisis de inventario',
                    style: TextStyle(
                      color: AppTheme.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    'Resumen consolidado de todos '
                    'los almacenes de tu organización.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),

                  const SizedBox(height: 20),

                  _buildPeriodSelector(),

                  const SizedBox(height: 20),

                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 80),
                      child: Center(
                        child: CircularProgressIndicator(color: AppTheme.navy),
                      ),
                    )
                  else if (snapshot.hasError)
                    _buildError(snapshot.error)
                  else if (snapshot.hasData) ...[
                    _sectionTitle('Inventario actual'),

                    const SizedBox(height: 12),

                    _buildMetrics(snapshot.data!.summary),

                    const SizedBox(height: 20),

                    _buildValuationCard(snapshot.data!),

                    const SizedBox(height: 20),

                    _buildSalesRanking(snapshot.data!.salesRanking),

                    const SizedBox(height: 20),

                    _buildTurnoverCard(snapshot.data!),

                    const SizedBox(height: 20),

                    Center(
                      child: Text(
                        'Actualizado: '
                        '${_formatDate(snapshot.data!.generatedAt.toUtc().subtract(const Duration(hours: 5)))}',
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
