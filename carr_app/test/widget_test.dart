import 'package:flutter_test/flutter_test.dart';
import 'package:carr_app/core/service_locator.dart';
import 'package:carr_app/main.dart';

void main() {
  setUpAll(() async {
    await configureDependencies();
  });

  testWidgets('Customer app boots to auth screen', (WidgetTester tester) async {
    await tester.pumpWidget(const CarrApp());
    await tester.pumpAndSettle();
    expect(find.text('Carr'), findsOneWidget);
  });
}
