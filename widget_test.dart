import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/main.dart';

void main() {
  testWidgets('App smoke test - verifies SmartRuralEmergencyApp builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const SmartRuralEmergencyApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
