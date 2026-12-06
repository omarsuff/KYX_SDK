import 'package:flutter_test/flutter_test.dart';

import 'package:valify_biometrics_demo/main.dart';

void main() {
  testWidgets('App loads', (WidgetTester tester) async {
    await tester.pumpWidget(const ValifyDemoApp());
    expect(find.text('Valify biometrics demo'), findsOneWidget);
  });
}