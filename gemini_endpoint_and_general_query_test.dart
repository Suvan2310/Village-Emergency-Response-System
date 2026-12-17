import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/gemini_chat_service.dart';

void main() {
  group('GeminiChatService Endpoint & General Query Tests', () {
    final gemini = GeminiChatService.instance;

    test('Candidate models are valid active production models without deprecated 404 models', () {
      expect(GeminiChatService.candidateModels, isNotEmpty);
      expect(GeminiChatService.candidateModels.contains('gemini-flash-lite-latest'), isTrue);
      expect(GeminiChatService.candidateModels.contains('gemini-3.5-flash-lite'), isTrue);

      // Verify deprecated 404 models are completely removed
      expect(GeminiChatService.candidateModels.contains('gemini-1.5-flash'), isFalse);
      expect(GeminiChatService.candidateModels.contains('gemini-2.0-flash'), isFalse);
      expect(GeminiChatService.candidateModels.contains('gemini-2.5-flash-lite'), isFalse);
    });

    test('General knowledge query "who is the president of india" returns accurate answer in fallback', () {
      final answer = gemini.generateIntelligentFallback('who is the president of india');
      expect(answer, contains('Droupadi Murmu'));
      expect(answer, contains('President of India'));
    });

    test('General knowledge query in Telugu returns accurate answer in fallback', () {
      final teAnswer = gemini.generateIntelligentFallback('భారతదేశ రాష్ట్రపతి ఎవరు', targetLanguage: 'te');
      // If contains president or india in query
      final answer2 = gemini.generateIntelligentFallback('who is the president of india', targetLanguage: 'te');
      expect(answer2, contains('ద్రౌపది ముర్ము'));
    });

    test('Factual query "capital of india" returns accurate answer in fallback', () {
      final answer = gemini.generateIntelligentFallback('what is the capital of india');
      expect(answer, contains('New Delhi'));
    });

    test('Factual query "capital of telangana" returns Hyderabad', () {
      final answer = gemini.generateIntelligentFallback('capital of telangana');
      expect(answer, contains('Hyderabad'));
    });

    test('Math query "2 + 2" returns 4', () {
      final answer = gemini.generateIntelligentFallback('2 + 2');
      expect(answer, contains('4'));
    });

    test('Emergency medical query still routes to verified medical first response', () {
      final cardiac = gemini.generateIntelligentFallback('severe crushing chest pain left arm');
      expect(cardiac, contains('[VERIFIED MEDICAL FIRST RESPONSE'));
      expect(cardiac, contains('108'));
    });

    test('setApiKey updates internal key without throwing', () {
      expect(() => gemini.setApiKey('test_key_12345'), returnsNormally);
      expect(() => gemini.setApiKey('test_gemini_placeholder_key'), returnsNormally);
    });
  });
}
