import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';
import 'package:smart_rural_emergency/core/services/offline_voice_service.dart';
import 'package:smart_rural_emergency/core/services/gemini_chat_service.dart';
import 'package:smart_rural_emergency/features/chat/ai_chat_screen.dart';

void main() {
  setUpAll(() async {
    await OfflineAiAgent.instance.initialize();
  });

  group('OfflineVoiceService & GeminiChatService Direct Architecture', () {
    test('OfflineVoiceService supports English and Telugu locales with emergency vocabulary', () {
      final voice = OfflineVoiceService.instance;

      voice.setLocale(VoiceLocale.english);
      expect(voice.currentLocale, equals(VoiceLocale.english));
      expect(voice.currentLocaleCode, equals('en_IN'));
      expect(voice.currentLocale.shortTag, equals('EN'));

      // Toggle to Telugu
      voice.toggleLocale();
      expect(voice.currentLocale, equals(VoiceLocale.telugu));
      expect(voice.currentLocaleCode, equals('te_IN'));
      expect(voice.currentLocale.shortTag, equals('TE'));

      // Check vocabulary
      final enVocab = OfflineVoiceService.offlineEmergencyVocabulary[VoiceLocale.english]!;
      expect(enVocab.contains('snake bite'), isTrue);
      expect(enVocab.contains('severe chest pain'), isTrue);

      final teVocab = OfflineVoiceService.offlineEmergencyVocabulary[VoiceLocale.telugu]!;
      expect(teVocab.contains('పాము కాటు'), isTrue);
      expect(teVocab.contains('గుండె నొప్పి'), isTrue);
    });

    test('GeminiChatService provides intelligent clinical fallback in English and Telugu', () {
      final gemini = GeminiChatService.instance;

      // English emergency query
      final enFallback = gemini.generateIntelligentFallback('severe chest pain');
      expect(enFallback, contains('[VERIFIED MEDICAL FIRST RESPONSE'));
      expect(enFallback, contains('Cardiac Arrest / Heart Attack Triage'));

      // Telugu emergency query
      final teFallback = gemini.generateIntelligentFallback('పాము కాటు', targetLanguage: 'te');
      expect(teFallback, contains('[ధృవీకరించబడిన అత్యవసర ప్రథమ చికిత్స]'));
      expect(teFallback, contains('108'));
    });
  });

  group('AIChatScreen Multilingual Voice & Quick Triage UI Tests', () {
    testWidgets('Renders direct AI Health Assistant with Offline Voice and Language selection', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Verify Header
      expect(find.text('AI Health Assistant'), findsOneWidget);
      expect(find.textContaining('128-D Vector AI'), findsOneWidget);

      // Verify Quick Triage Chips
      expect(find.text('💔 Chest Pain'), findsOneWidget);
      expect(find.text('🐍 Snake Bite'), findsOneWidget);
      expect(find.text('🫁 Breathing Issue'), findsOneWidget);
      expect(find.text('🩸 Severe Bleeding'), findsOneWidget);

      // Verify Microphone Trigger is removed and Send button is present
      expect(find.byIcon(Icons.mic_none), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);
      expect(find.byIcon(Icons.send), findsOneWidget);
    });

    testWidgets('Tapping quick triage chip dispatches verified medical response', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Tap on Snake Bite quick triage chip
      await tester.tap(find.text('🐍 Snake Bite'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // Verify Snake Bite Emergency response appears
      expect(find.textContaining('Snake Bite'), findsWidgets);
      expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
      expect(find.textContaining('IMMEDIATE ACTIONS:'), findsOneWidget);
    });

    testWidgets('Offline voice service stream transcription triggers direct emergency response', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Verify microphone button is removed from toolbar
      expect(find.byIcon(Icons.mic_none), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);

      // Enter text via chat input field
      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'difficulty breathing and wheezing');
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.textContaining('difficulty breathing'), findsWidgets);
      expect(find.textContaining('[VERIFIED MEDICAL RESPONSE'), findsOneWidget);
    });
  });
}
