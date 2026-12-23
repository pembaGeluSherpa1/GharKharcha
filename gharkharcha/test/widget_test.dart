import 'package:flutter_test/flutter_test.dart';

import 'package:gharkharcha/main.dart';

void main() {
  testWidgets('Login page renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(const GharKharchaApp());
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
