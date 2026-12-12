import 'package:flutter_test/flutter_test.dart';
import 'package:beeloved/main.dart';

void main() {
  testWidgets('shows safe setup guidance when backend is not configured', (tester) async {
    await tester.pumpWidget(const BeeLovedApp(backendConfigured: false));
    expect(find.textContaining('BEELOVED setup is incomplete'), findsOneWidget);
    expect(find.textContaining('service-role key'), findsOneWidget);
  });
}
