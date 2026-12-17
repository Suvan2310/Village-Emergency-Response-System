import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/widgets/pulsing_warning_card.dart';
import 'package:smart_rural_emergency/core/services/localization_service.dart';
import 'package:smart_rural_emergency/features/first_aid/first_aid_detail_screen.dart';

void main() {
  setUp(() async {
    // Reset to English before each test
    await LocalizationController.instance.setLanguage('english');
  });

  group('PulsingWarningCard Tests', () {
    testWidgets('renders warning card and animates smoothly', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PulsingWarningCard(
              title: 'CRITICAL SAFETY ALERT',
              warningText: 'Do not apply tourniquet.',
            ),
          ),
        ),
      );

      expect(find.text('CRITICAL SAFETY ALERT'), findsOneWidget);
      expect(find.text('Do not apply tourniquet.'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

      // Verify smooth animation frames without crash
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 1400));
    });

    testWidgets('renders compact version with custom child', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PulsingWarningCard(
              title: 'TRIAGE ALERT',
              warningText: 'High risk condition detected.',
              isCompact: true,
              child: Text('Extra Action Info'),
            ),
          ),
        ),
      );

      expect(find.text('TRIAGE ALERT'), findsOneWidget);
      expect(find.text('High risk condition detected.'), findsOneWidget);
      expect(find.text('Extra Action Info'), findsOneWidget);
    });
  });

  group('FirstAidDetailScreen Dynamic Localization Tests', () {
    final mockGuide = {
      'id': 'snake_bite',
      'category': 'Snake Bite',
      'title': 'Emergency First Aid for Snake Bite',
      'voiceGuidanceText': 'Keep patient calm and still. Immobilize the bitten limb below heart level.',
      'steps': jsonEncode([
        'Move the patient away from snake.',
        'Keep the patient strictly at rest.',
        'Immobilize the bitten limb.'
      ]),
      'dos': jsonEncode(['Keep calm and reassured.', 'Note exact time of bite.']),
      'donts': jsonEncode(['Do not apply tourniquet.', 'Do not cut wound.']),
      'warningText': 'Venom spreads rapidly with movement. Call emergency transport immediately.'
    };

    testWidgets('loads guide in English and navigates steps cleanly', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'snake_bite',
            initialGuide: mockGuide,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 200));

      // Verify English Screen Header
      expect(find.text('Snake Bite'), findsOneWidget);

      // Verify Voice Guidance Panel in English
      expect(find.text('Voice Guidance'), findsOneWidget);
      expect(find.textContaining('START VOICE GUIDANCE'), findsOneWidget);

      // Verify Warning Card
      expect(find.text('CRITICAL SAFETY ALERT'), findsOneWidget);

      // Verify Step Slider Header
      expect(find.textContaining('STEP 1 OF'), findsOneWidget);

      // Verify navigation buttons in English
      expect(find.text('Next Step'), findsOneWidget);
      expect(find.text('Previous'), findsOneWidget);
      expect(find.text('Read Step'), findsWidgets);

      // Navigate Next Step
      await tester.ensureVisible(find.text('Next Step'));
      await tester.tap(find.text('Next Step'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('STEP 2 OF'), findsOneWidget);

      // Switch to checklist
      await tester.ensureVisible(find.text('Checklist'));
      await tester.tap(find.text('Checklist'));
      await tester.pump(const Duration(milliseconds: 300));

      // Switch back to Step Slider
      await tester.ensureVisible(find.text('Step Slider'));
      await tester.tap(find.text('Step Slider'));
      await tester.pump(const Duration(milliseconds: 300));

      // Verify Dos and Don'ts
      expect(find.text('DO\'S'), findsOneWidget);
      expect(find.text('DON\'TS'), findsOneWidget);
    });

    testWidgets('translates all UI components dynamically when language changes to Hindi', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'snake_bite',
            initialGuide: mockGuide,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));

      // Switch language to Hindi via LocalizationController
      await LocalizationController.instance.setLanguage('hindi');
      await tester.pump(const Duration(milliseconds: 300));

      // Verify AppBar category translated to Hindi
      expect(find.text('सांप का काटना'), findsOneWidget);

      // Verify Voice Guidance Panel translated to Hindi
      expect(find.text('वॉयस मार्गदर्शन'), findsOneWidget);
      expect(find.textContaining('वॉयस मार्गदर्शन शुरू करें'), findsOneWidget);

      // Verify Critical Safety Alert translated to Hindi
      expect(find.text('महत्वपूर्ण सुरक्षा चेतावनी'), findsOneWidget);
      expect(find.textContaining('चिकित्सा चेतावनी'), findsOneWidget);

      // Verify Emergency Actions section headers
      expect(find.text('आपातकालीन कदम'), findsOneWidget);
      expect(find.textContaining('मुख्य उपचार चरण'), findsOneWidget);
      expect(find.text('स्टेप स्लाइडर'), findsOneWidget);
      expect(find.text('चेकलिस्ट'), findsOneWidget);

      // Verify Step Badge and Instruction
      expect(find.textContaining('चरण 1 /'), findsOneWidget);
      expect(find.textContaining('मरीज को सांप से दूर'), findsWidgets);

      // Verify Action Buttons
      expect(find.text('चरण सुनें'), findsWidgets);
      expect(find.text('अगला चरण'), findsOneWidget);
      expect(find.text('पिछला'), findsOneWidget);

      // Verify DOs and DONTs headers
      expect(find.text('क्या करें'), findsOneWidget);
      expect(find.text('क्या न करें'), findsOneWidget);
    });

    testWidgets('translates all UI components dynamically when language changes to Telugu', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'snake_bite',
            initialGuide: mockGuide,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));

      // Switch language to Telugu
      await LocalizationController.instance.setLanguage('telugu');
      await tester.pump(const Duration(milliseconds: 300));

      // Verify AppBar translated to Telugu
      expect(find.text('పాము కాటు'), findsOneWidget);

      // Verify Voice Guidance Panel
      expect(find.text('వాయిస్ మార్గదర్శకత్వం'), findsOneWidget);
      expect(find.textContaining('వాయిస్ మార్గదర్శకత్వం ప్రారంభించండి'), findsOneWidget);

      // Verify Warning Card
      expect(find.text('కీలక భద్రతా హెచ్చరిక'), findsOneWidget);
      expect(find.textContaining('వైద్య హెచ్చరిక'), findsOneWidget);

      // Verify Emergency Actions section
      expect(find.text('అత్యవసర చర్యలు'), findsOneWidget);
      expect(find.textContaining('ముఖ్య చికిత్స దశలు'), findsOneWidget);
      expect(find.text('దశల స్లైడర్'), findsOneWidget);
      expect(find.text('చెక్ లిస్ట్'), findsOneWidget);

      // Verify Step 1 in Telugu
      expect(find.textContaining('దశ 1 /'), findsOneWidget);
      expect(find.textContaining('రోగిని పాము నుండి దూరంగా'), findsWidgets);

      // Verify Buttons in Telugu
      expect(find.text('దశను వినండి'), findsWidgets);
      expect(find.text('తదుపరి దశ'), findsOneWidget);
      expect(find.text('మునుపటి'), findsOneWidget);

      // Verify DOs & DONTs
      expect(find.text('చేయవలసినవి'), findsOneWidget);
      expect(find.text('చేయకూడనివి'), findsOneWidget);
    });

    testWidgets('translates correctly to Tamil and Kannada', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'heart_attack',
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));

      // Test Tamil
      await LocalizationController.instance.setLanguage('tamil');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('மாரடைப்பு'), findsOneWidget);
      expect(find.text('முக்கிய பாதுகாப்பு எச்சரிக்கை'), findsOneWidget);
      expect(find.text('குரல் வழிகாட்டல்'), findsOneWidget);
      expect(find.text('அடுத்த படி'), findsOneWidget);
      expect(find.text('முந்தையது'), findsOneWidget);

      // Test Kannada
      await LocalizationController.instance.setLanguage('kannada');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ಹೃದಯಾಘಾತ'), findsOneWidget);
      expect(find.text('ನಿರ್ಣಾಯಕ ಸುರಕ್ಷತಾ ಎಚ್ಚರಿಕೆ'), findsOneWidget);
      expect(find.text('ಧ್ವನಿ ಮಾರ್ಗದರ್ಶನ'), findsOneWidget);
      expect(find.text('ಮುಂದಿನ ಹಂತ'), findsOneWidget);
      expect(find.text('ಹಿಂದಿನದು'), findsOneWidget);
    });

    testWidgets('handles narrow screen dimensions without overflow in regional languages', (WidgetTester tester) async {
      // Test on narrow phone screen (360x640)
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'snake_bite',
            initialGuide: mockGuide,
          ),
        ),
      );

      FlutterError.onError = (FlutterErrorDetails details) {
        // ignore: avoid_print
        print('FULL FLUTTER ERROR:\n${details.toString()}');
      };

      for (final lang in ['hindi', 'telugu', 'tamil', 'kannada']) {
        await LocalizationController.instance.setLanguage(lang);
        await tester.pump(const Duration(milliseconds: 300));

        final ex = tester.takeException();
        if (ex != null) {
          // ignore: avoid_print
          print('DEBUG OVERFLOW for $lang: $ex');
        }
        expect(ex, isNull);
      }
    });

    testWidgets('interacts with dropdown directly on First Aid Detail screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: FirstAidDetailScreen(
            guideId: 'cpr',
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));

      // Find Dropdown
      final dropdownFinder = find.byType(DropdownButton<String>);
      expect(dropdownFinder, findsOneWidget);

      // Tap Dropdown to open menu
      await tester.tap(dropdownFinder);
      await tester.pump(const Duration(milliseconds: 300));

      // Select HINDI from menu
      final hindiItem = find.text('HINDI').last;
      await tester.tap(hindiItem);
      await tester.pump(const Duration(milliseconds: 300));

      expect(LocalizationController.instance.currentLanguage, 'hindi');
      expect(find.text('महत्वपूर्ण सुरक्षा चेतावनी'), findsOneWidget);
    });
  });
}
