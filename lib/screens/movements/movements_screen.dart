import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_profile.dart';
import '../../models/inventory_movement.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_movement_service.dart';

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
  Future < _MovementData > _loadData() async {
    final movementService = context.read < InventoryMovementService > () ;

    final movements = await movementService.listMovements () ; // movimientos registrados en supabase

    final productsData = await _supabaseClient // productos existentes en supabase
        .from('products')
        .select('id, sku, name, unit_code')
        .order('name');

    //  productos en un Map
    final products = < String , ProductInfo > {} ; // productId , data

    for ( final item in productsData ) {
      //          key                       data
      products [item['id'] as String] = ProductInfo (
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      ) ;
    }

    return _MovementData (
      movements: movements ,
      products: products ,
    ) ;
  } // _loadData () ---------


  //  recargar los widgets
  void _reload () {
    if ( !mounted ) return ;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if ( !mounted ) return ;

      setState( () { _dataFuture = _loadData () ; } ) ;
    } ) ;
  } // _reload () ------


  Future < void > _showCreateMovementDialog () async {
    final authProvider = context.read < AuthProvider > () ;
    final profile = authProvider.profile ;

    if ( profile == null ) {
      ScaffoldMessenger.of ( context ).showSnackBar(
        const SnackBar (
          content: Text ( 'No se pudo obtener el perfil del usuario.' ) ,
        ) ,
      ) ;
      return;
    }

    //#region ORGANIZACIONES ------------------------------------------------------------------------
    //  OrganizationInfo es una clase que consta de "id" y "name" para representar una organizacion
    List < OrganizationInfo > organizationsList = [] ;

    //  si el usuario es el ADMIN
    if ( profile.role == AppRole.sysadmin ) {
      //  organizaciones declaradas en Supabase
      final organizationsData = await _supabaseClient
          .from ( 'organizations' )
          .select ( 'id, name, status' )
          .eq ( 'status', 'active' )
          .order ( 'name' ) ;

      if ( !mounted ) return ;

      //  los datos se supabase son escritos en instancias de OrganizationInfo y pasados a organizationsList
      organizationsList = organizationsData.map < OrganizationInfo > ( ( item ) => OrganizationInfo (
          id: item['id'] as String,
          name: item['name'] as String? ?? '',
        ) ,
      ).toList () ;


      if ( organizationsList.isEmpty ) {
        ScaffoldMessenger.of ( context ).showSnackBar(
          const SnackBar (
            content: Text ( 'No hay organizaciones activas disponibles.' ) ,
          ) ,
        ) ;
        return ;
      }
    }
    //  si el usuario NO es el ADMIN
    else if ( profile.organizationId == null )
    {
      ScaffoldMessenger.of ( context ).showSnackBar(
        const SnackBar(
          content: Text ( 'El usuario no tiene una organización asignada.' ) ,
        ),
      ) ;
      return ;
    }
    //#endregion


    //region PRODUCTOS ----------------------------------------------------------
    final productsData = await _supabaseClient
        .from ( 'products' )
        .select ( 'id, sku, name, unit_code' )
        .order ( 'name' ) ;

    if ( !mounted ) return ;

    final products = productsData.map < ProductInfo > ( ( item ) => ProductInfo (
        id: item['id'] as String,
        sku: item['sku'] as String? ?? '',
        name: item['name'] as String? ?? '',
        unitCode: item['unit_code'] as String? ?? '',
      ),
    ).toList () ;

    if ( products.isEmpty ) {
      ScaffoldMessenger.of ( context ).showSnackBar(
        const SnackBar(
          content: Text ( 'No hay productos disponibles.' ) ,
        ),
      );
      return ;
    }

    final result = await showDialog < _CreateMovementResult > (
      context: context ,
      builder: (_) {
        return _CreateMovementDialog (
          organizations: organizationsList ,
          products: products ,
          isSysadmin: profile.role == AppRole.sysadmin ,
          defaultOrganizationId: profile.organizationId ,
        ) ;
      } ,
    ) ;

    if ( !mounted || result == null ) return ;
    try
    {
      await context.read < InventoryMovementService > ().createMovement (
        organizationId: result.organizationId ,
        productId: result.productId ,
        type: result.type ,
        quantity: result.quantity ,
        notes: result.notes ,
      ) ;

      if (!mounted) return;
      _reload();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Movimiento registrado correctamente.',
          ),
        ),
      );
    }
    catch ( e )
    {
      if ( !mounted ) return ;

      ScaffoldMessenger.of ( context ).showSnackBar(
        SnackBar(
          content: Text ( 'No se pudo registrar el movimiento: $e' ) ,
        ),
      );
    }
  }
  //#endregion

  //#region CONFIRMAR MOVIMIENTO
  Future < void > _confirmMovement ( InventoryMovement movement ) async
  {
    try {
      await context.read < InventoryMovementService >().confirmMovement ( movement.id ) ;

      if (!mounted) return;
      _reload();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Movimiento confirmado correctamente.' ) ,
        ) ,
      );
    }
    catch ( e )
    {
      if ( !mounted ) return ;

      ScaffoldMessenger.of ( context ).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo confirmar el movimiento: $e' ) ,
        ),
      );
    }
  }
  //#endregion


  //#region MOVEMENT TYPE STYLING
  String _movementTypeLabel ( MovementType type ) {
    switch ( type ) {
      case MovementType.entry : return 'Entrada' ;
      case MovementType.exit : return 'Salida' ;
      case MovementType.waste : return 'Merma' ;
    }
  }

  IconData _movementIcon(MovementType type) {
    switch ( type ) {
      case MovementType.entry : return Icons.arrow_downward_rounded ;
      case MovementType.exit : return Icons.arrow_upward_rounded ;
      case MovementType.waste : return Icons.delete_outline_rounded ;
    }
  }

  Color _movementColor ( MovementType type ) {
    switch ( type ) {
      case MovementType.entry : return Colors.green ;
      case MovementType.exit : return Colors.orange ;
      case MovementType.waste : return Colors.red ;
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
    final canManage = profile?.role == AppRole.almacenero || profile?.role == AppRole.sysadmin ;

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
                //  DIBUJAR LOS CARDS DE LOS MOVIMIENTOS
                final movement = data.movements [ index ] ;
                final product = data.products [ movement.productId ]! ;
                final movementColor = _movementColor ( movement.type ) ;

                final dateString = groupKeys [ index ] ;
                final dayMovements = groupedMovementsMap[dateString]!;

                return _buildDateExpansionTile(dateString, dayMovements, data.products, canManage);

                //return _buildMovementCard ( movement , product , movementColor , canManage ) ;
              },
            ),
          );
        },
      ),
    );
  }
  //#endregion WIDGETS


  //#region WIDGETS IMPLEMENTATIONS
  FloatingActionButton _newMovementFloatingButton ()
  {
    //  + NUEVO MOVIMIENTO
    return FloatingActionButton.extended (
        onPressed: _showCreateMovementDialog ,
        backgroundColor: AppTheme.navy ,
        foregroundColor: Colors.white ,
        icon: const Icon ( Icons.add ) ,
        label: const Text ( 'Nuevo movimiento' )
    ) ;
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



  Container _buildMovementCard ( InventoryMovement movement , ProductInfo product , Color movementColor , canManage )
  {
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
                        product?.name ?? 'Producto no encontrado' ,
                        style: TextStyle ( color: Colors.grey.shade600 ) ,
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
            Row (
              children: [
                //  # "CANTIDAD: 1.0 KG "
                const Icon ( Icons.numbers , size: 18 ) , // icono
                const SizedBox ( width: 6 ) ,
                Text ( 'Cantidad: ${ movement.quantity }' ) , // cantidad
                const SizedBox ( width: 16 ) ,

                if ( product != null ) Text ( // KG
                  product.unitCode ,
                  style: TextStyle ( color: Colors.grey.shade600 ) ,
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
            if ( movement.status == MovementStatus.pending &&
                canManage ) ...[
              const SizedBox ( height: 12 ) ,
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _confirmMovement(movement),
                  icon: const Icon(
                    Icons.check_circle_outline,
                  ),
                  label: const Text(
                    'Confirmar movimiento',
                  ),
                ),
              ),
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
                    child: _buildMovementCard(movement, product, movementColor, canManage),
                  );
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
// RESULTADO DEL FORMULARIO
// ============================================================

class _CreateMovementResult {
  final String organizationId;
  final String productId;
  final MovementType type;
  final double quantity;
  final String? notes;

  const _CreateMovementResult({
    required this.organizationId,
    required this.productId,
    required this.type,
    required this.quantity,
    required this.notes,
  });
}

// ============================================================
// DIALOGO DE CREAR MOVIMIENTO
// ============================================================

class _CreateMovementDialog extends StatefulWidget {
  final List<OrganizationInfo> organizations;
  final List<ProductInfo> products;
  final bool isSysadmin;
  final String? defaultOrganizationId;

  const _CreateMovementDialog({
    required this.organizations,
    required this.products,
    required this.isSysadmin,
    required this.defaultOrganizationId,
  });

  @override
  State<_CreateMovementDialog> createState() =>
      _CreateMovementDialogState();
}

class _CreateMovementDialogState
    extends State<_CreateMovementDialog> {
  late MovementType selectedType;
  late String selectedProductId;

  String? selectedOrganizationId;

  late final TextEditingController quantityController;
  late final TextEditingController notesController;

  @override
  void initState() {
    super.initState();

    selectedType = MovementType.entry;
    selectedProductId = widget.products.first.id;

    if (widget.isSysadmin) {
      selectedOrganizationId =
          widget.organizations.first.id;
    } else {
      selectedOrganizationId =
          widget.defaultOrganizationId;
    }

    quantityController = TextEditingController();
    notesController = TextEditingController();
  }

  @override
  void dispose() {
    quantityController.dispose();
    notesController.dispose();
    super.dispose();
  }

  void _submit() {
    final quantity = double.tryParse(
      quantityController.text.trim(),
    );

    if (selectedOrganizationId == null) {
      _showError(
        'Selecciona una organización.',
      );
      return;
    }

    if (quantity == null || quantity <= 0) {
      _showError(
        'Ingresa una cantidad mayor a 0.',
      );
      return;
    }

    Navigator.of(context).pop(
      _CreateMovementResult(
        organizationId: selectedOrganizationId!,
        productId: selectedProductId,
        type: selectedType,
        quantity: quantity,
        notes: notesController.text.trim().isEmpty
            ? null
            : notesController.text.trim(),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Registrar movimiento',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.isSysadmin) ...[
              DropdownButtonFormField<String>(
                initialValue: selectedOrganizationId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Organización',
                  border: OutlineInputBorder(),
                ),
                items: widget.organizations
                    .map(
                      (organization) =>
                      DropdownMenuItem<String>(
                        value: organization.id,
                        child: Text(
                          organization.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;

                  setState(() {
                    selectedOrganizationId = value;
                  });
                },
              ),
              const SizedBox(height: 16),
            ],

            // TIPO DE MOVIMIENTO
            DropdownButtonFormField<MovementType>(
              initialValue: selectedType,
              decoration: const InputDecoration(
                labelText: 'Tipo de movimiento',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: MovementType.entry,
                  child: Text('Entrada'),
                ),
                DropdownMenuItem(
                  value: MovementType.exit,
                  child: Text('Salida'),
                ),
                DropdownMenuItem(
                  value: MovementType.waste,
                  child: Text('Merma'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  selectedType = value;
                });
              },
            ),

            const SizedBox(height: 16),

            // PRODUCTO
            DropdownButtonFormField<String>(
              initialValue: selectedProductId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Producto',
                border: OutlineInputBorder(),
              ),
              items: widget.products
                  .map(
                    (product) => DropdownMenuItem<String>(
                  value: product.id,
                  child: Text(
                    '${product.name} (${product.sku})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  selectedProductId = value;
                });
              },
            ),

            const SizedBox(height: 16),

            // CANTIDAD
            TextField(
              controller: quantityController,
              keyboardType:
              const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            // OBSERVACIONES
            TextField(
              controller: notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observaciones',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Registrar'),
        ),
      ],
    );
  }











}























// ============================================================
// DATOS
// ============================================================

class _MovementData {
  final List<InventoryMovement> movements;
  final Map<String, ProductInfo> products;

  const _MovementData({
    required this.movements,
    required this.products,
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