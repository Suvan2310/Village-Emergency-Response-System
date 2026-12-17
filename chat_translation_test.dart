import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/chat_translation_service.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';
import 'package:smart_rural_emergency/features/chat/ai_chat_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await OfflineAiAgent.instance.initialize();
  });

  group('ChatTranslationService Unit Tests', () {
    test('ChatTranslationService normalizes language codes correctly', () {
      final service = ChatTranslationService.instance;
      expect(service.normalizeLangCode('Telugu'), equals('te'));
      expect(service.normalizeLangCode('te_IN'), equals('te'));
      expect(service.normalizeLangCode('Hindi'), equals('hi'));
      expect(service.normalizeLangCode('English'), equals('en'));
      expect(service.normalizeLangCode('Tamil'), equals('ta'));
      expect(service.normalizeLangCode('Kannada'), equals('kn'));
    });

    test('ChatTranslationService translates initial greeting to Telugu, Hindi, Tamil, and Kannada', () async {
      final service = ChatTranslationService.instance;
      const greeting = 'Hello! I am your Rural Emergency AI Assistant. I can help with symptom checking, FAQs, and first aid information. How can I help you today?';

      final te = await service.translateText(text: greeting, targetLang: 'te');
      expect(te, contains('గ్రామీణ అత్యవసర AI సహాయకుడిని'));

      final hi = await service.translateText(text: greeting, targetLang: 'hi');
      expect(hi, contains('ग्रामीण आपातकालीन एआई सहायक'));

      final ta = await service.translateText(text: greeting, targetLang: 'ta');
      expect(ta, contains('கிராமப்புற அவசர AI உதவியாளர்'));

      final kn = await service.translateText(text: greeting, targetLang: 'kn');
      expect(kn, contains('ಗ್ರಾಮೀಣ ತುರ್ತು AI ಸಹಾಯಕ'));
    });

    test('ChatTranslationService translates clinical triage headers and directives into Telugu', () async {
      final service = ChatTranslationService.instance;
      const clinicalText = '🚨 [VERIFIED MEDICAL RESPONSE - Match: 95%]\n\nCardiac Arrest / Heart Attack Triage\n\nWARNING: Call emergency immediately\n\nIMMEDIATE ACTIONS:\n• Keep patient calm';

      final translated = await service.translateText(text: clinicalText, targetLang: 'te');
      expect(translated, contains('ధృవీకరించబడిన వైద్య ప్రతిస్పందన'));
      expect(translated, contains('గుండెపోటు అత్యవసర విభజన'));
      expect(translated, contains('తక్షణ చర్యలు:'));
      expect(translated, contains('రోగిని ప్రశాంతంగా ఉంచండి'));
    });
  });

  group('AIChatScreen Text Translation UI & Workflow Tests', () {
    testWidgets('AIChatScreen renders translation ribbon with language selection chips', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Verify translation ribbon and header (strictly Telugu and English)
      expect(find.text('Translate to:'), findsOneWidget);
      expect(find.text('తెలుగు'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('हिन्दी'), findsNothing);
      expect(find.text('தமிழ்'), findsNothing);
      expect(find.text('ಕನ್ನಡ'), findsNothing);

      // Verify Translate action button on initial message bubble
      expect(find.text('Translate'), findsOneWidget);
      expect(find.byIcon(Icons.translate), findsWidgets);
    });

    testWidgets('Tapping Translate button on message translates text to Telugu and toggles back', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Initial message is English
      expect(find.textContaining('Rural Emergency AI Assistant'), findsOneWidget);
      expect(find.text('Translated'), findsNothing);

      // Tap Translate on the message bubble
      final translateBtn = find.text('Translate');
      expect(translateBtn, findsOneWidget);
      await tester.tap(translateBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Now translated to Telugu and displays Translated badge and Show Original button
      expect(find.textContaining('గ్రామీణ అత్యవసర AI సహాయకుడిని'), findsOneWidget);
      expect(find.text('Translated'), findsOneWidget);
      expect(find.text('Show Original'), findsOneWidget);

      // Tap Show Original to toggle back
      await tester.tap(find.text('Show Original'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('Rural Emergency AI Assistant'), findsOneWidget);
      expect(find.text('Translate'), findsOneWidget);
      expect(find.text('Translated'), findsNothing);
    });

    testWidgets('Switching target language in ribbon updates target and translates messages instantly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Tap Telugu chip in ribbon
      await tester.tap(find.text('తెలుగు'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Message automatically translates to Telugu
      expect(find.textContaining('గ్రామీణ అత్యవసర AI సహాయకుడిని'), findsOneWidget);
      expect(find.text('Show Original'), findsOneWidget);

      // Tap English chip to revert
      await tester.tap(find.text('English'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('Rural Emergency AI Assistant'), findsOneWidget);
    });

    testWidgets('Input translation button translates draft text in chat buffer', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'Ask AI Symptom checker...');
      await tester.pump();

      // Tap input translate icon
      final inputTranslateBtn = find.byIcon(Icons.g_translate);
      expect(inputTranslateBtn, findsOneWidget);
      await tester.tap(inputTranslateBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify text in controller translated
      final textField = tester.widget<TextField>(inputFinder);
      expect(textField.controller?.text, contains('AI లక్షణాల తనిఖీని అడగండి...'));
    });

    testWidgets('Manual input and Send button remain functional without microphone button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Verify microphone button is completely removed
      expect(find.byIcon(Icons.mic), findsNothing);
      expect(find.byIcon(Icons.mic_none), findsNothing);

      // Manual input works cleanly
      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'severe chest pain');
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
      expect(find.textContaining('Cardiac Arrest / Heart Attack Triage'), findsOneWidget);

      // All 3 messages (initial AI greeting, user query, AI response) have Translate buttons
      expect(find.text('Translate'), findsNWidgets(3));
    });
  });
}
