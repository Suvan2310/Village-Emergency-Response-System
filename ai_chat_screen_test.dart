import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';
import 'package:smart_rural_emergency/features/chat/ai_chat_screen.dart';

void main() {
  setUpAll(() async {
    await OfflineAiAgent.instance.initialize();
  });

  testWidgets('AIChatScreen: generic "pain" triggers ambiguity gating without false cardiac response', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    // Initial greeting message is present
    expect(find.textContaining('Rural Emergency AI Assistant'), findsOneWidget);

    // Enter generic ambiguous phrase "pain"
    final inputFinder = find.byType(TextField);
    expect(inputFinder, findsOneWidget);

    await tester.enterText(inputFinder, 'I have bad pain and it hurts');
    await tester.tap(find.byType(IconButton));
    await tester.pump();

    // Fast forward the 600ms AI routing timer
    await tester.pump(const Duration(milliseconds: 700));

    // Verify user message appears
    expect(find.text('I have bad pain and it hurts'), findsOneWidget);

    // Verify ambiguity gating response triggered
    expect(find.textContaining('[CLINICAL CLARIFICATION REQUIRED]'), findsOneWidget);
    expect(find.textContaining('Affected body part'), findsOneWidget);

    // Must NOT trigger verified cardiac response
    expect(find.textContaining('VERIFIED MEDICAL RESPONSE'), findsNothing);
    expect(find.textContaining('Cardiac Arrest'), findsNothing);
  });

  testWidgets('AIChatScreen: "chest pain" qualifies anchor match and displays verified emergency response', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'severe chest pain');
    await tester.tap(find.byType(IconButton));
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 700));

    // Verify verified medical response is displayed with high confidence
    expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
    expect(find.textContaining('Cardiac Arrest / Heart Attack Triage'), findsOneWidget);
    expect(find.textContaining('IMMEDIATE ACTIONS:'), findsOneWidget);
  });

  testWidgets('AIChatScreen: unmapped random query triggers [CLINICAL CLARIFICATION REQUIRED]', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'xyz abc unknown condition');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // Verify ambiguity gate triggers for unmapped query
    expect(find.textContaining('[CLINICAL CLARIFICATION REQUIRED]'), findsOneWidget);
  });

  testWidgets('AIChatScreen: colloquial gastroenteritis phrasing displays verified response', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'puking and loose motions after bad food');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
    expect(find.textContaining('Acute Food Poisoning & Gastroenteritis Triage'), findsOneWidget);
  });

  testWidgets('AIChatScreen: colloquial stroke phrasing displays verified neurological response', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'face drooping and slurred speech');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
    expect(find.textContaining('Neurological & Stroke Triage'), findsOneWidget);
  });

  testWidgets('AIChatScreen: renders 128-D Vector AI Active banner and displays Architecture specs dialog', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    // Verify 128-D Banner is visible
    expect(find.textContaining('128-D Vector AI Active'), findsOneWidget);
    expect(find.text('Architecture'), findsOneWidget);

    // Tap Architecture button
    await tester.tap(find.text('Architecture'));
    await tester.pumpAndSettle();

    // Verify dialog content
    expect(find.text('128-D Vector AI Engine'), findsOneWidget);
    expect(find.textContaining('128 dense float32 dimensions'), findsOneWidget);

    // Close dialog
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('128-D Vector AI Engine'), findsNothing);
  });

  testWidgets('AIChatScreen: indirect phrasing "Slumped forward with cold sweat" evaluates via 128-D Vector AI and displays telemetry card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'Slumped forward with cold sweat');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // Verify 128-D Vector verified response and telemetry card appear
    expect(find.textContaining('128-D Vector Match'), findsOneWidget);
    expect(find.textContaining('128-D VECTOR AI MATCH'), findsOneWidget);
    expect(find.textContaining('TOP DIFFERENTIAL CANDIDATES (128-D SPACE):'), findsOneWidget);
    expect(find.textContaining('Call 108'), findsOneWidget);
    expect(find.textContaining('Guide'), findsOneWidget);
  });

  testWidgets('AIChatScreen: tapping 128-D quick chip dispatches vector triage with differential candidates', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    // Tap the quick vector chip (scrolling if needed in the horizontal list)
    final chipFinder = find.text('⚡ [128-D] Two Fang Marks');
    await tester.ensureVisible(chipFinder);
    await tester.pumpAndSettle();
    await tester.tap(chipFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // Verify response
    expect(find.textContaining('Snake Bite'), findsWidgets);
    expect(find.textContaining('128-D VECTOR AI MATCH'), findsOneWidget);
  });

  testWidgets('AIChatScreen: ambiguous trauma vs systemic prompt renders dynamic clarification card and resolves upon option tap', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AIChatScreen(),
      ),
    );

    final inputFinder = find.byType(TextField);
    await tester.enterText(inputFinder, 'dizzy and lightheaded with cut on leg bleeding');
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // Verify dynamic triage clarification card is rendered
    expect(find.textContaining('DYNAMIC TRIAGE CLARIFICATION'), findsOneWidget);
    expect(find.textContaining('CLINICAL CLARIFICATION REQUIRED'), findsOneWidget);

    // Verify option buttons appear
    final optionFinder = find.textContaining('chest pain / breathing difficulty');
    expect(optionFinder, findsOneWidget);

    // Scroll to option if needed and tap
    await tester.ensureVisible(optionFinder);
    await tester.pumpAndSettle();
    await tester.tap(optionFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Verify the option was selected and verified medical response card now renders!
    expect(find.textContaining('Selected:'), findsOneWidget);
    expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
    expect(find.textContaining('128-D VECTOR AI MATCH'), findsOneWidget);
  });
}
