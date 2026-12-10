import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stockfly/main.dart';
import 'package:stockfly/core/config/supabase_config.dart';
import 'package:stockfly/screens/auth/login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: 'https://stockfly-test.example.com',
      publishableKey: 'test-publishable-key',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
      ),
    );
  });

  tearDownAll(() async {
    await Supabase.instance.dispose();
  });

  testWidgets(
    'StockFlow inicia correctamente',
        (WidgetTester tester) async {
      await tester.pumpWidget(const StockFlowApp());
      await tester.pumpAndSettle();

      expect(find.byType(StockFlowApp), findsOneWidget);
      expect(find.byType(MaterialApp), findsOneWidget);

      if (SupabaseConfig.isConfigured) {
        expect(find.byType(LoginScreen), findsOneWidget);
      } else {
        expect(find.byType(ConfigurationScreen), findsOneWidget);
      }

      expect(tester.takeException(), isNull);
    },
  );
}