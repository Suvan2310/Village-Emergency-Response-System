import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/features/chat/semantic_chat_screen.dart';
import 'package:smart_rural_emergency/features/home/home_screen.dart';
import 'package:smart_rural_emergency/features/dashboards/patient_dashboard.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';

void main() {
  group('NeuroSymptom AI SemanticChatScreen Widget & Navigation Tests', () {
    testWidgets('SemanticChatScreen renders initial welcome banner, samples, and input field', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      // Verify header / title
      expect(find.text('NeuroSymptom AI'), findsOneWidget);
      expect(find.textContaining('Offline Vector Engine (128-Dim)'), findsOneWidget);

      // Verify welcome message
      expect(find.textContaining('Welcome to NeuroSymptom AI!'), findsOneWidget);

      // Verify quick sample chips
      expect(find.text('Slumped forward with cold sweat'), findsOneWidget);
      expect(find.text('Two puncture pinpricks in tall grass'), findsOneWidget);

      // Verify input text field
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('Tapping quick sample chip triggers semantic evaluation and displays high confidence badge', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      // Tap on sample chip
      final sampleFinder = find.text('Slumped forward with cold sweat');
      expect(sampleFinder, findsOneWidget);
      await tester.tap(sampleFinder);
      await tester.pump();

      // Fast forward the 250ms processing delay
      await tester.pump(const Duration(milliseconds: 350));

      // Verify user query message
      expect(find.text('Slumped forward with cold sweat'), findsWidgets);

      // Verify category card matches Cardiac Arrest
      expect(find.textContaining('Cardiac / Heart Attack'), findsWidgets);

      // Verify High Semantic Match badge
      expect(find.textContaining('High Semantic Match'), findsOneWidget);

      // Verify Action buttons (Call 108 & Open Guide)
      expect(find.text('Call 108'), findsOneWidget);
      expect(find.text('Open Guide'), findsOneWidget);
    });

    testWidgets('Entering extremely vague query displays Low Confidence warning flag', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      final inputField = find.byType(TextField);
      await tester.enterText(inputField, 'just feeling a bit tired today');

      // Tap send button icon
      final sendBtn = find.byIcon(Icons.send_rounded);
      await tester.tap(sendBtn);
      await tester.pump();

      // Fast-forward processing delay
      await tester.pump(const Duration(milliseconds: 350));

      // Should show warning flag
      expect(find.textContaining('Low Confidence Match — Please verify symptoms manually'), findsOneWidget);
    });

    testWidgets('HomeScreen: NeuroSymptom AI standalone card box is cleanly removed from body and Responder Triage icon is in top action bar', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(userRole: 'citizen'),
        ),
      );

      // Verify Responder & Triage Acknowledgment icon in top action bar
      final triageIcon = find.byTooltip('Responder & Triage Acknowledgment');
      expect(triageIcon, findsOneWidget);

      // Verify Profile, Reports, and Chat icons exist in top action bar
      expect(find.byTooltip('Profile'), findsOneWidget);
      expect(find.byTooltip('My Medical Profile & Reports'), findsOneWidget);
      expect(find.byTooltip('AI Symptom Checker & Chat'), findsOneWidget);

      // Standalone NeuroSymptom AI card box is completely removed from home screen body
      expect(find.text('OFFLINE VECTOR AI'), findsNothing);
      expect(find.text('NeuroSymptom AI'), findsNothing);

      // Tap Responder Triage icon to verify direct push to HospitalResponderPortal without login wall
      await tester.tap(triageIcon);
      await tester.pumpAndSettle();

      expect(find.byType(HospitalResponderPortal), findsOneWidget);
      expect(find.text('Community & Responder Triage Portal'), findsWidgets);
    });

    testWidgets('PatientDashboard: NeuroSymptom AI standalone card box is removed and Responder Triage icon is in action bar', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PatientDashboard(
            owner: {
              'id': 1,
              'name': 'Ramesh Kumar',
              'phone': '9876543210',
              'location': 'Rampur Village',
              'role': 'Patient',
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify Responder & Triage Acknowledgment icon in top action bar
      final triageIcon = find.byTooltip('Responder & Triage Acknowledgment');
      expect(triageIcon, findsOneWidget);

      // Standalone NeuroSymptom AI card box is completely removed
      expect(find.text('OFFLINE VECTOR AI'), findsNothing);
      expect(find.text('NeuroSymptom AI'), findsNothing);

      // Tap Responder Triage icon to verify direct push to HospitalResponderPortal
      await tester.tap(triageIcon);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(HospitalResponderPortal), findsOneWidget);
    });
  });
}
