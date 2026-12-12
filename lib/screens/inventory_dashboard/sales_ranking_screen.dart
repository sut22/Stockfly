import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/inventory_dashboard_model.dart';
import '../../services/inventory_dashboard_service.dart';
import '../../services/inventory_report_service.dart';
import 'widgets/report_export_button.dart';

class SalesRankingScreen extends StatefulWidget {
  final DateTime startDate;
  final DateTime endDate;

  const SalesRankingScreen({
    super.key,
    required this.startDate,
    required this.endDate,
  });

  @override
  State<SalesRankingScreen> createState() => _SalesRankingScreenState();
}

class _SalesRankingScreenState extends State<SalesRankingScreen> {
  final InventoryDashboardService _service = InventoryDashboardService();

  final InventoryReportService _reportService = InventoryReportService();

  final TextEditingController _searchController = TextEditingController();

  static const Color _onlineColor = Color(0xFF00A4B5);

  late Future<List<ProductSalesRanking>> _future;

  String _search = '';
  String _channel = 'all';

  @override
  void initState() {
    super.initState();
    _loadRanking();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // CARGA DE DATOS

  void _loadRanking() {
    _future = _service.getSalesRanking(
      startDate: widget.startDate,
      endDate: widget.endDate,
      limit: 100,
    );
  }

  Future<void> _refresh() async {
    setState(_loadRanking);

    try {
      await _future;
    } catch (_) {
      // FutureBuilder mostrará el error.
    }
  }

  // FORMATOS

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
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

  // FILTROS Y ORDENAMIENTO

  double _selectedQuantity(ProductSalesRanking product) {
    switch (_channel) {
      case 'app':
        return product.appNetSales;

      case 'online':
        return product.onlineNetSales;

      default:
        return product.netSales;
    }
  }

  String get _quantityLabel {
    switch (_channel) {
      case 'app':
        return 'Neto mostrador';

      case 'online':
        return 'Neto online';

      default:
        return 'Venta neta';
    }
  }

  List<ProductSalesRanking> _filterProducts(
    List<ProductSalesRanking> products,
  ) {
    final query = _normalize(_search);

    final result = products.where((product) {
      final matchesSearch =
          _normalize(product.productName).contains(query) ||
          _normalize(product.sku).contains(query);

      final matchesChannel =
          _channel == 'all' || _selectedQuantity(product) != 0;

      return matchesSearch && matchesChannel;
    }).toList();

    result.sort((a, b) {
      final comparison = _selectedQuantity(b).compareTo(_selectedQuantity(a));

      if (comparison != 0) return comparison;

      return a.productName.compareTo(b.productName);
    });

    return result;
  }

  // ESTILOS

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

  // PERÍODO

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

  // BUSCADOR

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

  // FILTROS POR CANAL

  Widget _buildChannelChip(String value, String label) {
    final selected = _channel == value;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTheme.navy,
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppTheme.navy,
        fontWeight: FontWeight.w500,
      ),
      onSelected: (_) {
        setState(() => _channel = value);
      },
    );
  }

  Widget _buildChannelFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildChannelChip('all', 'Todos'),
        _buildChannelChip('app', 'Mostrador'),
        _buildChannelChip('online', 'Tienda online'),
      ],
    );
  }

  // BARRA DE DISTRIBUCIÓN POR CANAL

  Widget _buildChannelBar(ProductSalesRanking product) {
    final app = product.appNetSales;
    final online = product.onlineNetSales;
    final total = product.netSales;

    final canStack =
        app >= 0 &&
        online >= 0 &&
        total > 0 &&
        (app + online - total).abs() < 0.000001;

    if (!canStack) {
      return const Text(
        'Consulta el desglose numérico por canal.',
        style: TextStyle(color: Colors.grey, fontSize: 11),
      );
    }

    final appRatio = (app / total).clamp(0.0, 1.0).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 10,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _onlineColor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: constraints.maxWidth * appRatio,
              color: AppTheme.navy,
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetric({
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // TARJETA DEL PRODUCTO

  Widget _buildProductCard(ProductSalesRanking product, int position) {
    final unit = _unit(product.unitCode);
    final selectedQuantity = _selectedQuantity(product);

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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$position',
                  style: const TextStyle(
                    color: AppTheme.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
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
                    '${_quantity(selectedQuantity)} $unit',
                    style: TextStyle(
                      color: selectedQuantity < 0
                          ? Colors.red.shade700
                          : AppTheme.navy,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _quantityLabel,
                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 18),

          _buildChannelBar(product),

          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: _buildMetric(
                  label: 'Mostrador',
                  value: '${_quantity(product.appNetSales)} $unit',
                  color: AppTheme.navy,
                ),
              ),
              Expanded(
                child: _buildMetric(
                  label: 'Tienda online',
                  value: '${_quantity(product.onlineNetSales)} $unit',
                  color: _onlineColor,
                ),
              ),
            ],
          ),

          const Divider(height: 28),

          Row(
            children: [
              Expanded(
                child: _buildMetric(
                  label: 'Ventas brutas totales',
                  value: '${_quantity(product.grossSales)} $unit',
                  color: Colors.green.shade700,
                ),
              ),
              Expanded(
                child: _buildMetric(
                  label: 'Devoluciones totales',
                  value: '${_quantity(product.returnedQuantity)} $unit',
                  color: Colors.orange.shade800,
                ),
              ),
            ],
          ),

          if (_channel != 'all') ...[
            const SizedBox(height: 12),
            Text(
              'Venta neta de todos los canales: '
              '${_quantity(product.netSales)} $unit',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  // ESTADO DE ERROR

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

  // ESTADO SIN RESULTADOS

  Widget _buildEmpty() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.search_off, size: 48, color: Colors.grey),
          SizedBox(height: 12),
          Text(
            'No se encontraron resultados',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 6),
          Text(
            'Prueba con otro producto o canal de venta.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // PANTALLA PRINCIPAL

  String _exportFilterLabel() {
    final label = switch (_channel) {
      'app' => 'Mostrador',
      'online' => 'Tienda online',
      _ => 'Todos',
    };
    final search = _search.trim();
    return search.isEmpty ? label : '$label | Búsqueda: $search';
  }

  Widget _buildExportButton() {
    return FutureBuilder<List<ProductSalesRanking>>(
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
          reportTitle: 'Reporte de ventas',
          enabled: products.isNotEmpty,
          fileNameBuilder: (extension) => _reportService.buildFileName(
            report: 'Ventas',
            extension: extension,
          ),
          generatePdf: () => _reportService.generateSalesPdf(
            products: products,
            startDate: widget.startDate,
            endDate: widget.endDate,
            channelLabel: label,
          ),
          generateExcel: () => _reportService.generateSalesExcel(
            products: products,
            startDate: widget.startDate,
            endDate: widget.endDate,
            channelLabel: label,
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
        title: const Text('Reporte de ventas'),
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
        child: FutureBuilder<List<ProductSalesRanking>>(
          future: _future,
          builder: (context, snapshot) {
            final products = snapshot.hasData
                ? _filterProducts(snapshot.data!)
                : <ProductSalesRanking>[];

            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Ranking de ventas',
                    style: TextStyle(
                      color: AppTheme.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Consulta las ventas de mostrador y '
                    'tienda online por producto.',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),

                  const SizedBox(height: 20),

                  _buildPeriod(),

                  const SizedBox(height: 16),

                  _buildSearch(),

                  const SizedBox(height: 12),

                  _buildChannelFilters(),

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
                  else ...[
                    Text(
                      '${products.length} productos encontrados',
                      style: const TextStyle(
                        color: AppTheme.navy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 6),

                    const Text(
                      'Hasta 100 productos del ranking general. '
                      'Los filtros se aplican a estos resultados. '
                      'Las cantidades conservan su unidad de medida.',
                      style: TextStyle(color: Colors.grey, fontSize: 11),
                    ),

                    const SizedBox(height: 16),

                    if (products.isEmpty)
                      _buildEmpty()
                    else
                      for (int i = 0; i < products.length; i++)
                        _buildProductCard(products[i], i + 1),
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
