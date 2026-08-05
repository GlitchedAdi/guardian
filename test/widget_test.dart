import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/main.dart';

void main() {
  testWidgets('shows login screen after splash', (WidgetTester tester) async {
    await tester.pumpWidget(const GuardianApp());
    await tester.pump();

    expect(find.text('Guardian'), findsWidgets);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Continue as User'), findsOneWidget);
  });
}
