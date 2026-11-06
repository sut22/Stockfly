import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stockfly/services/inventory_service.dart';
import 'package:stockfly/services/user_images_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/products_provider.dart';
import 'providers/users_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_screen.dart';
import 'services/admin_service.dart';
import 'services/auth_service.dart';
import 'services/profile_service.dart';
import 'services/organization_service.dart';
import 'services/inventory_movement_service.dart';
import 'services/product_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  }

  runApp(const StockFlowApp());
}

class StockFlowApp extends StatelessWidget {
  const StockFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (!SupabaseConfig.isConfigured) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const ConfigurationScreen(),
      );
    }

    final supabaseClient = Supabase.instance.client;

    return MultiProvider(
      providers: [
        Provider<AuthService>(
          create: (_) => AuthService(supabaseClient),
        ),
        Provider<ProfileService>(
          create: (_) => ProfileService(supabaseClient),
        ),
        Provider<AdminService>(
          create: (_) => AdminService(supabaseClient),
        ),
        Provider<OrganizationService>(
          create: (context) => OrganizationService(
            Supabase.instance.client,
          ),
        ),
        Provider<InventoryMovementService>(
          create: (context) => InventoryMovementService(
            Supabase.instance.client,
          ),
        ),
        Provider<ProductService>(
          create: (_) => ProductService(supabaseClient),
        ),
        Provider<UserImagesService>(
          create: (_) => UserImagesService ( supabaseClient )
        ),
        Provider<InventoryService>(
          create: (_) => InventoryService(supabaseClient),
        ),
        ChangeNotifierProvider<UsersProvider>(
          create: (context) => UsersProvider(
            context.read<ProfileService>(),
          ),
        ),
        ChangeNotifierProvider<ProductsProvider>(
          create: (context) => ProductsProvider(
            context.read<ProductService>(),
          ),
        ),
        ChangeNotifierProxyProvider2<
            AuthService,
            ProfileService,
            AuthProvider>(
          create: (context) => AuthProvider(
            authService: context.read<AuthService>(),
            profileService: context.read<ProfileService>(),
          ),
          update: (_, authService, profileService, previous) {
            return previous ??
                AuthProvider(
                  authService: authService,
                  profileService: profileService,
                );
          },
        ),
      ],
      child: const StockFlowAppContent(),
    );
  }
}

class StockFlowAppContent extends StatefulWidget {
  const StockFlowAppContent({super.key});

  @override
  State<StockFlowAppContent> createState() => _StockFlowAppContentState();
}

class _StockFlowAppContentState extends State<StockFlowAppContent> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().signOut();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'StockFlow',
      theme: AppTheme.lightTheme,
      home: authProvider.isAuthenticated
          ? const HomeScreen()
          : const LoginScreen(),
    );
  }
}

class ConfigurationScreen extends StatelessWidget {
  const ConfigurationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('StockFlow'),
      ),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Supabase todavía no está configurado.\n\n'
                'Ejecuta la aplicación utilizando SUPABASE_URL '
                'y SUPABASE_PUBLISHABLE_KEY.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}