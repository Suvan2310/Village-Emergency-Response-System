import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/widgets/visual_step_guidance.dart';
import 'package:smart_rural_emergency/core/services/localization_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await LocalizationController.instance.setLanguage('english');
  });

  group('VisualStepGuidance Rendering Tests for All 5 Guides', () {
    const guides = [
      'snake_bite',
      'heart_attack',
      'cpr',
      'pregnancy_emergency',
      'bleeding',
    ];

    for (final guideId in guides) {
      testWidgets('renders all 5 steps for $guideId with valid cues and animations', (WidgetTester tester) async {
        for (int step = 0; step < 5; step++) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: VisualStepGuidance(
                  guideId: guideId,
                  stepIndex: step,
                ),
              ),
            ),
          );

          // Verify step pill text
          expect(find.text('STEP ${step + 1}'), findsOneWidget);

          // Verify animation frames tick smoothly
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 200));

          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('VisualStepGuidance Specific Visualizer Validations', () {
    testWidgets('renders CPR compression visualizer with 100-120 BPM rate gauge', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'cpr',
              stepIndex: 3, // Step 4: Compressions
            ),
          ),
        ),
      );

      expect(find.textContaining('COMPRESS 100-120 BPM'), findsOneWidget);
      expect(find.text('RATE: 100 - 120 BPM'), findsOneWidget);
      expect(find.textContaining('DEPTH:'), findsOneWidget);

      // Verify metronome rhythm animation loop
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders Heart Attack W-Position and Loosen Clothing visualizers', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'heart_attack',
              stepIndex: 0, // Step 1: Sit
            ),
          ),
        ),
      );

      expect(find.textContaining('SIT IN W-POSITION'), findsWidgets);
      await tester.pump(const Duration(milliseconds: 300));

      // Switch to Step 2: Loosen
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'heart_attack',
              stepIndex: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('UNBUTTON COLLAR & BELT'), findsOneWidget);
    });

    testWidgets('renders Snake Bite elevation and splint visualizers', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'snake_bite',
              stepIndex: 3, // Below heart
            ),
          ),
        ),
      );

      expect(find.text('POSITION BELOW HEART LEVEL'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    });

    testWidgets('renders Bleeding direct pressure and elevation above heart', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'bleeding',
              stepIndex: 0, // Direct pressure
            ),
          ),
        ),
      );

      expect(find.text('FIRM DIRECT PRESSURE'), findsOneWidget);

      // Step 2: Elevate above heart
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'bleeding',
              stepIndex: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('ELEVATE ABOVE HEART LEVEL'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    });

    testWidgets('renders Pregnancy 30 degree left lateral tilt visualizer', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'pregnancy_emergency',
              stepIndex: 0,
            ),
          ),
        ),
      );

      expect(find.text('TILT LEFT 30° LATERAL'), findsOneWidget);
    });
  });

  group('VisualStepGuidance Fallback and Multilingual Tests', () {
    testWidgets('renders generic fallback placeholder for custom or unmapped guide IDs', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'unknown_tropical_fever',
              stepIndex: 7,
            ),
          ),
        ),
      );

      expect(find.text('CRITICAL STEP 8'), findsOneWidget);
      expect(find.byIcon(Icons.medical_information_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('translates action cue dynamically when global language changes to Hindi and Telugu', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'snake_bite',
              stepIndex: 0,
            ),
          ),
        ),
      );

      expect(find.text('MOVE TO SAFETY'), findsOneWidget);

      // Change to Hindi
      await LocalizationController.instance.setLanguage('hindi');
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'snake_bite',
              stepIndex: 0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('सुरक्षा की ओर जाएं'.toUpperCase()), findsOneWidget);

      // Change to Telugu
      await LocalizationController.instance.setLanguage('telugu');
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'snake_bite',
              stepIndex: 0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('సురక్షిత ప్రదేశానికి వెళ్ళండి'.toUpperCase()), findsOneWidget);
    });

    testWidgets('renders on constrained narrow screen (320px) without overflow', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VisualStepGuidance(
              guideId: 'cpr',
              stepIndex: 3,
              isCompact: true,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  });
}
