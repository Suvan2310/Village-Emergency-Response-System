import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'network_service.dart';
import 'localization_service.dart';

/// Language definition for Chat Translation
class TranslationLanguage {
  final String code;
  final String name;
  final String nativeName;

  const TranslationLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
  });

  String get displayName => '$nativeName ($name)';
}

/// Offline-first Multilingual Text Translation Service for AIChatScreen.
/// Translates medical advice, triage recommendations, emergency queries, and chat messages
/// between English, Telugu, Hindi, Tamil, and Kannada.
class ChatTranslationService {
  static final ChatTranslationService instance = ChatTranslationService._internal();
  ChatTranslationService._internal();

  /// Supported translation languages: strictly Telugu and English
  static const List<TranslationLanguage> supportedLanguages = [
    TranslationLanguage(code: 'te', name: 'Telugu', nativeName: 'తెలుగు'),
    TranslationLanguage(code: 'en', name: 'English', nativeName: 'English'),
  ];

  /// Translation memory cache (Source:Target:Text -> TranslatedText)
  final Map<String, String> _cache = {};

  /// Normalizes language input to 2-letter standard code
  String normalizeLangCode(String lang) {
    final clean = lang.toLowerCase().trim();
    if (clean == 'telugu' || clean.startsWith('te')) return 'te';
    if (clean == 'hindi' || clean.startsWith('hi')) return 'hi';
    if (clean == 'tamil' || clean.startsWith('ta')) return 'ta';
    if (clean == 'kannada' || clean.startsWith('kn') || clean.startsWith('ka')) return 'kn';
    return 'en';
  }

  /// Translates text into target language with offline-first dictionary fallback
  Future<String> translateText({
    required String text,
    required String targetLang,
    String sourceLang = 'auto',
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return cleanText;

    final target = normalizeLangCode(targetLang);
    final source = sourceLang == 'auto' ? 'auto' : normalizeLangCode(sourceLang);

    // If source and target are the same language, return as-is
    if (source != 'auto' && source == target) return cleanText;

    // Check memory cache
    final cacheKey = '$source:$target:$cleanText';
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    // 1. Try offline translation dictionary
    final offlineTranslation = _translateOffline(cleanText, target);
    if (offlineTranslation != null && offlineTranslation.isNotEmpty) {
      _cache[cacheKey] = offlineTranslation;
      return offlineTranslation;
    }

    // 2. If online, attempt live network translation via Google Translate API
    if (NetworkService.instance.isOnline) {
      try {
        final onlineResult = await _translateOnline(cleanText, target);
        if (onlineResult != null && onlineResult.isNotEmpty) {
          _cache[cacheKey] = onlineResult;
          return onlineResult;
        }
      } catch (e) {
        debugPrint('⚠️ [ChatTranslationService] Online translation failed: $e. Using smart phrase fallback.');
      }
    }

    // 3. Fallback: Smart token/phrase substitution for mixed clinical text
    final smartFallback = _smartPhraseTranslate(cleanText, target);
    _cache[cacheKey] = smartFallback;
    return smartFallback;
  }

  /// Live online translation endpoint using Google Translate API
  Future<String?> _translateOnline(String text, String targetLang) async {
    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) return null; // Avoid network calls during widget tests

    final uri = Uri.parse(
      'https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=$targetLang&dt=t&q=${Uri.encodeComponent(text)}',
    );

    final response = await http.get(uri).timeout(const Duration(seconds: 4));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is List && decoded.isNotEmpty && decoded[0] is List) {
        final buffer = StringBuffer();
        for (final item in decoded[0]) {
          if (item is List && item.isNotEmpty) {
            buffer.write(item[0]?.toString() ?? '');
          }
        }
        final result = buffer.toString().trim();
        if (result.isNotEmpty) return result;
      }
    }
    return null;
  }

  /// Curated offline clinical translations for triage results and emergency prompts
  String? _translateOffline(String text, String targetLang) {
    if (targetLang == 'en') {
      // If target is English and text matches a localized key, find its English key
      for (final entry in _staticTranslations.entries) {
        for (final langEntry in entry.value.entries) {
          if (langEntry.value.trim() == text) {
            return entry.key;
          }
        }
      }
      return null;
    }

    final targetDict = _staticTranslations[text];
    if (targetDict != null && targetDict.containsKey(targetLang)) {
      return targetDict[targetLang];
    }

    return null;
  }

  /// Smart phrase and token translation for clinical emergency guidance
  String _smartPhraseTranslate(String text, String targetLang) {
    if (targetLang == 'en') {
      String enText = text;
      final tePhrases = _commonEmergencyPhrases['te'];
      if (tePhrases != null) {
        for (final entry in tePhrases.entries) {
          enText = enText.replaceAll(entry.value, entry.key);
        }
      }
      return enText;
    }

    String translated = text;

    // Translate common structured triage and chat banners
    final phrases = _commonEmergencyPhrases[targetLang];
    if (phrases != null) {
      for (final entry in phrases.entries) {
        translated = translated.replaceAll(entry.key, entry.value);
      }
    }

    return translated;
  }

  /// Curated static emergency translations for exact matches
  static const Map<String, Map<String, String>> _staticTranslations = {
    'Hello! I am your Rural Emergency AI Assistant. I can help with symptom checking, FAQs, and first aid information. How can I help you today?': {
      'te': 'నమస్కారం! నేను మీ గ్రామీణ అత్యవసర AI సహాయకుడిని. నేను లక్షణాల పరిశీలన, ప్రశ్నలు మరియు ప్రథమ చికిత్స సమాచారంలో సహాయపడగలను. ఈరోజు నేను మీకు ఎలా సహాయపడగలను?',
      'hi': 'नमस्ते! मैं आपका ग्रामीण आपातकालीन एआई सहायक हूं। मैं लक्षण जांच, अक्सर पूछे जाने वाले प्रश्नों और प्राथमिक चिकित्सा जानकारी में मदद कर सकता हूं। आज मैं आपकी कैसे मदद कर सकता हूं?',
      'ta': 'வணக்கம்! நான் உங்கள் கிராமப்புற அவசர AI உதவியாளர். அறிகுறிகள், கேள்விகள் மற்றும் முதலுதவி தகவல்களுக்கு நான் உதவ முடியும். இன்று நான் உங்களுக்கு எவ்வாறு உதவ முடியும்?',
      'kn': 'ನಮಸ್ಕಾರ! ನಾನು ನಿಮ್ಮ ಗ್ರಾಮೀಣ ತುರ್ತು AI ಸಹಾಯಕ. ಲಕ್ಷಣ ಪರಿಶೀಲನೆ, ಪ್ರಶ್ನೋತ್ತರ ಮತ್ತು ಪ್ರಥಮ ಚಿಕಿತ್ಸಾ ಮಾಹಿತಿಗೆ ನಾನು ಸಹಾಯ ಮಾಡಬಲ್ಲೆ. ಇಂದು ನಾನು ನಿಮಗೆ ಹೇಗೆ ಸಹಾಯ ಮಾಡಲಿ?',
    },
    'Chat history cleared. How can I help you today?': {
      'te': 'చాట్ చరిత్ర క్లియర్ చేయబడింది. ఈరోజు నేను మీకు ఎలా సహాయపడగలను?',
    },
    'Ask AI Symptom checker...': {
      'te': 'AI లక్షణాల తనిఖీని అడగండి...',
      'hi': 'एआई लक्षण परीक्षक से पूछें...',
      'ta': 'AI அறிகுறி சரிபார்ப்பாளரிடம் கேளுங்கள்...',
      'kn': 'AI ಲಕ್ಷಣ ಪರೀಕ್ಷಕರಲ್ಲಿ ಕೇಳಿ...',
    },
  };

  /// Common emergency phrases and terminology mappings
  static const Map<String, Map<String, String>> _commonEmergencyPhrases = {
    'te': {
      'VERIFIED MEDICAL RESPONSE': 'ధృవీకరించబడిన వైద్య ప్రతిస్పందన',
      'OFFLINE VERIFIED RESPONSE': 'ఆఫ్‌లైన్ ధృవీకరించబడిన ప్రతిస్పందన',
      'LOW CONFIDENCE MEDICAL MATCH': 'తక్కువ ఖచ్చితత్వ వైద్య సరిపోలిక',
      'LOW CONFIDENCE MATCH': 'తక్కువ ఖచ్చితత్వ సరిపోలిక',
      'CLINICAL CLARIFICATION REQUIRED': 'వైద్య వివరణ అవసరం',
      'TRIAGE CLARIFICATION REQUIRED': 'ట్రయేజ్ వివరణ అవసరం',
      'Overlapping Symptoms': 'ఓవర్‌లాపింగ్ లక్షణాలు',
      'Please verify symptoms manually': 'దయచేసి లక్షణాలను మాన్యువల్‌గా ధృవీకరించండి',
      'IMMEDIATE ACTIONS:': 'తక్షణ చర్యలు:',
      'WARNING:': 'హెచ్చరిక:',
      'Match:': 'సరిపోలిక:',
      '128-D Vector Match:': '128-D వెక్టర్ సరిపోలిక:',
      '128-D Vector:': '128-D వెక్టర్:',
      'Cardiac Arrest / Heart Attack Triage': 'గుండెపోటు అత్యవసర విభజన',
      'Snake Bite / Venomous Envenomation Triage': 'పాము కాటు అత్యవసర విభజన',
      'Acute Food Poisoning & Gastroenteritis Triage': 'తీవ్ర ఆహార విషబాధ & గ్యాస్ట్రోఎంటరైటిస్ విభజన',
      'Acute Stroke / Cerebrovascular Event': 'పక్షవాతం అత్యవసర విభజన',
      'Neurological & Stroke Triage': 'పక్షవాతం & న్యూరో అత్యవసర విభజన',
      'Fracture / Dislocation Triage': 'ఎముక విరుపు అత్యవసర విభజన',
      'Severe Hemorrhage / Arterial Bleeding Triage': 'తీవ్ర రక్తస్రావం అత్యవసర విభజన',
      'Thermal & Chemical Burn Triage': 'కాలిన గాయాల అత్యవసర విభజన',
      'Acute Respiratory Distress Triage': 'శ్వాసకోశ అత్యవసర విభజన',
      'Obstetric & Pregnancy Crisis Triage': 'గర్భిణీ అత్యవసర విభజన',
      'Electrical Injury Triage': 'విద్యుత్ షాక్ అత్యవసర విభజన',
      'Rural Emergency AI Assistant': 'గ్రామీణ అత్యవసర AI సహాయకుడు',
      'Affected body part': 'ప్రభావిత శరీర భాగం',
      'Incident type': 'ప్రమాద రకం',
      'Where on your body is the issue': 'మీ శరీరంలో ఎక్కడ సమస్య ఉంది',
      'What happened': 'ఏమి జరిగింది',
      'Are symptoms progressing rapidly': 'లక్షణాలు వేగంగా పెరుగుతున్నాయా',
      'Keep patient calm': 'రోగిని ప్రశాంతంగా ఉంచండి',
      'Do not move the affected limb': 'ప్రభావిత భాగాన్ని కదల్చవద్దు',
      'Call 108 / 112 emergency services': '108 / 112 అత్యవసర సేవలకు కాల్ చేయండి',
    },
    'hi': {
      'VERIFIED MEDICAL RESPONSE': 'सत्यापित चिकित्सा प्रतिक्रिया',
      'OFFLINE VERIFIED RESPONSE': 'ऑफ़लाइन सत्यापित प्रतिक्रिया',
      'CLINICAL CLARIFICATION REQUIRED': 'चिकित्सकीय स्पष्टीकरण आवश्यक',
      'IMMEDIATE ACTIONS:': 'तत्काल कार्रवाई:',
      'WARNING:': 'चेतावनी:',
      'Match:': 'मिलान:',
      'Cardiac Arrest / Heart Attack Triage': 'दिल का दौरा आपातकालीन ट्राइएज',
      'Snake Bite / Venomous Envenomation Triage': 'सांप के काटने का आपातकालीन ट्राइएज',
      'Acute Food Poisoning & Gastroenteritis Triage': 'फूड पॉइजनिंग और गैस्ट्रोएंटेराइटिस ट्राइएज',
      'Acute Stroke / Cerebrovascular Event': 'स्ट्रोक / लकवा आपातकालीन ट्राइएज',
      'Rural Emergency AI Assistant': 'ग्रामीण आपातकालीन एआई सहायक',
      'Affected body part': 'प्रभावित शरीर का अंग',
      'Incident type': 'घटना का प्रकार',
      'Where on your body is the issue': 'आपके शरीर में समस्या कहां है',
      'What happened': 'क्या हुआ था',
      'Are symptoms progressing rapidly': 'क्या लक्षण तेजी से बढ़ रहे हैं',
      'Keep patient calm': 'मरीज को शांत रखें',
      'Do not move the affected limb': 'प्रभावित अंग को न हिलाएं',
      'Call 108 / 112 emergency services': '108 / 112 आपातकालीन सेवाओं को कॉल करें',
    },
    'ta': {
      'VERIFIED MEDICAL RESPONSE': 'சரிபார்க்கப்பட்ட மருத்துவ பதில்',
      'OFFLINE VERIFIED RESPONSE': 'ஆஃப்லைன் சரிபார்க்கப்பட்ட பதில்',
      'CLINICAL CLARIFICATION REQUIRED': 'மருத்துவ விளக்கம் தேவை',
      'IMMEDIATE ACTIONS:': 'உடனடி நடவடிக்கைகள்:',
      'WARNING:': 'எச்சரிக்கை:',
      'Match:': 'பொருத்தம்:',
      'Cardiac Arrest / Heart Attack Triage': 'மாரடைப்பு அவசர வழிகாட்டல்',
      'Snake Bite / Venomous Envenomation Triage': 'பாம்புக்கடி அவசர வழிகாட்டல்',
      'Acute Food Poisoning & Gastroenteritis Triage': 'உணவு நச்சு அவசர வழிகாட்டல்',
      'Acute Stroke / Cerebrovascular Event': 'பக்கவாதம் அவசர வழிகாட்டல்',
      'Rural Emergency AI Assistant': 'கிராமப்புற அவசர AI உதவியாளர்',
    },
    'kn': {
      'VERIFIED MEDICAL RESPONSE': 'ದೃಢೀಕೃತ ವೈದ್ಯಕೀಯ ಪ್ರತಿಕ್ರಿಯೆ',
      'OFFLINE VERIFIED RESPONSE': 'ಆಫ್‌ಲೈನ್ ದೃಢೀಕೃತ ಪ್ರತಿಕ್ರಿಯೆ',
      'CLINICAL CLARIFICATION REQUIRED': 'ವೈದ್ಯಕೀಯ ಸ್ಪಷ್ಟೀಕರಣ ಅಗತ್ಯವಿದೆ',
      'IMMEDIATE ACTIONS:': 'ತಕ್ಷಣದ ಕ್ರಮಗಳು:',
      'WARNING:': 'ಎಚ್ಚರಿಕೆ:',
      'Match:': 'ಹೊಂದಾಣಿಕೆ:',
      'Cardiac Arrest / Heart Attack Triage': 'ಹೃದಯಾಘಾತ ತುರ್ತು ಮಾರ್ಗದರ್ಶನ',
      'Snake Bite / Venomous Envenomation Triage': 'ಹಾವು ಕಡಿತ ತುರ್ತು ಮಾರ್ಗದರ್ಶನ',
      'Acute Food Poisoning & Gastroenteritis Triage': 'ಆಹಾರ ವಿಷಾಹಾರ ತುರ್ತು ಮಾರ್ಗದರ್ಶನ',
      'Acute Stroke / Cerebrovascular Event': 'ಪಾರ್ಶ್ವವಾಯು ತುರ್ತು ಮಾರ್ಗದರ್ಶನ',
      'Rural Emergency AI Assistant': 'ಗ್ರಾಮೀಣ ತುರ್ತು AI ಸಹಾಯಕ',
    },
  };
}
