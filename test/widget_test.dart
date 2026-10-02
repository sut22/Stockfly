import 'package:flutter_test/flutter_test.dart';
import 'package:stockfly/main.dart';

void main() {
  testWidgets('StockFlow inicia correctamente', (WidgetTester tester) async {
    await tester.pumpWidget(const StockFlowApp());

    expect(find.byType(StockFlowApp), findsOneWidget);
  });
}