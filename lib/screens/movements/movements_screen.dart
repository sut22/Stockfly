import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_movement_service.dart';
import '../warehouse_movements/warehouse_movements_screen.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen ( { super.key } ) ;
  @override State<MovementsScreen> createState() => _MovementsScreenState () ;
}

class _MovementsScreenState extends State<MovementsScreen> {
  late Future < _MovementData > _dataFuture;
  final _supabaseClient = Supabase.instance.client ;

  @override void initState () {
    super.initState () ;
    _dataFuture = _loadData () ;
  }

  //  obtener movimientos de supabase, y obtener los datos de los prodcutos que aparecen ahí

  Future<_MovementData> _loadData() async {
    final movementService = context.read<InventoryMovementService>();

    // Movimientos registrados en Supabase
    final movements = await movementService.listMovements();

    // Productos existentes en Supabase
    final productsData = await _supabaseClient
        .from('products')
        .select('id, sku, name, unit_code')
        .order('name');

    final products = <String, ProductInfo>{};

    for (final item in productsData) {
      products[item['id'] as String] = ProductInfo(
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      );
    }

    // Obtener nombres de los almacenes
    final warehouses = await movementService.getWarehouseNames();

    return _MovementData(
      movements: movements,
      products: products,
      warehouses: warehouses,
    );
  }
  // _loadData () ---------


  //  recargar los widgets
  void _reload () {
    if ( !mounted ) return ;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if ( !mounted ) return ;

      setState( () { _dataFuture = _loadData () ; } ) ;
    } ) ;
  } // _reload () ------


  //#region MOVEMENT TYPE STYLING
  String _movementTypeLabel ( MovementType type ) {
    switch ( type ) {
      case MovementType.entry : return 'Entrada' ;
      case MovementType.exit : return 'Salida' ;
      case MovementType.waste : return 'Merma' ;
      case MovementType.override : return 'Conteo Manual' ;
    }
  }

  IconData _movementIcon(MovementType type) {
    switch ( type ) {
      case MovementType.entry : return Icons.arrow_downward_rounded ;
      case MovementType.exit : return Icons.arrow_upward_rounded ;
      case MovementType.waste : return Icons.delete_outline_rounded ;
      case MovementType.override : return Icons.refresh ;
    }
  }

  Color _movementColor ( MovementType type ) {
    switch ( type ) {
      case MovementType.entry : return Colors.green ;
      case MovementType.exit : return Colors.orange ;
      case MovementType.waste : return Colors.red ;
      case MovementType.override : return Colors.purple ;
    }
  }

  String _statusLabel(MovementStatus status) {
    switch (status) {
      case MovementStatus.pending : return 'Pendiente' ;
      case MovementStatus.confirmed : return 'Confirmado' ;
    }
  }
  //#endregion




  //#region WIDGETS -------------------------------------------------------------------------
  @override Widget build ( BuildContext context ) {
    final authProvider = context.watch < AuthProvider > () ;
    final profile = authProvider.profile ;
    final canManage = profile?.has(AppRole.almacenero) == true || profile?.has(AppRole.sysadmin) == true ;

    return Scaffold (
      backgroundColor: Colors.grey.shade100 ,
      appBar: AppBar (
        title: const Text (
          'Movimientos recientes:',
          style: TextStyle ( fontWeight: FontWeight.bold ) ,
        ) ,
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        elevation: 0,
      ) ,
      floatingActionButton: canManage ? _newMovementFloatingButton () : null ,

      //  BODY ------------
      body: FutureBuilder < _MovementData > (
        future: _dataFuture ,
        builder: ( context , snapshot ) {

          //  mientras está cargando mostrar el círculo que gira
          if ( snapshot.connectionState == ConnectionState.waiting ) {
            return const Center ( child: CircularProgressIndicator () ) ; }

          //  si cargó mal, mostrar la pantalla de error y el botón de reintentar
          if ( snapshot.hasError ) return _snapshotErrorBuilder ( snapshot ) ;

          //  data final obtenida de correctamente tener el snapshot
          final data = snapshot.data ;

          //  si la data está vacía, mostrar que no existen movimientos registrados
          if ( data == null || data.movements.isEmpty ) { return _snapshotEmptyBuilder () ; }

          //  Map's con los movimientos agrupados, y la lista de llaves
          final groupedMovementsMap = _groupMovementsByDate ( data.movements ) ;
          final groupKeys = groupedMovementsMap.keys.toList () ;

          return RefreshIndicator (
            onRefresh: () async { _reload() ; await _dataFuture ; } ,
            child: ListView.builder (
              padding: const EdgeInsets.all(16),
              itemCount: groupKeys.length,
              itemBuilder: (context, index)
              {
                final dateString = groupKeys [ index ] ;
                final dayMovements = groupedMovementsMap[dateString]!;

                return _buildDateExpansionTile( dateString, dayMovements, data.products, data.warehouses, canManage,);
              },
            ),
          );
        },
      ),
    );
  }
  //#endregion WIDGETS


  //#region WIDGETS IMPLEMENTATIONS

  FloatingActionButton _newMovementFloatingButton() {
    return FloatingActionButton.extended(
      onPressed: () async {
        final result = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (context) =>
            const WarehouseMovementsScreen(),
          ),
        );

        if (!mounted) return;

        if (result == true) {
          _reload();
        }
      },
      backgroundColor: AppTheme.navy,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: const Text('Nuevo movimiento'),
    );
  }


  //  si la snapshot falla, esto es la pantalla de error y el botón de reintentar
  Center _snapshotErrorBuilder ( AsyncSnapshot < _MovementData > snapshot )
  {
    return Center (
      child: Padding (
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.red,
            ),
            const SizedBox(height: 12),
            const Text(
              'No se pudieron cargar los movimientos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${snapshot.error}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _reload,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  //  si la snapshot está vacía, se muestra esta pantalla con el error
  Center _snapshotEmptyBuilder ()
  {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.swap_vert_rounded,
              size: 64,
              color: AppTheme.navy,
            ),
            SizedBox(height: 16),
            Text(
              'No hay movimientos registrados.',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Los movimientos de inventario aparecerán aquí.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }


  Container _buildMovementCard(InventoryMovement movement, ProductInfo product, Color movementColor, Map<String, String> warehouses, bool canManage,) {

    final warehouseName = movement.warehouseId == null
        ? 'Sin almacén'
        : warehouses[movement.warehouseId] ?? 'Almacén no disponible';

    return Container (
      //  card itself
      margin: const EdgeInsets.only ( bottom: 12 ) ,
      decoration: BoxDecoration (
        color: Colors.white,
        borderRadius: BorderRadius.circular ( 16 ) ,
        boxShadow: [
          BoxShadow (
            color: Colors.black.withValues ( alpha: 0.05 ) ,
            blurRadius: 10 ,
            offset: const Offset ( 0, 4 ) ,
          ),
        ],
      ) ,

      //  children
      child: Padding (
        padding: const EdgeInsets.all ( 2 ) ,

        //  column start ---
        child: Column (
          crossAxisAlignment: CrossAxisAlignment.start ,
          children: [

            //  row start ---
            Row(
              children: [


                //  movement icon
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: movementColor.withValues(
                      alpha: 0.10,
                    ),
                    borderRadius:
                    BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _movementIcon(movement.type),
                    color: movementColor,
                  ),
                ),

                //  sized box next to the icon
                const SizedBox ( width: 12 ) ,
                Expanded(

                  // column start ---
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [

                      //  tipo de movimiento TEXTO
                      Text(
                        _movementTypeLabel ( movement.type ) ,
                        style: const TextStyle (
                          fontSize: 17 ,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.navy,
                        ) ,
                      ) ,
                      const SizedBox(height: 3),

                      //  nombre del producto
                      Text(
                        product.name,
                        style: TextStyle(color: Colors.grey.shade600),
                      ),

                      //  fecha del registro
                      Text(
                          InventoryMovement.GetDateComplete ( movement.createdAt )
                      ) ,
                    ],
                  ),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: movement.status ==
                        MovementStatus.confirmed
                        ? Colors.green.withValues(
                      alpha: 0.10,
                    )
                        : Colors.orange.withValues(
                      alpha: 0.10,
                    ),
                    borderRadius:
                    BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel(movement.status),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: movement.status ==
                          MovementStatus.confirmed
                          ? Colors.green.shade700
                          : Colors.orange.shade700,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox ( height: 14 ) ,

            Row(
              children: [
                // Cantidad y unidad de medida
                const Icon(Icons.numbers, size: 18),
                const SizedBox(width: 6),
                Text('Cantidad: ${movement.quantity}'),
                const SizedBox(width: 16),

                Text(
                  product.unitCode,
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Icon(
                  Icons.warehouse_outlined,
                  size: 18,
                  color: Colors.grey.shade700,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Almacén: $warehouseName',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),

            //  Observación: messsage
            if ( movement.notes != null &&
                movement.notes!.isNotEmpty )...[
              const SizedBox ( height: 8 ) ,
              Text (
                'Observación: ${ movement.notes }' ,
                style: TextStyle ( color: Colors.grey.shade700 ) ,
              ) ,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDateExpansionTile(
      String dateStr,
      List<InventoryMovement> dayMovements,
      Map<String, ProductInfo> products,
      Map<String, String> warehouses,
      bool canManage,
      ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ExpansionTile(
          initiallyExpanded: true, // Set to false if you want them collapsed by default
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          title: Text(
            dateStr,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: AppTheme.navy,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.navy.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${dayMovements.length}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.navy,
              ),
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: dayMovements.map((movement) {
                  final product = products[movement.productId]!;
                  final movementColor = _movementColor(movement.type);

                  // Reusing your existing card builder, but removing its outer margin
                  // so it nests cleanly inside the ExpansionTile.
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _buildMovementCard(
                      movement,
                      product,
                      movementColor,
                      warehouses,
                      canManage,
                    ),                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
//#endregion

}




Map < String , List < InventoryMovement > > _groupMovementsByDate ( List < InventoryMovement > movementsList ) {
  final output = < String , List < InventoryMovement > > {} ;

  for ( final currentMovementSeen in movementsList )
  {
    final dateString = InventoryMovement.GetDateDay ( currentMovementSeen.createdAt ) ;
    output.putIfAbsent ( dateString, () => [] ).add ( currentMovementSeen ) ;
  }

  return output;
}

// ============================================================
// DATOS
// ============================================================


class _MovementData {
  final List<InventoryMovement> movements;
  final Map<String, ProductInfo> products;
  final Map<String, String> warehouses;

  const _MovementData({
    required this.movements,
    required this.products,
    required this.warehouses,
  });
}


class ProductInfo {
  final String id;
  final String sku;
  final String name;
  final String unitCode;

  const ProductInfo({
    required this.id,
    required this.sku,
    required this.name,
    required this.unitCode,
  });

  @override
  bool operator ==(Object other) {
    return other is ProductInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class OrganizationInfo {
  final String id;
  final String name;

  const OrganizationInfo({
    required this.id,
    required this.name,
  });

  @override
  bool operator ==(Object other) {
    return other is OrganizationInfo && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}