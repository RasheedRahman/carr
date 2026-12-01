import 'package:flutter_test/flutter_test.dart';
import 'package:carr_driver_app/core/service_locator.dart';
import 'package:carr_driver_app/main.dart';

void main() {
  setUpAll(() async {
    await configureDependencies();
  });

  testWidgets('Driver app boots', (WidgetTester tester) async {
    await tester.pumpWidget(const CarrDriverApp());
    await tester.pump();
    expect(find.text('Driver sign in'), findsOneWidget);
  });
}
