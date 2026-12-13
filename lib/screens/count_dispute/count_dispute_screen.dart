import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/models/inventory_item.dart';
import 'package:stockfly/screens/inventory/inventory_override_screen.dart';
import 'package:stockfly/services/inventory_service.dart';
import '../../core/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum DisputeFilter { all, pending, approved }

class ManualCountEntry {
  final String id;
  final DateTime createdAt;
  final String createdByUserId;
  final String createdByUserName;
  final String disputeId;
  final num countedAmount;

  const ManualCountEntry({
    required this.id,
    required this.createdAt,
    required this.createdByUserId,
    required this.createdByUserName,
    required this.disputeId,
    required this.countedAmount,
  });
}

class CountDispute {
  final String id;
  final String createdAt;
  final String organizationId;
  final String productId;
  final String productName;
  final String sku;
  final num currentQuantity;
  final List<ManualCountEntry> counts;
  final bool isApproved;

  const CountDispute({
    required this.id,
    required this.createdAt,
    required this.organizationId,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.currentQuantity,
    required this.counts,
    this.isApproved = false,
  });
}


class CountDisputeApprovalResult {
  final CountDispute dispute;
  final List<ManualCountEntry> selectedCounts;
  final num approvedQuantity;
  final String finalReason;
  final DateTime resolvedAt;

  const CountDisputeApprovalResult({
    required this.dispute,
    required this.selectedCounts,
    required this.approvedQuantity,
    required this.finalReason,
    required this.resolvedAt,
  });

  Future<void> applyToWarehouse({
    required InventoryService inventoryService,
    required String warehouseId,
    String? organizationIdOverride,
  }) {
    return inventoryService.saveOverride(
      organizationId: organizationIdOverride ?? dispute.organizationId,
      warehouseId: warehouseId,
      productId: dispute.productId,
      newAmount: approvedQuantity.toDouble(),
      reason: finalReason,
      disputeId: int.parse( dispute.id ) ,
    );
  }
}

class CountDisputeScreen extends StatefulWidget {
  final String organizationId;
  final String warehouseId;
  final bool canApproveManualCount;
  final List<CountDispute>? initialDisputes;
  final Future<List<CountDispute>> Function()? onRefresh;
  final Future<void> Function(CountDispute dispute)? onNewManualCount;
  final Future<void> Function(CountDisputeApprovalResult result)? onApproveManualCount;

  const CountDisputeScreen({
    super.key,
    required this.organizationId,
    required this.warehouseId,
    this.canApproveManualCount = false,
    this.initialDisputes,
    this.onRefresh,
    this.onNewManualCount,
    this.onApproveManualCount,
  });

  @override
  State<CountDisputeScreen> createState() => _CountDisputeScreenState();
}

class _CountDisputeScreenState extends State<CountDisputeScreen> {
  DisputeFilter _selectedFilter = DisputeFilter.all;
  late List<CountDispute> _disputes;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _disputes = widget.initialDisputes ?? const [];
    _loadDisputes();
  }

  late InventoryService _inventoryService;
  bool _isServiceInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isServiceInitialized) {
      _inventoryService = context.read<InventoryService>();
      _isServiceInitialized = true;
    }
  }

  Future<void> _loadDisputes() async {
    setState(() => _isLoading = true);
    try {
      final fetched = await fetchCountDisputes(
        organizationId: widget.organizationId,
        warehouseId: widget.warehouseId,
      );
      if (!mounted) return;
      setState(() => _disputes = fetched);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<CountDispute> _sampleDisputes() {
    return [
      CountDispute(
        id: 'disp-1',
        productName: 'Leche Gloria 1LT',
        sku: '182938393',
        currentQuantity: 50,
        isApproved: false,
        createdAt: DateTime(2017,9,7,17,30).toString(),
        organizationId: "1",
        productId: "1",
        counts: [
          ManualCountEntry(
            id: 'c-1',
            createdByUserName: 'Usuario Adam',
            createdAt: DateTime(2024, 12, 10, 12, 24),
            countedAmount: 47,
            createdByUserId: "1",
            disputeId: "1",
          ),
          ManualCountEntry(
            id: 'c-2',
            createdByUserName: 'Usuario Evie',
            createdAt: DateTime(2024, 12, 10, 12, 26),
            countedAmount: 45,
            createdByUserId: "1",
            disputeId: "1",
          ),
        ],
      ),
    ];
  }

  List<CountDispute> get _filteredDisputes {
    switch (_selectedFilter) {
      case DisputeFilter.all:
        return _disputes;
      case DisputeFilter.pending:
        return _disputes.where((d) => !d.isApproved).toList();
      case DisputeFilter.approved:
        return _disputes.where((d) => d.isApproved).toList();
    }
  }

  Future<void> _handleRefresh() async {
    if (widget.onRefresh == null) {
      await _loadDisputes();
      return;
    }
    setState(() => _isLoading = true);
    try {
      final updated = await widget.onRefresh!();
      if (!mounted) return;
      setState(() => _disputes = updated);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }


  Future<void> _handleApproveManualCount(CountDispute dispute) async {
    final approvalResult = await showDialog<CountDisputeApprovalResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ApproveCountDialog(dispute: dispute),
    );

    if (approvalResult == null || !mounted) return;

    try {
      if (widget.onApproveManualCount != null) {
        await widget.onApproveManualCount!(approvalResult);
      } else {
        await approvalResult.applyToWarehouse(
          inventoryService: _inventoryService,
          warehouseId: widget.warehouseId,
        );
      }
      await _handleRefresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al aprobar conteo: $e')),
      );
      return;
    }

    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CountDisputeResolutionScreen(result: approvalResult),
      ),
    );
  }

  Future<void> _handleNewManualCount(CountDispute dispute) async {
    if (widget.onNewManualCount != null) {
      await widget.onNewManualCount!(dispute);
      if (!mounted) return;
      await _handleRefresh();
      return;
    }

    if (!mounted) return;

    final fallbackItem = InventoryItem(
      id: 0,
      organizationId: dispute.organizationId.isNotEmpty
          ? dispute.organizationId
          : widget.organizationId,
      productId: dispute.productId,
      amount: dispute.currentQuantity.toDouble(),
      isActive: true,
      warehouseId: widget.warehouseId,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InventoryOverrideScreen(
          organizationId: widget.organizationId,
          warehouseId: widget.warehouseId,
          productId: dispute.productId,
          item: fallbackItem,
          productName: dispute.productName,
          productSku: dispute.sku,
        ),
      ),
    );

    if (mounted) {
      await _loadDisputes();
    }
  }



  Future<List<CountDispute>> fetchCountDisputes({
    required String organizationId,
    required String warehouseId,
    SupabaseClient? client,
  }) async {
    final supabase = client ?? Supabase.instance.client;

    // 1. Fetch matching disputes ordered newest-first.
    final disputesResponse = await supabase
        .from('count_dispute')
        .select('''
        id,
        created_at,
        created_by,
        organization_id,
        product_id,
        was_approved,
        warehouse_id
      ''')
        .eq('organization_id', organizationId)
        .eq('warehouse_id', warehouseId)
        .order('created_at', ascending: false);

    final disputeRows = List.from(disputesResponse);
    if (disputeRows.isEmpty) return [];

    // 2. Fetch all manual_count_entry rows for the returned dispute IDs.
    final disputeIds = disputeRows
        .map((row) => row['id'])
        .where((id) => id != null)
        .toList();

    final entriesResponse = await supabase
        .from('manual_count_entry')
        .select('''
        id,
        created_at,
        created_by,
        dispute_id,
        counted_amount,
        reason
      ''')
        .inFilter('dispute_id', disputeIds)
        .order('created_at', ascending: true);

    final entryRows = List.from(entriesResponse);

    // 3. Resolve user display names from `profiles` if present.
    final userIds = <String>{
      ...disputeRows
          .map((r) => r['created_by']?.toString())
          .whereType<String>(),
      ...entryRows
          .map((r) => r['created_by']?.toString())
          .whereType<String>(),
    }.toList();

    final userNamesById = <String, String>{};
    if (userIds.isNotEmpty) {
      try {
        final profilesResponse = await supabase
            .from('profiles')
            .select()
            .inFilter('id', userIds);

        for (final profile in List.from(profilesResponse)) {
          final uid = profile['id']?.toString();
          if (uid == null) continue;
          final name = (profile['full_name'] ??
              profile['name'] ??
              profile['username'] ??
              profile['email'] ??
              uid)
              .toString();
          userNamesById[uid] = name;
        }
      } catch (_) {
        // Fall back to user IDs if profile columns differ or RLS restricts access.
      }
    }

    // 4. Optional: fetch product details (name, sku) if you have a `products` table.
    final productIds = disputeRows
        .map((r) => r['product_id'])
        .where((id) => id != null)
        .toSet()
        .toList();

    final productsById = <String, Map<String, dynamic>>{};
    if (productIds.isNotEmpty) {
      try {
        final productsResponse = await supabase
            .from('products')
            .select('id, name, sku')
            .inFilter('id', productIds);

        for (final prod in List.from(productsResponse)) {
          final pid = prod['id']?.toString();
          if (pid != null) {
            productsById[pid] = prod;
          }
        }
      } catch (_) {
        // Fall back to product ID if `products` table or columns differ.
      }
    }

    // 5. Group entries by dispute_id.
    final entriesByDisputeId = <String, List<ManualCountEntry>>{};
    for (final row in entryRows) {
      final disputeIdStr = row['dispute_id']?.toString();
      if (disputeIdStr == null || disputeIdStr.isEmpty) continue;

      final createdById = row['created_by']?.toString() ?? '';
      final parsedDate = DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now();

      final entry = ManualCountEntry(
        id: row['id']?.toString() ?? '',
        createdAt: parsedDate.toLocal(),
        createdByUserId: createdById,
        createdByUserName: userNamesById[createdById] ?? createdById,
        disputeId: disputeIdStr,
        countedAmount: (row['counted_amount'] as num?) ?? 0,
      );

      entriesByDisputeId
          .putIfAbsent(disputeIdStr, () => <ManualCountEntry>[])
          .add(entry);
    }

    // 6. Map rows to CountDispute.
    return disputeRows.map((row) {
      final disputeIdStr = row['id']?.toString() ?? '';
      final productIdStr = row['product_id']?.toString() ?? '';
      final product = productsById[productIdStr];

      return CountDispute(
        id: disputeIdStr,
        createdAt: row['created_at']?.toString() ?? '',
        organizationId: row['organization_id']?.toString() ?? organizationId,
        productId: productIdStr,
        productName: product?['name']?.toString() ?? productIdStr,
        sku: product?['sku']?.toString() ?? '',
        currentQuantity: (row['current_quantity'] as num?) ?? 0,
        counts: entriesByDisputeId[disputeIdStr] ?? const [],
        isApproved: (row['was_approved'] as bool?) ?? false,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibleDisputes = _filteredDisputes;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Conteos manuales en disputa',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterPill(
                    label: 'Todas',
                    selected: _selectedFilter == DisputeFilter.all,
                    onTap: () => setState(() => _selectedFilter = DisputeFilter.all),
                  ),
                  const SizedBox(width: 10),
                  _FilterPill(
                    label: 'Por revisar',
                    selected: _selectedFilter == DisputeFilter.pending,
                    onTap: () =>
                        setState(() => _selectedFilter = DisputeFilter.pending),
                  ),
                  const SizedBox(width: 10),
                  _FilterPill(
                    label: 'Aprobados',
                    selected: _selectedFilter == DisputeFilter.approved,
                    onTap: () =>
                        setState(() => _selectedFilter = DisputeFilter.approved),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _isLoading && _disputes.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
              onRefresh: _handleRefresh,
              child: visibleDisputes.isEmpty
                  ? ListView(
                children: const [
                  SizedBox(height: 120),
                  Center(
                    child: Text('No hay conteos en disputa para este filtro.'),
                  ),
                ],
              )
                  : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: visibleDisputes.length,
                itemBuilder: (context, index) {
                  final dispute = visibleDisputes[index];
                  return _DisputeCard(
                    dispute: dispute,
                    canApproveManualCount: widget.canApproveManualCount,
                    onNewManualCount: () => _handleNewManualCount(dispute),
                    onApproveManualCount: () => _handleApproveManualCount(dispute),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = selected ? const Color(0xFF93C5FD) : Colors.white;
    final borderColor = selected ? Colors.transparent : Colors.black87;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w500,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}

class _DisputeCard extends StatelessWidget {
  final CountDispute dispute;
  final bool canApproveManualCount;
  final VoidCallback onNewManualCount;
  final VoidCallback onApproveManualCount;

  const _DisputeCard({
    required this.dispute,
    required this.canApproveManualCount,
    required this.onNewManualCount,
    required this.onApproveManualCount,
  });

  String _formatAmount(num value) {
    if (value % 1 == 0) return value.toInt().toString();
    return value.toString();
  }

  String _formatDateTime(DateTime dt) {
    const months = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    final monthName = months[dt.month - 1];
    final hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'pm' : 'am';
    return '${dt.day} $monthName ${dt.year} | $hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dispute.productName,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppTheme.navy,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'SKU: ${dispute.sku}',
            style: TextStyle(
              fontSize: 17,
              color: Colors.grey.shade500,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              children: [
                const TextSpan(
                  text: 'Cantidad actual: ',
                  style: TextStyle(color: Color(0xFF16A34A)),
                ),
                TextSpan(
                  text: _formatAmount(dispute.currentQuantity),
                  style: const TextStyle(color: Colors.black87),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final entry in dispute.counts) ...[
            _UserCountTile(
              entry: entry,
              formattedAmount: _formatAmount(entry.countedAmount),
              formattedDate: _formatDateTime(entry.createdAt),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: dispute.isApproved ? null : onNewManualCount,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD87BFF),
                disabledBackgroundColor: Colors.grey.shade300,
                foregroundColor: Colors.black87,
                elevation: 4,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                dispute.isApproved ? 'Disputa cerrada' : 'Nuevo conteo manual',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (canApproveManualCount) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: dispute.isApproved ? null : onApproveManualCount,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF84CC52),
                  disabledBackgroundColor: Colors.grey.shade300,
                  foregroundColor: Colors.black87,
                  elevation: 4,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  dispute.isApproved ? 'Conteo aprobado' : 'Aprobar conteo manual',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }



}

class _UserCountTile extends StatelessWidget {
  final ManualCountEntry entry;
  final String formattedAmount;
  final String formattedDate;

  const _UserCountTile({
    required this.entry,
    required this.formattedAmount,
    required this.formattedDate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.createdByUserName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formattedDate,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
          RichText(
            text: TextSpan(
              style: const TextStyle(fontSize: 18),
              children: [
                const TextSpan(
                  text: 'Contó: ',
                  style: TextStyle(
                    color: Color(0xFF16A34A),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: formattedAmount,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }







}

class _ApproveCountDialog extends StatefulWidget {
  final CountDispute dispute;

  const _ApproveCountDialog({required this.dispute});

  @override
  State<_ApproveCountDialog> createState() => _ApproveCountDialogState();
}

class _ApproveCountDialogState extends State<_ApproveCountDialog> {
  final Set<String> _selectedIds = {};
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  List<ManualCountEntry> get _selectedEntries => widget.dispute.counts
      .where((c) => _selectedIds.contains(c.id))
      .toList();

  bool get _hasTwoMatchingCounts {
    final selected = _selectedEntries;
    if (selected.length != 2) return false;
    return selected[0].countedAmount == selected[1].countedAmount;
  }

  bool get _canConfirm =>
      _hasTwoMatchingCounts && _reasonController.text.trim().isNotEmpty;

  String _formatAmount(num value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString();

  void _toggleSelection(ManualCountEntry entry) {
    setState(() {
      if (_selectedIds.contains(entry.id)) {
        _selectedIds.remove(entry.id);
      } else {
        if (_selectedIds.length >= 2) {
          // Replace the oldest selection so user doesn't get stuck unchecking
          _selectedIds.remove(_selectedIds.first);
        }
        _selectedIds.add(entry.id);
      }
    });
  }

  void _submit() {
    if (!_canConfirm) return;
    final selected = _selectedEntries;

    Navigator.of(context).pop(
      CountDisputeApprovalResult(
        dispute: widget.dispute,
        selectedCounts: selected,
        approvedQuantity: selected.first.countedAmount,
        finalReason: _reasonController.text.trim(),
        resolvedAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedEntries;
    final showMismatchWarning =
        selected.length == 2 && !_hasTwoMatchingCounts;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Aprobar conteo manual',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.dispute.productName} (SKU: ${widget.dispute.sku})',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            const Text(
              '1. Selecciona dos conteos coincidentes:',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            ...widget.dispute.counts.map((entry) {
              final isSelected = _selectedIds.contains(entry.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => _toggleSelection(entry),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF84CC52).withValues(alpha: 0.18)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF16A34A)
                            : Colors.grey.shade300,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: isSelected
                              ? const Color(0xFF16A34A)
                              : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            entry.createdByUserName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: AppTheme.navy,
                            ),
                          ),
                        ),
                        Text(
                          'Contó: ${_formatAmount(entry.countedAmount)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            if (showMismatchWarning)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        size: 18, color: Colors.red.shade700),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Los dos conteos seleccionados deben tener la misma cantidad.',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_hasTwoMatchingCounts)
              Container(
                margin: const EdgeInsets.only(top: 4, bottom: 8),
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined,
                        size: 18, color: Color(0xFF16A34A)),
                    const SizedBox(width: 8),
                    Text(
                      'Nuevo inventario: ${_formatAmount(selected.first.countedAmount)}',
                      style: const TextStyle(
                        color: Color(0xFF16A34A),
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              '2. Razón final de aprobación:',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonController,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText:
                'Ej. Se verificó físicamente en pasillo y ambos conteos coinciden...',
                filled: true,
                fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _canConfirm ? _submit : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF84CC52),
                      disabledBackgroundColor: Colors.grey.shade300,
                      foregroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Confirmar',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class CountDisputeResolutionScreen extends StatelessWidget {
  final CountDisputeApprovalResult result;

  const CountDisputeResolutionScreen({
    super.key,
    required this.result,
  });

  String _formatAmount(num value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString();

  String _formatDateTime(DateTime dt) {
    const months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
    ];
    final monthName = months[dt.month - 1];
    final hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'pm' : 'am';
    return '${dt.day} $monthName ${dt.year} | $hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final dispute = result.dispute;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Resumen de aprobación',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Banner Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF84CC52).withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle,
                      color: Color(0xFF16A34A),
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Disputa resuelta',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDateTime(result.resolvedAt),
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Product & Inventory Comparison Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dispute.productName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'SKU: ${dispute.sku}',
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Divider(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: _QuantityBox(
                          label: 'Cantidad anterior',
                          value: _formatAmount(dispute.currentQuantity),
                          valueColor: Colors.grey.shade700,
                          bgColor: Colors.grey.shade100,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(Icons.arrow_forward, color: AppTheme.navy),
                      ),
                      Expanded(
                        child: _QuantityBox(
                          label: 'Nuevo inventario',
                          value: _formatAmount(result.approvedQuantity),
                          valueColor: const Color(0xFF16A34A),
                          bgColor:
                          const Color(0xFF84CC52).withValues(alpha: 0.2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Razón final',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Text(
                      result.finalReason,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.black87,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Selected Matching Counts Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Conteos coincidentes aprobados',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...result.selectedCounts.map(
                        (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _UserCountTile(
                        entry: entry,
                        formattedAmount: _formatAmount(entry.countedAmount),
                        formattedDate: _formatDateTime(entry.createdAt),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Done Button
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Volver a disputas',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuantityBox extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Color bgColor;

  const _QuantityBox({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }


}