import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/inventory_dashboard_model.dart';

class InventoryDashboardService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Perú utiliza UTC-5 durante todo el año.
  static DateTime get todayInPeru {
    final now = DateTime.now().toUtc().subtract(const Duration(hours: 5));

    return DateTime(now.year, now.month, now.day);
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  void _validatePeriod(DateTime startDate, DateTime endDate) {
    if (_supabase.auth.currentUser == null) {
      throw Exception('Debes iniciar sesión');
    }

    final start = DateTime.utc(startDate.year, startDate.month, startDate.day);

    final end = DateTime.utc(endDate.year, endDate.month, endDate.day);

    final today = todayInPeru;

    final todayUtc = DateTime.utc(today.year, today.month, today.day);

    if (start.isAfter(end)) {
      throw Exception('La fecha inicial no puede superar la fecha final');
    }

    if (end.isAfter(todayUtc)) {
      throw Exception('No se permiten fechas futuras');
    }

    if (end.difference(start).inDays + 1 > 366) {
      throw Exception('El período no puede superar los 366 días');
    }
  }

  // ============================================
  // DASHBOARD GENERAL
  // ============================================

  Future<InventoryDashboard> getDashboard({
    required DateTime startDate,
    required DateTime endDate,
    int limit = 10,
  }) async {
    _validatePeriod(startDate, endDate);

    if (limit < 1 || limit > 100) {
      throw Exception('Límite de resultados inválido');
    }

    final response = await _supabase.rpc(
      'get_inventory_dashboard',
      params: {
        'p_start_date': _formatDate(startDate),
        'p_end_date': _formatDate(endDate),
        'p_limit': limit,
      },
    );

    if (response is! Map) {
      throw Exception('La respuesta del dashboard no es válida');
    }

    return InventoryDashboard.fromJson(Map<String, dynamic>.from(response));
  }

  // ============================================
  // DASHBOARD DE LOS ÚLTIMOS 30 DÍAS
  // ============================================

  Future<InventoryDashboard> getLast30DaysDashboard({int limit = 10}) {
    final today = todayInPeru;

    final startDate = DateTime(today.year, today.month, today.day - 29);

    return getDashboard(startDate: startDate, endDate: today, limit: limit);
  }

  // ============================================
  // RANKING DETALLADO DE VENTAS
  // ============================================

  Future<List<ProductSalesRanking>> getSalesRanking({
    required DateTime startDate,
    required DateTime endDate,
    int limit = 100,
  }) async {
    _validatePeriod(startDate, endDate);

    if (limit < 1 || limit > 100) {
      throw Exception('Límite de resultados inválido');
    }

    final response = await _supabase.rpc(
      'get_product_sales_ranking',
      params: {
        'p_start_date': _formatDate(startDate),
        'p_end_date': _formatDate(endDate),
        'p_limit': limit,
      },
    );

    if (response is! List) {
      throw Exception('La respuesta del ranking no es válida');
    }

    return response
        .map(
          (item) => ProductSalesRanking.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  // ============================================
  // REPORTE DETALLADO DE ROTACIÓN
  // ============================================

  Future<List<ProductTurnover>> getInventoryTurnover({
    required DateTime startDate,
    required DateTime endDate,
    int limit = 1000,
  }) async {
    _validatePeriod(startDate, endDate);

    if (limit < 1 || limit > 1000) {
      throw Exception('Límite de resultados inválido');
    }

    final response = await _supabase.rpc(
      'get_product_inventory_turnover',
      params: {
        'p_start_date': _formatDate(startDate),
        'p_end_date': _formatDate(endDate),
        'p_limit': limit,
      },
    );

    if (response is! List) {
      throw Exception('La respuesta de rotación no es válida');
    }

    return response
        .map(
          (item) =>
              ProductTurnover.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  // ============================================
  // REPORTE DETALLADO DE VALORIZACIÓN
  // ============================================

  Future<List<ProductValuation>> getInventoryValuation() async {
    final dashboard = await getLast30DaysDashboard();

    return dashboard.valuationDetails;
  }
}
