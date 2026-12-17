import 'package:flutter/foundation.dart';
import 'tts_service.dart';

/// Centralized Localization Controller & String Localization Provider
/// Provides full UI and content translations across English, Hindi, Telugu, Tamil, and Kannada.
class LocalizationController extends ChangeNotifier {
  static final LocalizationController instance = LocalizationController._internal();

  LocalizationController._internal();

  String _currentLanguage = 'english';

  String get currentLanguage => _currentLanguage;

  final List<String> supportedLanguages = const [
    'english',
    'hindi',
    'telugu',
    'tamil',
    'kannada',
  ];

  final Map<String, String> languageDisplayNames = const {
    'english': 'English',
    'hindi': 'Hindi',
    'telugu': 'Telugu',
    'tamil': 'Tamil',
    'kannada': 'Kannada',
  };

  /// Normalizes any language code or name to a standard 2-letter key
  String _toCleanLang(String lang) {
    final clean = lang.toLowerCase().trim();
    if (clean == 'hindi' || clean.startsWith('hi')) return 'hi';
    if (clean == 'telugu' || clean.startsWith('te')) return 'te';
    if (clean == 'tamil' || clean.startsWith('ta')) return 'ta';
    if (clean == 'kannada' || clean.startsWith('kn') || clean.startsWith('ka')) return 'kn';
    return 'en';
  }

  /// Updates the active language state, notifies all listening widgets,
  /// and synchronizes the TTS engine language.
  Future<void> setLanguage(String lang) async {
    final clean = lang.toLowerCase().trim();
    if (_currentLanguage == clean) return;

    _currentLanguage = clean;
    notifyListeners();

    try {
      await TTSService.instance.setLanguage(_currentLanguage);
    } catch (e) {
      debugPrint('Error syncing TTSService with language $_currentLanguage: $e');
    }
  }

  /// Translates standard UI keys with clean English fallback
  String tr(String key, [String? lang]) {
    final clean = (lang ?? _currentLanguage).toLowerCase().trim();
    final langDict = _uiTranslations[clean] ?? _uiTranslations['english']!;
    return langDict[key] ?? _uiTranslations['english']![key] ?? key;
  }

  /// Formats step header e.g. "STEP 1 OF 5"
  String formatStepHeader(int current, int total, [String? lang]) {
    final targetLang = _toCleanLang(lang ?? _currentLanguage);
    if (targetLang == 'hi') return 'चरण $current / $total';
    if (targetLang == 'te') return 'దశ $current / $total';
    if (targetLang == 'ta') return 'படி $current / $total';
    if (targetLang == 'kn') return 'ಹಂತ $current / $total';
    return 'STEP $current OF $total';
  }

  /// Formats speech text for reading a specific step aloud
  String formatStepSpeech(int stepNumber, String stepText, [String? lang]) {
    return 'Step $stepNumber: $stepText';
  }

  /// Retrieves the animation identifier for a specific step of a guide
  String getStepAnimationId(String guideId, int stepIndex) {
    final cleanGuide = guideId.toLowerCase().trim();
    if (cleanGuide.contains('snake')) {
      const ids = [
        'snake_bite_step_1',
        'snake_bite_step_2',
        'snake_bite_step_3',
        'snake_bite_step_4',
        'snake_bite_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'snake_bite_step_1';
    } else if (cleanGuide.contains('heart') || cleanGuide.contains('cardiac')) {
      const ids = [
        'heart_attack_step_1',
        'heart_attack_step_2',
        'heart_attack_step_3',
        'heart_attack_step_4',
        'heart_attack_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'heart_attack_step_1';
    } else if (cleanGuide.contains('cpr')) {
      const ids = [
        'cpr_step_1',
        'cpr_step_2',
        'cpr_step_3',
        'cpr_step_4',
        'cpr_step_5',
        'cpr_step_6',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'cpr_step_4';
    } else if (cleanGuide.contains('pregnancy') || cleanGuide.contains('maternal') || cleanGuide.contains('labor')) {
      const ids = [
        'pregnancy_step_1',
        'pregnancy_step_2',
        'pregnancy_step_3',
        'pregnancy_step_4',
        'pregnancy_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'pregnancy_step_1';
    } else if (cleanGuide.contains('bleeding') || cleanGuide.contains('hemorrhage') || cleanGuide.contains('wound')) {
      const ids = [
        'bleeding_step_1',
        'bleeding_step_2',
        'bleeding_step_3',
        'bleeding_step_4',
        'bleeding_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'bleeding_step_1';
    } else if (cleanGuide.contains('burn')) {
      const ids = [
        'burn_step_1',
        'burn_step_2',
        'burn_step_3',
        'burn_step_4',
        'burn_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'burn_step_1';
    } else if (cleanGuide.contains('poison')) {
      const ids = [
        'poison_step_1',
        'poison_step_2',
        'poison_step_3',
        'poison_step_4',
        'poison_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'poison_step_1';
    } else if (cleanGuide.contains('seizure') || cleanGuide.contains('stroke')) {
      const ids = [
        'seizure_step_1',
        'seizure_step_2',
        'seizure_step_3',
        'seizure_step_4',
        'seizure_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'seizure_step_1';
    } else if (cleanGuide.contains('heat')) {
      const ids = [
        'heat_step_1',
        'heat_step_2',
        'heat_step_3',
        'heat_step_4',
        'heat_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'heat_step_1';
    } else if (cleanGuide.contains('fracture')) {
      const ids = [
        'fracture_step_1',
        'fracture_step_2',
        'fracture_step_3',
        'fracture_step_4',
        'fracture_step_5',
      ];
      return stepIndex >= 0 && stepIndex < ids.length ? ids[stepIndex] : 'fracture_step_1';
    }
    return '${cleanGuide}_step_${stepIndex + 1}';
  }

  /// Retrieves the short action cue badge for a specific step
  String getStepActionCue(String guideId, int stepIndex, [String? lang]) {
    final cleanGuide = guideId.toLowerCase().trim();
    final targetLang = _toCleanLang(lang ?? _currentLanguage);

    final Map<String, List<Map<String, String>>> cues = {
      'snake_bite': [
        {'en': 'MOVE TO SAFETY', 'hi': 'सुरक्षा की ओर जाएं', 'te': 'సురక్షిత ప్రదేశానికి వెళ్ళండి', 'ta': 'பாதுகாப்பான இடத்திற்குச் செல்லுங்கள்', 'kn': 'ಸುರಕ್ಷಿತ ಸ್ಥಳಕ್ಕೆ ತೆರಳಿ'},
        {'en': 'KEEP AT COMPLETE REST', 'hi': 'पूरी तरह स्थिर रहें', 'te': 'పూర్తిగా విశ్రాంతిగా ఉండండి', 'ta': 'முழு ஓய்வில் இருங்கள்', 'kn': 'ಸಂಪೂರ್ಣ ವಿಶ್ರಾಂತಿಯಲ್ಲಿರಿ'},
        {'en': 'SPLINT & IMMOBILIZE', 'hi': 'स्प्लिंट से स्थिर करें', 'te': 'స్ప్లింట్ కట్టండి', 'ta': 'கட்டையுடன் அசைக்காமல் வைக்கவும்', 'kn': 'ಸ್ಪ್ಲಿಂಟ್‌ನೊಂದಿಗೆ ಸ್ಥಿರಗೊಳಿಸಿ'},
        {'en': 'POSITION BELOW HEART', 'hi': 'दिल के स्तर से नीचे रखें', 'te': 'గుండె కంటే కింద ఉంచండి', 'ta': 'இதயத்திற்குக் கீழே வைக்கவும்', 'kn': 'ಹೃದಯಕ್ಕಿಂತ ಕೆಳಗೆ ಇರಿಸಿ'},
        {'en': 'REMOVE CONSTRICTIONS', 'hi': 'तंग चीजें उतारें', 'te': 'బిగుతుగా ఉన్నవి తొలగించండి', 'ta': 'இறுக்கமானவற்றை அகற்றவும்', 'kn': 'ಬಿಗಿಯಾದ ವಸ್ತುಗಳನ್ನು ತೆಗೆಯಿರಿ'},
      ],
      'heart_attack': [
        {'en': 'SIT IN W-POSITION', 'hi': 'डब्ल्यू-पोजीशन में बैठें', 'te': 'డబ్ల్యూ-స్థితిలో కూర్చోండి', 'ta': 'W-நிலையில் அமருங்கள்', 'kn': 'W-ಸ್ಥಿತಿಯಲ್ಲಿ ಕುಳಿತುಕೊಳ್ಳಿ'},
        {'en': 'LOOSEN TIGHT CLOTHING', 'hi': 'तंग कपड़े ढीले करें', 'te': 'దుస్తులను సడలించండి', 'ta': 'இறுக்கமான ஆடைகளை தளர்த்தவும்', 'kn': 'ಬಟ್ಟೆಗಳನ್ನು ಸಡಿಲಗೊಳಿಸಿ'},
        {'en': 'CHECK MEDICATION / ASPIRIN', 'hi': 'दवा / एस्पिरिन जांचें', 'te': 'మందులు / ఆస్పిరిన్ పరిశీలించండి', 'ta': 'மருந்து / ஆஸ்பிரின் சரிபார்க்கவும்', 'kn': 'ಔಷಧ / ಆಸ್ಪಿರಿನ್ ಪರಿಶೀಲಿಸಿ'},
        {'en': 'MONITOR BREATH & PULSE', 'hi': 'नाड़ी और सांस की निगरानी करें', 'te': 'నాడి మరియు శ్వాసను పర్యవేక్షించండి', 'ta': 'சுவாசம் மற்றும் நாடியைக் கண்காணிக்கவும்', 'kn': 'ನಾಡಿ ಮತ್ತು ಉಸಿರಾಟವನ್ನು ಗಮನಿಸಿ'},
        {'en': 'PREPARE FOR CPR', 'hi': 'सीपीआर की तैयारी रखें', 'te': 'సిపిఆర్ సిద్ధం చేయండి', 'ta': 'சிபிஆர் செய்ய தயாராகுங்கள்', 'kn': 'ಸಿಪಿಆರ್‌ಗೆ ಸಿದ್ಧರಾಗಿ'},
      ],
      'cpr': [
        {'en': 'CHECK CONSCIOUSNESS', 'hi': 'चेतना की जांच करें', 'te': 'స్పృహను తనిಖీ చేయండి', 'ta': 'நினைவைச் சரிபார்க்கவும்', 'kn': 'ಪ್ರಜ್ಞೆಯನ್ನು ಪರಿಶೀಲಿಸಿ'},
        {'en': 'CALL 108 / 112 DISPATCH', 'hi': '108 / 112 पर तुरंत कॉल करें', 'te': '108 / 112 కి కాల్ చేయండి', 'ta': '108 / 112 ஐ அழைக்கவும்', 'kn': '108 / 112 ಗೆ ಕರೆ ಮಾಡಿ'},
        {'en': 'CENTER STERNUM PLACEMENT', 'hi': 'छाती के केंद्र में हाथ रखें', 'te': 'ఛాతీ మధ్యలో చేతులు ఉంచండి', 'ta': 'மார்பின் நடுவில் கையை வைக்கவும்', 'kn': 'ಎದೆಯ ಮಧ್ಯಭಾಗದಲ್ಲಿ ಕೈ ಇರಿಸಿ'},
        {'en': 'COMPRESS 100-120 BPM', 'hi': '100-120 गति से दबाएं', 'te': 'నిమిషానికి 100-120 సార్లు నొక్కండి', 'ta': 'நிமிடத்திற்கு 100-120 முறை அழுத்தவும்', 'kn': 'ನಿಮಿಷಕ್ಕೆ 100-120 ಬಾರಿ ಒತ್ತಿರಿ'},
        {'en': '30:2 RESCUE BREATHS', 'hi': '30 दबाव के बाद 2 सांस दें', 'te': '30 ప్రెస్ తర్వాత 2 శ్వాసలు', 'ta': '30 அழுத்தங்களுக்கு 2 சுவாசம்', 'kn': '30 ಒತ್ತಡಗಳ ನಂತರ 2 ಉಸಿರಾಟ'},
        {'en': 'RECOVERY TAKEOVER', 'hi': 'रिकवरी स्थिति व सहायता', 'te': 'రికవరీ స్థితి', 'ta': 'மீட்பு நிலை', 'kn': 'ಚೇತರಿಕೆ ಸ್ಥಿತಿ'},
      ],
      'pregnancy_emergency': [
        {'en': 'LEFT LATERAL POSITION', 'hi': 'बाईं करवट लिटाएं', 'te': 'ఎడమ వైపు పడుకోబెట్టండి', 'ta': 'இடது பக்கமாக படுக்க வைக்கவும்', 'kn': 'ಎಡಭಾಗಕ್ಕೆ ತಿರುಗಿಸಿ ಮಲಗಿಸಿ'},
        {'en': 'CLEAR AIRWAY & ELEVATE', 'hi': 'वायुमार्ग साफ रखें', 'te': 'శ్వాసనాళం క్లియర్ చేయండి', 'ta': 'சுவாசப்பாதையை சீராக்கவும்', 'kn': 'ಉಸಿರಾಟದ ಮಾರ್ಗವನ್ನು ಸುಲಭಗೊಳಿಸಿ'},
        {'en': 'MAINTAIN BODY WARMTH', 'hi': 'शरीर को गर्म रखें', 'te': 'శరీరాన్ని వెచ్చగా ఉంచండి', 'ta': 'உடலை கதகதப்பாக வைக்கவும்', 'kn': 'ದೇಹವನ್ನು ಬೆಚ್ಚಗಿರಿಸಿ'},
        {'en': 'ALERT ASHA & AMBULANCE', 'hi': 'आशा और एम्बुलेंस को बुलाएं', 'te': 'ఆశా మరియు అంబులెన్స్ పిలవండి', 'ta': 'ஆஷா மற்றும் ஆம்புலன்ஸை அழைக்கவும்', 'kn': 'ಆಶಾ ಮತ್ತು ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆಯಿರಿ'},
        {'en': 'DO NOT INTERVENE / PULL', 'hi': 'हस्तक्षेप न करें / खींचें नहीं', 'te': 'ఎటువంటి ఒత్తిడి చేయవద్దు', 'ta': 'தலையிடவோ இழுக்கவோ வேண்டாம்', 'kn': 'ಹಸ್ತಕ್ಷೇಪ ಮಾಡಬೇಡಿ'},
      ],
      'bleeding': [
        {'en': 'APPLY DIRECT PRESSURE', 'hi': 'सीधा दबाव डालें', 'te': 'గాయంపై నేరుగా నొక్కండి', 'ta': 'நேரடி அழுத்தம் கொடுக்கவும்', 'kn': 'ನೇರವಾಗಿ ಒತ್ತಡ ಹಾಕಿ'},
        {'en': 'ELEVATE ABOVE HEART', 'hi': 'दिल के स्तर से ऊपर उठाएं', 'te': 'గుండె కంటే పైకి ఎత్తండి', 'ta': 'இதயத்திற்கு மேலே உயர்த்தவும்', 'kn': 'ಹೃದಯಕ್ಕಿಂತ ಮೇಲೆತ್ತಿ'},
        {'en': 'ADD MORE CLOTH LAYERS', 'hi': 'ऊपर से और कपड़ा लगाएं', 'te': 'మరిన్ని పొరలు వేయండి', 'ta': 'மேலும் துணி அடுக்குகளைச் சேர்க்கவும்', 'kn': 'ಹೆಚ್ಚಿನ ಬಟ್ಟೆಯ ಪದರಗಳನ್ನು ಸೇರಿಸಿ'},
        {'en': 'PRESSURE BANDAGE WRAP', 'hi': 'दबाव पट्टी बांधें', 'te': 'గట్టిగా బ్యాండేజ్ కట్టండి', 'ta': 'அழுத்தக் கட்டு போடவும்', 'kn': 'ಒತ್ತಡದ ಬ್ಯಾಂಡೇಜ್ ಕಟ್ಟಿ'},
        {'en': 'PREVENT SHOCK & WARM', 'hi': 'शॉक से बचाएं व गर्म रखें', 'te': 'షాక్ నివారించండి, వెచ్చగా ఉంచండి', 'ta': 'அதிர்ச்சியைத் தடுத்து கதகதப்பாக வைக்கவும்', 'kn': 'ಶಾಕ್ ತಡೆಯಿರಿ ಮತ್ತು ಬೆಚ್ಚಗಿರಿಸಿ'},
      ],
      'burn': [
        {'en': 'COOL UNDER RUNNING WATER', 'hi': 'बहते ठंडे पानी में रखें', 'te': 'చల్లటి నీటిలో ఉంచండి', 'ta': 'குளிர்ந்த நீரில் வைக்கவும்', 'kn': 'ತಣ್ಣೀರಿನಲ್ಲಿ ತೊಳೆಯಿರಿ'},
        {'en': 'REMOVE TIGHT ITEMS', 'hi': 'तंग चीजें उतारें', 'te': 'బిగుతుగా ఉన్నవి తొలగించండి', 'ta': 'இறுக்கமானவற்றை அகற்றவும்', 'kn': 'ಬಿಗಿಯಾದ ವಸ್ತುಗಳನ್ನು ತೆಗೆಯಿರಿ'},
        {'en': 'COVER WITH CLEAN WRAP', 'hi': 'साफ कपड़े से ढकें', 'te': 'శుభ్రమైన బట్టతో కప్పండి', 'ta': 'சுத்தமான துணியால் மூடவும்', 'kn': 'ಸ್ವಚ್ಛವಾದ ಬಟ್ಟೆಯಿಂದ ಮುಚ್ಚಿ'},
        {'en': 'ELEVATE BURNED LIMB', 'hi': 'जले अंग को ऊपर उठाएं', 'te': 'కాలిన భాగాన్ని పైకి ఎత్తండి', 'ta': 'காயம் பட்ட பகுதியை உயர்த்தவும்', 'kn': 'ಸುಟ್ಟ ಭಾಗವನ್ನು ಮೇಲೆತ್ತಿ'},
        {'en': 'CALL 108 AMBULANCE', 'hi': '108 पर कॉल करें', 'te': '108 కి కాల్ చేయండి', 'ta': '108 ஐ அழைக்கவும்', 'kn': '108 ಗೆ ಕರೆ ಮಾಡಿ'},
      ],
      'poisoning': [
        {'en': 'IDENTIFY CONTAINER', 'hi': 'जहर के डिब्बे की पहचान करें', 'te': 'విషం డబ్బాను గుర్తించండి', 'ta': 'விஷத்தின் பாட்டிலை அடையாளம் காணுங்கள்', 'kn': 'ವಿಷದ ಡಬ್ಬಿಯನ್ನು ಗುರುತಿಸಿ'},
        {'en': 'DO NOT INDUCE VOMITING', 'hi': 'उल्टी न कराएं', 'te': 'వాంతి చేయించవద్దు', 'ta': 'வாந்தி எடுக்க வைக்காதீர்கள்', 'kn': 'ವಾಂತಿ ಮಾಡಿಸಬೇಡಿ'},
        {'en': 'RECOVERY POSITION', 'hi': 'रिकवरी स्थिति में लिटाएं', 'te': 'రికవరీ స్థితిలో ఉంచండి', 'ta': 'மீட்பு நிலையில் வைக்கவும்', 'kn': 'ಚೇತರಿಕೆ ಸ್ಥಿತಿಯಲ್ಲಿ ಮಲಗಿಸಿ'},
        {'en': 'FRESH AIR & VENTILATION', 'hi': 'ताजी हवा दें', 'te': 'స్వచ్ఛమైన గాలి అందించండి', 'ta': 'சுத்தமான காற்று வழங்கவும்', 'kn': 'ಸ್ವಚ್ಛವಾದ ಗಾಳಿ ನೀಡಿ'},
        {'en': 'CALL POISON CONTROL / 108', 'hi': 'पॉइजन कंट्रोल को कॉल करें', 'te': 'పాయిజన్ కంట్రోల్‌కు కాల్ చేయండి', 'ta': 'விஷக் கட்டுப்பாட்டு மையத்தை அழைக்கவும்', 'kn': 'ವಿಷ ನಿಯಂತ್ರಣ ಕೇಂದ್ರಕ್ಕೆ ಕರೆ ಮಾಡಿ'},
      ],
      'seizure': [
        {'en': 'PROTECT PATIENT HEAD', 'hi': 'सिर को चोट से बचाएं', 'te': 'తల కింద మెత్తటిది ఉంచండి', 'ta': 'தலையை மென்மையான துணியால் தாங்கவும்', 'kn': 'ತಲೆಯ ಕೆಳಗೆ ಮೃದುವಾದ ವಸ್ತು ಇರಿಸಿ'},
        {'en': 'CLEAR DANGEROUS OBJECTS', 'hi': 'खतरनाक चीजें दूर करें', 'te': 'ప్రమాదకర వస్తువులను తొలగించండి', 'ta': 'ஆபத்தான பொருட்களை அகற்றவும்', 'kn': 'ಅಪಾಯಕಾರಿ ವಸ್ತುಗಳನ್ನು ದೂರವಿಡಿ'},
        {'en': 'TURN ONTO SIDE', 'hi': 'करवट लिटाएं', 'te': 'పక్కకు తిప్పండి', 'ta': 'பக்கமாக திருப்பவும்', 'kn': 'ಪಕ್ಕಕ್ಕೆ ತಿರುಗಿಸಿ ಮಲಗಿಸಿ'},
        {'en': 'DO NOT RESTRAIN', 'hi': 'हाथ-पैर न पकड़ें', 'te': 'కట్టడి చేయవద్దు', 'ta': 'கட்டாயப்படுத்த வேண்டாம்', 'kn': 'ಬಲವಂತವಾಗಿ ಹಿಡಿಯಬೇಡಿ'},
        {'en': 'TIME SEIZURE & CALL 108', 'hi': 'समय नोट करें व 108 बुलाएं', 'te': 'సమయాన్ని గమనించండి, 108 పిలవండి', 'ta': 'நேரத்தைக் குறித்து 108 ஐ அழைக்கவும்', 'kn': 'ಸಮಯ ಗಮನಿಸಿ 108 ಕರೆ ಮಾಡಿ'},
      ],
      'heat_stroke': [
        {'en': 'MOVE TO COOL SHADE', 'hi': 'ठंडी छाया में ले जाएं', 'te': 'చల్లటి నీడకు తరలించండి', 'ta': 'குளிர்ந்த நிழலுக்கு கொண்டு செல்லுங்கள்', 'kn': 'ತಂಪಾದ ನೆರಳಿಗೆ ಕರೆದೊಯ್ಯಿರಿ'},
        {'en': 'LOOSEN CLOTHES & FAN', 'hi': 'कपड़े ढीले करें व पंखा चलाएं', 'te': 'దుస్తులను సడలించి గాలి విసరండి', 'ta': 'ஆடைகளை தளர்த்தி விசிறவும்', 'kn': 'ಬಟ್ಟೆಗಳನ್ನು ಸಡಿಲಗೊಳಿಸಿ ಬೀಸಿ'},
        {'en': 'COLD WET TOWELS', 'hi': 'गीले ठंडे तौलिए लगाएं', 'te': 'చల్లటి తడి గుడ్డలు పెట్టండి', 'ta': 'குளிர்ந்த ஈரத்துணியை வைக்கவும்', 'kn': 'ತಣ್ಣನೆಯ ಒದ್ದೆ ಬಟ್ಟೆ ಹಾಕಿ'},
        {'en': 'ELEVATE FEET SLIGHTLY', 'hi': 'पैरों को थोड़ा ऊपर उठाएं', 'te': 'కాళ్ళను కాస్త పైకి ఎత్తండి', 'ta': 'கால்களை சற்று உயர்த்தவும்', 'kn': 'ಕಾಲುಗಳನ್ನು ಸ್ವಲ್ಪ ಮೇಲೆತ್ತಿ'},
        {'en': 'SIP WATER & CALL 108', 'hi': 'घूंट-घूंट पानी दें व कॉल करें', 'te': 'కొద్దిగా నీరు తాగించి 108 పిలవండి', 'ta': 'தண்ணீர் குடிக்க கொடுத்து 108 ஐ அழைக்கவும்', 'kn': 'ಸ್ವಲ್ಪ ನೀರು ಕುಡಿಸಿ 108 ಕರೆ ಮಾಡಿ'},
      ],
      'fracture': [
        {'en': 'GENTLE DIRECT PRESSURE', 'hi': 'रक्तस्राव पर हल्का दबाव डालें', 'te': 'రక్తస్రావంపై నెమ్మదిగా నొక్కండి', 'ta': 'லேசான அழுத்தம் கொடுக்கவும்', 'kn': 'ಮೆದುವಾಗಿ ಒತ್ತಡ ಹಾಕಿ'},
        {'en': 'APPLY RIGID SPLINT', 'hi': 'कठोर स्प्लिंट लगाएं', 'te': 'గట్టి స్ప్లింట్ కట్టండి', 'ta': 'கட்டையுடன் அசைக்காமல் வைக்கவும்', 'kn': 'ಗಟ್ಟಿಯಾದ ಸ್ಪ್ಲಿಂಟ್ ಕಟ್ಟಿ'},
        {'en': 'DO NOT REALIGN BONE', 'hi': 'हड्डी को सीधा न करें', 'te': 'ఎముకను సరిచేయడానికి ప్రయత్నించవద్దు', 'ta': 'எலும்பை நேராக்க முயற்சிக்காதீர்கள்', 'kn': 'ಮೂಳೆಯನ್ನು ನೇರಗೊಳಿಸಲು ಪ್ರಯತ್ನಿಸಬೇಡಿ'},
        {'en': 'COLD PACK ON CLOTH', 'hi': 'कपड़े में लपेटकर बर्फ लगाएं', 'te': 'గుడ్డలో మంచు ఉంచి పెట్టండి', 'ta': 'துணியில் பனி வைத்து ஒத்தடம் கொடுக்கவும்', 'kn': 'ಬಟ್ಟೆಯಲ್ಲಿ ಐಸ್ ಇರಿಸಿ'},
        {'en': 'ELEVATE & CALL 108', 'hi': 'ऊपर उठाकर 108 बुलाएं', 'te': 'పైకి ఎత్తి 108 పిలవండి', 'ta': 'உயர்த்தி 108 ஐ அழைக்கவும்', 'kn': 'ಮೇಲೆತ್ತಿ 108 ಕರೆ ಮಾಡಿ'},
      ],
    };

    String matchedKey = 'snake_bite';
    if (cleanGuide.contains('heart') || cleanGuide.contains('cardiac')) matchedKey = 'heart_attack';
    if (cleanGuide.contains('cpr')) matchedKey = 'cpr';
    if (cleanGuide.contains('pregnancy') || cleanGuide.contains('maternal') || cleanGuide.contains('labor')) matchedKey = 'pregnancy_emergency';
    if (cleanGuide.contains('bleeding') || cleanGuide.contains('hemorrhage') || cleanGuide.contains('wound')) matchedKey = 'bleeding';
    if (cleanGuide.contains('burn')) matchedKey = 'burn';
    if (cleanGuide.contains('poison')) matchedKey = 'poisoning';
    if (cleanGuide.contains('seizure') || cleanGuide.contains('stroke')) matchedKey = 'seizure';
    if (cleanGuide.contains('heat')) matchedKey = 'heat_stroke';
    if (cleanGuide.contains('fracture')) matchedKey = 'fracture';

    final guideCues = cues[matchedKey];
    if (guideCues != null && stepIndex >= 0 && stepIndex < guideCues.length) {
      final cueMap = guideCues[stepIndex];
      return cueMap[targetLang] ?? cueMap['en'] ?? 'EMERGENCY ACTION';
    }

    return tr('emergency_actions');
  }

  /// Retrieves localized First Aid Guide data
  Map<String, dynamic> getGuide(String guideId, [String? lang]) {
    final clean = guideId.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    String key = clean;

    // Check alias normalization
    if (clean.contains('snake') || clean.contains('viper') || clean.contains('bite')) {
      key = 'snake_bite';
    } else if (clean.contains('heart') || clean.contains('cardiac') || clean.contains('chest')) {
      key = 'heart_attack';
    } else if (clean.contains('cpr') || clean.contains('resuscitation')) {
      key = 'cpr';
    } else if (clean.contains('pregnan') || clean.contains('labor')) {
      key = 'pregnancy_emergency';
    }

    if (!_firstAidTranslations.containsKey(key)) {
      for (final k in _firstAidTranslations.keys) {
        if (clean.contains(k) || k.contains(clean)) {
          key = k;
          break;
        }
      }
    }

    if (_firstAidTranslations.containsKey(key)) {
      final guideMap = _firstAidTranslations[key]!;
      final targetLang = _toCleanLang(lang ?? _currentLanguage);
      final localized = guideMap[targetLang] ?? guideMap['en'] ?? guideMap.values.first;
      return localized;
    }

    // Fallback to pre-seeded first aid guides
    final firstAvailable = _firstAidTranslations.values.first;
    final targetLang = _toCleanLang(lang ?? _currentLanguage);
    return firstAvailable[targetLang] ?? firstAvailable['en'] ?? firstAvailable.values.first;
  }

  // --- UI Translation Dictionaries ---
  static const Map<String, Map<String, String>> _uiTranslations = {
    'english': {
      'first_aid_detail': 'First Aid Detail',
      'guide_not_found': 'Guide not found.',
      'voice_guidance': 'Voice Guidance',
      'start_voice_guidance': 'START VOICE GUIDANCE',
      'stop_voice_guidance': 'STOP VOICE GUIDANCE',
      'critical_safety_alert': 'CRITICAL SAFETY ALERT',
      'emergency_actions': 'Emergency Actions',
      'key_treatment_steps': 'Key Treatment Steps',
      'step_slider': 'Step Slider',
      'checklist': 'Checklist',
      'read_step': 'Read Step',
      'previous': 'Previous',
      'next_step': 'Next Step',
      'all_steps_done': 'All Steps Done',
      'all_steps_reviewed': 'All emergency steps reviewed. Keep patient monitored!',
      'dos': 'DO\'S',
      'donts': 'DON\'TS',
      'search_hint': 'Search offline first aid (e.g. snake, CPR)...',
      'no_guides_found': 'No matching offline guides found.',
      'verified_medical_response': 'VERIFIED MEDICAL RESPONSE',
      'immediate_actions': 'IMMEDIATE ACTIONS:',
      'launch_voice_guidance': 'LAUNCH DETAILED VOICE GUIDANCE',
    },
    'hindi': {
      'first_aid_detail': 'प्राथमिक उपचार विवरण',
      'guide_not_found': 'गाइड नहीं मिला।',
      'voice_guidance': 'वॉयस मार्गदर्शन',
      'start_voice_guidance': 'वॉयस मार्गदर्शन शुरू करें',
      'stop_voice_guidance': 'वॉयस मार्गदर्शन बंद करें',
      'critical_safety_alert': 'महत्वपूर्ण सुरक्षा चेतावनी',
      'emergency_actions': 'आपातकालीन कदम',
      'key_treatment_steps': 'मुख्य उपचार चरण',
      'step_slider': 'स्टेप स्लाइडर',
      'checklist': 'चेकलिस्ट',
      'read_step': 'चरण सुनें',
      'previous': 'पिछला',
      'next_step': 'अगला चरण',
      'all_steps_done': 'सभी चरण पूर्ण',
      'all_steps_reviewed': 'सभी आपातकालीन चरणों की समीक्षा की गई। मरीज की निगरानी जारी रखें!',
      'dos': 'क्या करें',
      'donts': 'क्या न करें',
      'search_hint': 'प्राथमिक चिकित्सा खोजें (जैसे सांप, सीपीआर)...',
      'no_guides_found': 'कोई संबंधित गाइड नहीं मिला।',
      'verified_medical_response': 'सत्यापित चिकित्सा प्रतिक्रिया',
      'immediate_actions': 'तत्काल कार्रवाई:',
      'launch_voice_guidance': 'विस्तृत वॉयस मार्गदर्शन शुरू करें',
    },
    'telugu': {
      'first_aid_detail': 'ప్రథమ చికిత్స వివరాలు',
      'guide_not_found': 'గైడ్ కనుగొనబడలేదు.',
      'voice_guidance': 'వాయిస్ మార్గదర్శకత్వం',
      'start_voice_guidance': 'వాయిస్ మార్గదర్శకత్వం ప్రారంభించండి',
      'stop_voice_guidance': 'వాయిస్ మార్గదర్శకత్వం ఆపండి',
      'critical_safety_alert': 'కీలక భద్రతా హెచ్చరిక',
      'emergency_actions': 'అత్యవసర చర్యలు',
      'key_treatment_steps': 'ముఖ్య చికిత్స దశలు',
      'step_slider': 'దశల స్లైడర్',
      'checklist': 'చెక్ లిస్ట్',
      'read_step': 'దశను వినండి',
      'previous': 'మునుపటి',
      'next_step': 'తదుపరి దశ',
      'all_steps_done': 'అన్ని దశలు పూర్తయ్యాయి',
      'all_steps_reviewed': 'అన్ని అత్యవసర దశలు సమీక్షించబడ్డాయి. రోగిని గమనిస్తూ ఉండండి!',
      'dos': 'చేయవలసినవి',
      'donts': 'చేయకూడనివి',
      'search_hint': 'ప్రథమ చికిత్స శోధించండి (ఉదా. పాము, సిపిఆర్)...',
      'no_guides_found': 'సంబంధిత గైడ్లు కనుగొనబడలేదు.',
      'verified_medical_response': 'ధృవీకరించబడిన వైద్య ప్రతిస్పందన',
      'immediate_actions': 'తక్షణ చర్యలు:',
      'launch_voice_guidance': 'వివరణాత్మక వాయిస్ ప్రారంభించండి',
    },
    'tamil': {
      'first_aid_detail': 'முதலுதவி விவரங்கள்',
      'guide_not_found': 'வழிகாட்டி கிடைக்கவில்லை.',
      'voice_guidance': 'குரல் வழிகாட்டல்',
      'start_voice_guidance': 'குரல் வழிகாட்டலைத் தொடங்கு',
      'stop_voice_guidance': 'குரல் வழிகாட்டலை நிறுத்து',
      'critical_safety_alert': 'முக்கிய பாதுகாப்பு எச்சரிக்கை',
      'emergency_actions': 'அவசர நடவடிக்கைகள்',
      'key_treatment_steps': 'முக்கிய சிகிச்சை படிகள்',
      'step_slider': 'படி ஸ்லைடர்',
      'checklist': 'சரிபார்ப்பு பட்டியல்',
      'read_step': 'படியைக் கேள்',
      'previous': 'முந்தையது',
      'next_step': 'அடுத்த படி',
      'all_steps_done': 'அனைத்து படிகளும் முடிந்தது',
      'all_steps_reviewed': 'அனைத்து அவசர படிகளும் மதிப்பாய்வு செய்யப்பட்டன. நோயாளியைக் கண்காணிக்கவும்!',
      'dos': 'செய்ய வேண்டியவை',
      'donts': 'செய்யக்கூடாதவை',
      'search_hint': 'முதலுதவி தேடுங்கள் (எ.கா. பாம்பு, CPR)...',
      'no_guides_found': 'பொருத்தமான வழிகாட்டிகள் கிடைக்கவில்லை.',
      'verified_medical_response': 'சரிபார்க்கப்பட்ட மருத்துவ பதில்',
      'immediate_actions': 'உடனடி நடவடிக்கைகள்:',
      'launch_voice_guidance': 'விரிவான குரல் வழிகாட்டலைத் தொடங்கு',
    },
    'kannada': {
      'first_aid_detail': 'ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ ವಿವರಗಳು',
      'guide_not_found': 'ಮಾರ್ಗದರ್ಶಿ ಕಂಡುಬಂದಿಲ್ಲ.',
      'voice_guidance': 'ಧ್ವನಿ ಮಾರ್ಗದರ್ಶನ',
      'start_voice_guidance': 'ಧ್ವನಿ ಮಾರ್ಗದರ್ಶನ ಪ್ರಾರಂಭಿಸಿ',
      'stop_voice_guidance': 'ಧ್ವನಿ ಮಾರ್ಗದರ್ಶನ ನಿಲ್ಲಿಸಿ',
      'critical_safety_alert': 'ನಿರ್ಣಾಯಕ ಸುರಕ್ಷತಾ ಎಚ್ಚರಿಕೆ',
      'emergency_actions': 'ತುರ್ತು ಕ್ರಮಗಳು',
      'key_treatment_steps': 'ಪ್ರಮುಖ ಚಿಕಿತ್ಸಾ ಹಂತಗಳು',
      'step_slider': 'ಹಂತದ ಸ್ಲೈಡರ್',
      'checklist': 'ಪರಿಶೀಲನಾ ಪಟ್ಟಿ',
      'read_step': 'ಹಂತವನ್ನು ಕೇಳಿ',
      'previous': 'ಹಿಂದಿನದು',
      'next_step': 'ಮುಂದಿನ ಹಂತ',
      'all_steps_done': 'ಎಲ್ಲಾ ಹಂತಗಳು ಪೂರ್ಣಗೊಂಡಿವೆ',
      'all_steps_reviewed': 'ಎಲ್ಲಾ ತುರ್ತು ಹಂತಗಳನ್ನು ಪರಿಶೀಲಿಸಲಾಗಿದೆ. ರೋಗಿಯನ್ನು ಗಮನಿಸುತ್ತಿರಿ!',
      'dos': 'ಮಾಡಬೇಕಾದವುಗಳು',
      'donts': 'ಮಾಡಬಾರದವುಗಳು',
      'search_hint': 'ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ ಹುಡುಕಿ (ಉದಾ. ಹಾವು, CPR)...',
      'no_guides_found': 'ಯಾವುದೇ ಮಾರ್ಗದರ್ಶಿಗಳು ಕಂಡುಬಂದಿಲ್ಲ.',
      'verified_medical_response': 'ದೃಢೀಕರಿಸಿದ ವೈದ್ಯಕೀಯ ಪ್ರತಿಕ್ರಿಯೆ',
      'immediate_actions': 'ತಕ್ಷಣದ ಕ್ರಮಗಳು:',
      'launch_voice_guidance': 'ವಿವರವಾದ ಧ್ವನಿ ಮಾರ್ಗದರ್ಶನ ಪ್ರಾರಂಭಿಸಿ',
    },
  };

  // --- Complete Content Translations for First Aid Topics ---
  static const Map<String, Map<String, Map<String, dynamic>>> _firstAidTranslations = {
    'snake_bite': {
      'en': {
        'category': 'Snake Bite',
        'title': 'Emergency First Aid for Snake Bite',
        'warningText': 'MEDICAL WARNING: Snake venom can cause muscle failure, internal bleeding, and tissue necrosis. Seek emergency transport immediately. Do not wait for symptoms to appear.',
        'voiceGuidanceText': 'Keep the patient calm and completely still. Immobilize the bitten limb below the level of the heart. Remove rings or tight clothing. Do not cut the wound or try to suck out the venom. Seek immediate medical help.',
        'steps': [
          'Move the patient away from the snake to safety.',
          'Keep the patient strictly at rest. Movement spreads venom faster.',
          'Immobilize the bitten limb using a splint or bandage.',
          'Position the bite level at or below the heart.',
          'Remove jewelry, shoes, or tight clothing around the bite area before swelling begins.'
        ],
        'dos': [
          'Keep the patient calm and reassured.',
          'Remember the snake\'s appearance (color, pattern) if safe.',
          'Note the exact time of the bite.'
        ],
        'donts': [
          'Do NOT apply a tight tourniquet; it can cause tissue death.',
          'Do NOT cut the wound or try to suck venom out.',
          'Do NOT apply ice, electricity, or chemicals to the bite.',
          'Do NOT give the patient caffeine or alcohol.'
        ]
      },
      'hi': {
        'category': 'सांप का काटना',
        'title': 'सांप काटने पर आपातकालीन प्राथमिक उपचार',
        'warningText': 'चिकित्सा चेतावनी: सांप का जहर मांसपेशियों की विफलता, आंतरिक रक्तस्राव और ऊतक क्षति का कारण बन सकता है। तुरंत आपातकालीन एम्बुलेंस बुलाएं। लक्षणों की प्रतीक्षा न करें।',
        'voiceGuidanceText': 'सांप काटने की आपातकालीन स्थिति। शांत रहें। काटे गए अंग को दिल के स्तर से नीचे स्थिर रखें। घाव को न काटें और न ही जहर चूसें। तुरंत मदद लें।',
        'steps': [
          'मरीज को सांप से दूर सुरक्षित स्थान पर ले जाएं।',
          'मरीज को पूरी तरह शांत और स्थिर रखें। हिलने-डुलने से जहर तेजी से फैलता है।',
          'काटे गए अंग को पट्टी या स्प्लिंट का उपयोग करके स्थिर करें।',
          'काटे गए हिस्से को दिल के स्तर से नीचे या उसके बराबर रखें।',
          'सूजन शुरू होने से पहले काटे गए स्थान के आसपास के आभूषण, जूते या तंग कपड़े उतार दें।'
        ],
        'dos': [
          'मरीज को शांत और आश्वस्त रखें।',
          'सुरक्षित होने पर सांप का रंग और रूप याद रखें।',
          'काटने का सही समय नोट करें।'
        ],
        'donts': [
          'कसकर टूर्निकेट न बांधें; इससे ऊतक नष्ट हो सकते हैं।',
          'घाव को न काटें और न ही जहर चूसने की कोशिश करें।',
          'काटे पर बर्फ, बिजली या रसायन न लगाएं।',
          'मरीज को कैफीन या शराब न दें।'
        ]
      },
      'te': {
        'category': 'పాము కాటు',
        'title': 'పాము కాటు అత్యవసర ప్రథమ చికిత్స',
        'warningText': 'వైద్య హెచ్చరిక: పాము విషం కండరాల వైఫల్యం, అంతర్గత రక్తస్రావం మరియు కణజాల నష్టాన్ని కలిగిస్తుంది. వెంటనే అత్యవసర రవాణాను పొందండి. లక్షణాల కోసం వేచి ఉండకండి.',
        'voiceGuidanceText': 'పాము కాటు అత్యవసర పరిస్థితి. ప్రశాంతంగా ఉండండి. కాటు వేసిన భాగాన్ని గుండె కంటే తక్కువ ఎత్తులో కదలకుండా ఉంచండి. గాయాన్ని కోయవద్దు, విషాన్ని పీల్చవద్దు. వెంటనే సహాయం కోరండి.',
        'steps': [
          'రోగిని పాము నుండి దూరంగా సురక్షిత ప్రాంతానికి తరలించండి.',
          'రోగిని పూర్తిగా విశ్రాంతిగా ఉంచండి. కదలడం వల్ల విషం వేగంగా వ్యాపిస్తుంది.',
          'కాటు వేసిన అవయవాన్ని కదలకుండా కట్టు లేదా స్ప్లింట్ సహాయంతో స్థిరీకరించండి.',
          'కాటు వేసిన భాగాన్ని గుండె స్థాయి కంటే సమానంగా లేదా కింద ఉండేలా ఉంచండి.',
          'వాపు ప్రారంభం కావడానికి ముందే కాటు ప్రాంతం చుట్టూ ఉన్న నగలు, బూట్లు లేదా బిగుతు దుస్తులను తొలగించండి.'
        ],
        'dos': [
          'రోగిని ప్రశాంతంగా మరియు ధైర్యంగా ఉంచండి.',
          'సురక్షితమైతే పాము రంగు మరియు రూపాన్ని గుర్తుంచుకోండి.',
          'కాటు వేసిన ఖచ్చితమైన సమయాన్ని గమనించండి.'
        ],
        'donts': [
          'గట్టిగా టోర్నికేట్ కట్టవద్దు; ఇది కణజాలం చనిపోవడానికి కారణమవుతుంది.',
          'గాయాన్ని కోయవద్దు మరియు విషాన్ని పీల్చడానికి ప్రయత్నించవద్దు.',
          'కాటుపై మంచు, విద్యుత్ లేదా రసాయనాలను ప్రయోగించవద్దు.',
          'రోగికి కాఫీ, టీ లేదా ఆల్కహాల్ ఇవ్వవద్దు.'
        ]
      },
      'ta': {
        'category': 'பாம்பு கடி',
        'title': 'பாம்பு கடிக்கான அவசர முதலுதவி',
        'warningText': 'மருத்துவ எச்சரிக்கை: பாம்பு விஷம் தசை செயலிழப்பு, உட்புற ரத்தப்போக்கு மற்றும் திசு சேதத்தை ஏற்படுத்தும். உடனடியாக அவசர ஊர்தியை அழைக்கவும். அறிகுறிகளுக்காக காத்திருக்க வேண்டாம்.',
        'voiceGuidanceText': 'பாம்பு கடி அவசரநிலை. அமைதியாக இருங்கள். கடித்த பகுதியை இதய அளவிற்கு கீழே அசைக்காமல் வைக்கவும். காயத்தை அறுக்கவோ, விஷத்தை உறிஞ்சவோ வேண்டாம். உடனடியாக உதவி பெறவும்.',
        'steps': [
          'நோயாளியை பாம்பிலிருந்து விலக்கி பாதுகாப்பான இடத்திற்கு கொண்டு செல்லுங்கள்.',
          'நோயாளியை முழுமையாக ஓய்வில் வைத்திருங்கள். அசைவு விஷத்தை வேகமாக பரப்பும்.',
          'கடித்த மூட்டை அசைக்காமல் வைக்க பட்டை அல்லது துணியைப் பயன்படுத்துங்கள்.',
          'கடித்த இடத்தை இதயத்தின் அளவிற்கு சமமாகவோ அல்லது கீழேயோ வைக்கவும்.',
          'வீக்கம் தொடங்குவதற்கு முன் கடித்த பகுதியைச் சுற்றியுள்ள நகைகள், காலணிகள் அல்லது இறுக்கமான ஆடைகளை அகற்றவும்.'
        ],
        'dos': [
          'நோயாளியை அமைதியாகவும் நம்பிக்கையுடனும் வைத்திருங்கள்.',
          'பாதுகாப்பாக இருந்தால் பாம்பின் நிறம் மற்றும் தோற்றத்தை நினைவில் கொள்ளுங்கள்.',
          'கடிபட்ட சரியான நேரத்தைக் குறித்துக் கொள்ளுங்கள்.'
        ],
        'donts': [
          'இறுக்கமான டூர்னிக்கெட் கட்ட வேண்டாம்; இது திசுக்களை அழிக்கும்.',
          'காயத்தை வெட்டவோ அல்லது விஷத்தை உறிஞ்சவோ முயற்சிக்காதீர்கள்.',
          'கடிபட்ட இடத்தில் பனி, மின்சாரம் அல்லது ரசாயனங்களை வைக்க வேண்டாம்.',
          'நோயாளிக்கு காஃபின் அல்லது ஆல்கஹால் கொடுக்க வேண்டாம்.'
        ]
      },
      'kn': {
        'category': 'ಹಾವು ಕಡಿತ',
        'title': 'ಹಾವು ಕಡಿತದ ತುರ್ತು ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ',
        'warningText': 'ವೈದ್ಯಕೀಯ ಎಚ್ಚರಿಕೆ: ಹಾವಿನ ವಿಷವು ಸ್ನಾಯು ವೈಫಲ್ಯ, ಆಂತರಿಕ ರಕ್ತಸ್ರಾವ ಮತ್ತು ಅಂಗಾಂಶ ಹಾನಿಯನ್ನು ಉಂಟುಮಾಡಬಹುದು. ತಕ್ಷಣ ತುರ್ತು ಆಸ್ಪತ್ರೆಗೆ ಸಾಗಿಸಿ. ರೋಗಲಕ್ಷಣಗಳಿಗಾಗಿ ಕಾಯಬೇಡಿ.',
        'voiceGuidanceText': 'ಹಾವಿನ ಕಡಿತದ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ಶಾಂತರಾಗಿರಿ. ಕಚ್ಚಿದ ಭಾಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಕೆಳಗೆ ಇರಿಸಿ, ಕದಲದಂತೆ ನೋಡಿಕೊಳ್ಳಿ. ಗಾಯವನ್ನು ಕತ್ತರಿಸಬೇಡಿ ಅಥವಾ ವಿಷವನ್ನು ಹೀರಬೇಡಿ. ತಕ್ಷಣ ಸಹಾಯ ಪಡೆಯಿರಿ.',
        'steps': [
          'ರೋಗಿಯನ್ನು ಹಾವಿನಿಂದ ದೂರವಿರುವ ಸುರಕ್ಷಿತ ಸ್ಥಳಕ್ಕೆ ಕರೆದೊಯ್ಯಿರಿ.',
          'ರೋಗಿಯನ್ನು ಸಂಪೂರ್ಣವಾಗಿ ವಿಶ್ರಾಂತಿಯಲ್ಲಿರಿಸಿ. ಚಲನೆಯು ವಿಷವನ್ನು ವೇಗವಾಗಿ ಹರಡುತ್ತದೆ.',
          'ಕಚ್ಚಿದ ಅಂಗವನ್ನು ಬ್ಯಾಂಡೇಜ್ ಬಳಸಿ ಕದಲದಂತೆ ಸ್ಥಿರವಾಗಿರಿಸಿ.',
          'ಕಚ್ಚಿದ ಭಾಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಕೆಳಗೆ ಅಥವಾ ಸಮತಲದಲ್ಲಿ ಇರಿಸಿ.',
          'ಊತ ಪ್ರಾರಂಭವಾಗುವ ಮೊದಲು ಕಚ್ಚಿದ ಪ್ರದೇಶದ ಸುತ್ತಲಿನ ಆಭರಣಗಳು, ಬೂಟುಗಳು ಅಥವಾ ಬಿಗಿಯಾದ ಬಟ್ಟೆಗಳನ್ನು ತೆಗೆದುಹಾಕಿ.'
        ],
        'dos': [
          'ರೋಗಿಯನ್ನು ಶಾಂತವಾಗಿ ಮತ್ತು ಧೈರ್ಯದಿಂದ ಇರಿಸಿ.',
          'ಸುರಕ್ಷಿತವಾಗಿದ್ದರೆ ಹಾವಿನ ಬಣ್ಣ ಮತ್ತು ಮಾದರಿಯನ್ನು ನೆನಪಿನಲ್ಲಿಡಿ.',
          'ಕಡಿತದ ನಿಖರವಾದ ಸಮಯವನ್ನು ಗಮನಿಸಿ.'
        ],
        'donts': [
          'ಬಿಗಿಯಾದ ಟೂರ್ನಿಕೆಟ್ ಕಟ್ಟಬೇಡಿ; ಇದು ಅಂಗಾಂಶ ನಾಶಕ್ಕೆ ಕಾರಣವಾಗಬಹುದು.',
          'ಗಾಯವನ್ನು ಕತ್ತರಿಸಬೇಡಿ ಅಥವಾ ವಿಷವನ್ನು ಹೀರುವ ಪ್ರಯತ್ನ ಮಾಡಬೇಡಿ.',
          'ಕಡಿತದ ಮೇಲೆ ಮಂಜುಗಡ್ಡೆ ಅಥವಾ ರಾಸಾಯನಿಕಗಳನ್ನು ಹಾಕಬೇಡಿ.',
          'ರೋಗಿಗೆ ಕೆಫೀನ್ ಅಥವಾ ಆಲ್ಕೋಹಾಲ್ ನೀಡಬೇಡಿ.'
        ]
      }
    },
    'heart_attack': {
      'en': {
        'category': 'Heart Attack',
        'title': 'Emergency First Aid for Heart Attack',
        'warningText': 'MEDICAL WARNING: Heart attack is a major emergency. Action must be taken during the golden hour. Request an ambulance immediately.',
        'voiceGuidanceText': 'Have the patient sit down and rest. If conscious, help them take an aspirin if prescribed and not allergic. Loosen tight clothing. Call an ambulance immediately. If they become unconscious and stop breathing, start CPR.',
        'steps': [
          'Help the patient sit down on the floor in a comfortable position, leaning back.',
          'Loosen tight shirts, belts, or necklaces.',
          'Ask if they have emergency medication (like Nitroglycerin). Assist them in taking it.',
          'If allowed and not allergic, give them 325mg of Aspirin to chew slowly.',
          'Monitor breathing. Prepare to perform CPR if they stop breathing.'
        ],
        'dos': [
          'Keep them warm and calm.',
          'Stay with them until the ambulance arrives.',
          'Be ready to perform chest compressions.'
        ],
        'donts': [
          'Do NOT let the patient walk or drive themselves to the hospital.',
          'Do NOT ignore chest pressure or tightness, assuming it is indigestion.',
          'Do NOT give them water or food if they are gasping.'
        ]
      },
      'hi': {
        'category': 'दिल का दौरा',
        'title': 'दिल के दौरे के लिए आपातकालीन प्राथमिक उपचार',
        'warningText': 'चिकित्सा चेतावनी: दिल का दौरा एक बड़ी आपात स्थिति है। पहले गोल्डन आवर में तुरंत कार्रवाई आवश्यक है। तुरंत एम्बुलेंस बुलाएं।',
        'voiceGuidanceText': 'दिल के दौरे के लक्षण। मरीज को आराम से बैठने में मदद करें। तंग कपड़े ढीले करें। एम्बुलेंस बुलाएं। यदि कोई प्रतिक्रिया न हो, तो सीपीआर शुरू करें।',
        'steps': [
          'मरीज को फर्श पर आरामदायक स्थिति में पीछे झुककर बैठने में मदद करें।',
          'तंग शर्ट, बेल्ट या गले के हार को ढीला करें।',
          'पूछें कि क्या उनके पास आपातकालीन दवा (जैसे नाइट्रोग्लिसरीन) है। इसे लेने में उनकी मदद करें।',
          'यदि अनुमति हो और एलर्जी न हो, तो उन्हें धीरे-धीरे चबाने के लिए 325 मिलीग्राम एस्पिरिन दें।',
          'सांस की निगरानी करें। यदि सांस रुक जाए तो सीपीआर देने के लिए तैयार रहें।'
        ],
        'dos': [
          'उन्हें गर्म और शांत रखें।',
          'एम्बुलेंस आने तक उनके साथ रहें।',
          'छाती दबाने के लिए तैयार रहें।'
        ],
        'donts': [
          'मरीज को खुद चलकर या गाड़ी चलाकर अस्पताल न जाने दें।',
          'सीने के दबाव को अपच समझकर अनदेखा न करें।',
          'यदि वे हांफ रहे हैं तो उन्हें पानी या भोजन न दें।'
        ]
      },
      'te': {
        'category': 'గుండెపోటు',
        'title': 'గుండెపోటు అత్యవసర ప్రథమ చికిత్స',
        'warningText': 'వైద్య హెచ్చరిక: గుండెపోటు ఒక తీవ్రమైన అత్యవసర పరిస్థితి. గోల్డెన్ అవర్‌లో తక్షణమే చర్య తీసుకోవాలి. వెంటనే అంబులెన్స్‌ను పిలవండి.',
        'voiceGuidanceText': 'గుండెపోటు లక్షణాలు. రోగిని సౌకర్యవంతంగా కూర్చోబెట్టండి. బిగుతుగా ఉన్న దుస్తులను సడలించండి. అంబులెన్స్ పిలవండి. స్పందన లేకుంటే, సి పి ఆర్ ప్రారంభించండి.',
        'steps': [
          'రోగిని నేలపై సౌకర్యవంతంగా వెనుకకు ఆనుకుని కూర్చోబెట్టండి.',
          'బిగుతుగా ఉన్న చొక్కా, బెల్ట్ లేదా గొలుసులను వదులు చేయండి.',
          'వారి వద్ద అత్యవసర మందులు (నైట్రోగ్లిజరిన్ వంటివి) ఉన్నాయో అడగండి. వాటిని వేసుకోవడానికి సహాయపడండి.',
          'అలర్జీ లేకపోతే మరియు అనుమతిస్తే, 325 మి.గ్రా ఆస్పిరిన్ నమలడానికి ఇవ్వండి.',
          'శ్వాసను గమనించండి. శ్వాస ఆగిపోతే సిపిఆర్ చేయడానికి సిద్ధంగా ఉండండి.'
        ],
        'dos': [
          'వారిని వెచ్చగా మరియు ప్రశాంతంగా ఉంచండి.',
          'అంబులెన్స్ వచ్చే వరకు వారి తోనే ఉండండి.',
          'ఛాతీ ఒత్తిడి (కంప్రెషన్స్) చేయడానికి సిద్ధంగా ఉండండి.'
        ],
        'donts': [
          'రోగిని నడవనివ్వవద్దు లేదా స్వయంగా డ్రైవ్ చేయనివ్వవద్దు.',
          'ఛాతీలో ఒత్తిడిని అజీర్ణం అనుకుని నిర్లక్ష్యం చేయవద్దు.',
          'ఆయాసపడుతుంటే నీరు లేదా ఆహారం ఇవ్వవద్దు.'
        ]
      },
      'ta': {
        'category': 'மாரடைப்பு',
        'title': 'மாரடைப்புக்கான அவசர முதலுதவி',
        'warningText': 'மருத்துவ எச்சரிக்கை: மாரடைப்பு ஒரு அவசர சிகிச்சை நிலை. பொன்னான நேரத்திற்குள் உடனடி நடவடிக்கை எடுக்க வேண்டும். ஆம்புலன்ஸை உடனடியாக அழைக்கவும்.',
        'voiceGuidanceText': 'மாரடைப்பு அறிகுறிகள். நோயாளி வசதியாக அமர உதவுங்கள். இறுக்கமான ஆடைகளை தளர்த்தவும். ஆம்புலன்ஸை அழைக்கவும். பதில் இல்லை என்றால், சிபிஆர் தொடங்கவும்.',
        'steps': [
          'நோயாளியை தரையில் வசதியான நிலையில் பின்னால் சாய்ந்து அமர உதவுங்கள்.',
          'இறுக்கமான சட்டை, பெல்ட் அல்லது மாலைகளை தளர்த்தவும்.',
          'அவர்களிடம் அவசர மருந்து (நைட்ரோகிளிசரின் போன்றவை) உள்ளதா எனக் கேட்டு உட்கொள்ள உதவுங்கள்.',
          'ஒவ்வாமை இல்லை என்றால் 325 மிகி ஆஸ்பிரின் மாத்திரையை மெதுவாக மெல்லக் கொடுங்கள்.',
          'சுவாசத்தை கண்காணிக்கவும். சுவாசம் நின்றால் சிபிஆர் செய்ய தயாராக இருங்கள்.'
        ],
        'dos': [
          'அவர்களை கதகதப்பாகவும் அமைதியாகவும் வைத்திருங்கள்.',
          'ஆம்புலன்ஸ் வரும் வரை அவர்களுடனே இருங்கள்.',
          'மார்பு அழுத்தங்களை செய்ய தயாராக இருங்கள்.'
        ],
        'donts': [
          'நோயாளியை நடக்கவோ சுயமாக வாகனம் ஓட்டவோ அனுமதிக்காதீர்கள்.',
          'நெஞ்சு அழுத்தத்தை அஜீரணம் என நினைத்து அலட்சியப்படுத்தாதீர்கள்.',
          'மூச்சுத்திணறல் இருக்கும்போது தண்ணீர் அல்லது உணவு கொடுக்காதீர்கள்.'
        ]
      },
      'kn': {
        'category': 'ಹೃದಯಾಘಾತ',
        'title': 'ಹೃದಯಾಘಾತದ ತುರ್ತು ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ',
        'warningText': 'ವೈದ್ಯಕೀಯ ಎಚ್ಚರಿಕೆ: ಹೃದಯಾಘಾತವು ಗಂಭೀರ ತುರ್ತು ಪರಿಸ್ಥಿತಿಯಾಗಿದೆ. ಗೋಲ್ಡನ್ ಅವರ್‌ನಲ್ಲಿ ತಕ್ಷಣ ಕ್ರಮ ಕೈಗೊಳ್ಳಬೇಕು. ತಕ್ಷಣ ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆಯಿರಿ.',
        'voiceGuidanceText': 'ಹೃದಯಾಘಾತದ ಲಕ್ಷಣಗಳು. ರೋಗಿಗೆ ಆರಾಮವಾಗಿ ಕುಳಿತುಕೊಳ್ಳಲು ಸಹಾಯ ಮಾಡಿ. ಬಿಗಿಯಾದ ಬಟ್ಟೆಗಳನ್ನು ಸಡಿಲಗೊಳಿಸಿ. ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆ ಮಾಡಿ. ಪ್ರತಿಕ್ರಿಯಿಸದಿದ್ದರೆ, ಸಿಪಿಆರ್ ಪ್ರಾರಂಭಿಸಿ.',
        'steps': [
          'ರೋಗಿಗೆ ನೆಲದ ಮೇಲೆ ಆರಾಮದಾಯಕವಾಗಿ ಹಿಂದಕ್ಕೆ ಒರಗಿ ಕುಳಿತುಕೊಳ್ಳಲು ಸಹಾಯ ಮಾಡಿ.',
          'ಬಿಗಿಯಾದ ಶರ್ಟ್, ಬೆಲ್ಟ್ ಅಥವಾ ಸರಗಳನ್ನು ಸಡಿಲಗೊಳಿಸಿ.',
          'ಅವರ ಬಳಿ ತುರ್ತು ಔಷಧಿ (ನೈಟ್ರೋಗ್ಲಿಸರಿನ್ ನಂತಹ) ಇದೆಯೇ ಎಂದು ಕೇಳಿ, ಅದನ್ನು ತೆಗೆದುಕೊಳ್ಳಲು ಸಹಾಯ ಮಾಡಿ.',
          'ಅಲರ್ಜಿ ಇಲ್ಲದಿದ್ದರೆ 325mg ಆಸ್ಪಿರಿನ್ ಅನ್ನು ನಿಧಾನವಾಗಿ ಅಗಿಯಲು ಕೊಡಿ.',
          'ಉಸಿರಾಟವನ್ನು ಗಮನಿಸಿ. ಉಸಿರಾಟ ನಿಂತರೆ ಸಿಪಿಆರ್ ಮಾಡಲು ಸಿದ್ಧರಾಗಿರಿ.'
        ],
        'dos': [
          'ಅವರನ್ನು ಬೆಚ್ಚಗೆ ಮತ್ತು ಶಾಂತವಾಗಿರಿಸಿ.',
          'ಆಂಬ್ಯುಲೆನ್ಸ್ ಬರುವವರೆಗೆ ಅವರ ಜೊತೆಯಲ್ಲೇ ಇರಿ.',
          'ಎದೆಯ ಸಂಕೋಚನ ಮಾಡಲು ಸಿದ್ಧರಾಗಿರಿ.'
        ],
        'donts': [
          'ರೋಗಿಯನ್ನು ನಡೆಯಲು ಅಥವಾ ಸ್ವತಃ ವಾಹನ ಚಲಾಯಿಸಲು ಬಿಡಬೇಡಿ.',
          'ಎದೆಯ ಒತ್ತಡವನ್ನು ಅಜೀರ್ಣವೆಂದು ನಿರ್ಲಕ್ಷಿಸಬೇಡಿ.',
          'ಉಸಿರಾಟ ಕಷ್ಟವಾಗಿದ್ದರೆ ನೀರು ಅಥವಾ ಆಹಾರವನ್ನು ನೀಡಬೇಡಿ.'
        ]
      }
    },
    'cpr': {
      'en': {
        'category': 'CPR',
        'title': 'Cardiopulmonary Resuscitation (CPR) Guide',
        'warningText': 'MEDICAL WARNING: CPR should be performed immediately if the patient is unresponsive and has stopped breathing. It maintains oxygen flow to the brain.',
        'voiceGuidanceText': 'Place your hands in the center of the patient\'s chest. Push hard and fast at a rate of 100 to 120 compressions per minute. Compress the chest at least two inches deep. Allow the chest to fully rise between compressions. Open the airway and give two rescue breaths after every 30 compressions.',
        'steps': [
          'Confirm the person is unresponsive and not breathing.',
          'Place the heel of one hand in the center of their chest, lock your other hand on top.',
          'Push hard and fast: 2 inches deep, 100-120 compressions per minute.',
          'Give 2 rescue breaths (tilt head back, pinch nose, blow into mouth) after every 30 compressions.',
          'Continue cycle of 30 compressions and 2 breaths until help arrives or the person responds.'
        ],
        'dos': [
          'Push to the beat of the song Stayin\' Alive.',
          'Ensure the surface beneath the patient is flat and hard.',
          'Take turns with another volunteer if you get tired.'
        ],
        'donts': [
          'Do NOT press on the lower ribs or stomach.',
          'Do NOT stop chest compressions for more than 10 seconds.',
          'Do NOT perform rescue breaths if you are not trained; do hands-only CPR instead.'
        ]
      },
      'hi': {
        'category': 'सीपीआर (CPR)',
        'title': 'कार्डियोपल्मोनरी पुनर्जीवन (CPR) गाइड',
        'warningText': 'चिकित्सा चेतावनी: यदि रोगी बेहोश है और सांस नहीं ले रहा है, तो तुरंत सीपीआर शुरू करें। यह मस्तिष्क में ऑक्सीजन का प्रवाह बनाए रखता है।',
        'voiceGuidanceText': 'सीपीआर आपातकालीन गाइड। छाती के बीच में 100 से 120 प्रति मिनट की गति से जोर से दबाएं। हर 30 दबाव के बाद 2 बार सांस दें।',
        'steps': [
          'पुष्टि करें कि व्यक्ति बेहोश है और सांस नहीं ले रहा है।',
          'अपनी एक हथेली का निचला हिस्सा मरीज की छाती के बीच में रखें, दूसरा हाथ उसके ऊपर फंसाएं।',
          'जोर से और तेजी से दबाएं: 2 इंच गहरा, प्रति मिनट 100-120 दबाव।',
          'हर 30 दबाव के बाद 2 बार कृत्रिम सांस दें (सिर पीछे झुकाएं, नाक बंद करें, मुंह में फूंकें)।',
          'मदद आने या व्यक्ति के होश में आने तक 30 दबाव और 2 सांसों का चक्र जारी रखें।'
        ],
        'dos': [
          'स्थिर और तेज गति बनाए रखें।',
          'सुनिश्चित करें कि मरीज के नीचे की सतह समतल और कठोर हो।',
          'थक जाने पर दूसरे व्यक्ति से मदद लें।'
        ],
        'donts': [
          'पसलियों के निचले हिस्से या पेट पर दबाव न डालें।',
          'छाती दबाना 10 सेकंड से अधिक समय के लिए न रोकें।',
          'यदि प्रशिक्षित नहीं हैं तो केवल हाथों से छाती दबाने वाला सीपीआर करें।'
        ]
      },
      'te': {
        'category': 'సిపిఆర్ (CPR)',
        'title': 'కార్డియోపల్మోనరీ పునరుజ్జీవనం (CPR) మార్గదర్శకం',
        'warningText': 'వైద్య హెచ్చరిక: రోగి స్పందించకపోతే మరియు శ్వాస ఆగిపోతే వెంటనే సిపిఆర్ చేయాలి. ఇది మెదడుకు ఆక్సిజన్ సరఫరాను కాపాడుతుంది.',
        'voiceGuidanceText': 'సిపిఆర్ అత్యవసర మార్గదర్శకం. ఛాతీ మధ్యలో నిమిషానికి 100 నుండి 120 సార్లు వేగంగా మరియు బలంగా నొక్కండి. ప్రతి 30 ప్రెస్‌ల తర్వాత 2 రెస్క్యూ శ్వాసలను ఇవ్వండి.',
        'steps': [
          'వ్యక్తి స్పందించడం లేదని మరియు శ్వాస తీసుకోవడం లేదని నిర్ధారించుకోండి.',
          'ఒక చేతి మడమను ఛాతీ మధ్యలో ఉంచి, మరొక చేతిని దానిపై లాక్ చేయండి.',
          'గట్టిగా మరియు వేగంగా నొక్కండి: 2 అంగుళాల లోతు, నిమిషానికి 100-120 సార్లు.',
          'ప్రతి 30 ప్రెస్‌ల తర్వాత 2 రెస్క్యూ శ్వాసలను ఇవ్వండి (తల వెనుకకు వంచి, ముక్కు మూసి, నోటిలోకి గాలి ఊదండి).',
          'సహాయం వచ్చే వరకు లేదా వ్యక్తి స్పందించే వరకు 30 ప్రెస్‌లు మరియు 2 శ్వాసల చక్రాన్ని కొనసాగించండి.'
        ],
        'dos': [
          'స్థిరమైన మరియు వేగవంతమైన లయను కొనసాగించండి.',
          'రోగి కింద ఉన్న ఉపరితలం ఫ్లాట్‌గా మరియు గట్టిగా ఉండేలా చూసుకోండి.',
          'మీరు అలసిపోతే మరొకరితో వంతులు మార్చుకోండి.'
        ],
        'donts': [
          'క్రింది పక్కటెముకలు లేదా పొట్టపై నొక్కవద్దు.',
          'ఛాతీ ఒత్తిడిని 10 సెకన్ల కంటే ఎక్కువ సేపు ఆపవద్దు.',
          'శిక్షణ లేకపోతే చేతులతో మాత్రమే ఛాతీ ఒత్తే సిపిఆర్ చేయండి.'
        ]
      },
      'ta': {
        'category': 'சிபிஆர் (CPR)',
        'title': 'இதய நுரையீரல் புத்துயிர் அளித்தல் (CPR) வழிகாட்டி',
        'warningText': 'மருத்துவ எச்சரிக்கை: நோயாளி பதிலளிக்காமல் சுவாசம் நின்றிருந்தால் உடனடியாக சிபிஆர் செய்ய வேண்டும். இது மூளைக்கு ஆக்ஸிஜன் ஓட்டத்தை பராமரிக்கிறது.',
        'voiceGuidanceText': 'சிபிஆர் அவசர வழிகாட்டி. மார்பின் நடுவில் நிமிடத்திற்கு 100 முதல் 120 முறை வேகமாகவும் அழுத்தமாகவும் அழுத்தவும். ஒவ்வொரு 30 அழுத்தங்களுக்கும் 2 முறை சுவாசம் கொடுக்கவும்.',
        'steps': [
          'நபர் பதிலளிக்கவில்லை மற்றும் சுவாசிக்கவில்லை என்பதை உறுதிப்படுத்தவும்.',
          'ஒரு கையின் அடிப்பகுதியை மார்பின் நடுவில் வைத்து, மற்றொரு கையை அதன் மேல் பூட்டவும்.',
          'வேகமாகவும் அழுத்தமாகவும் அழுத்தவும்: 2 அங்குல ஆழம், நிமிடத்திற்கு 100-120 அழுத்தங்கள்.',
          'ஒவ்வொரு 30 அழுத்தங்களுக்கும் 2 முறை செயற்கை சுவாசம் கொடுங்கள் (தலையை பின்னால் சாய்த்து, மூக்கை மூடி, வாயில் ஊதவும்).',
          'உதவி வரும் வரை அல்லது நபர் பதிலளிக்கும் வரை 30 அழுத்தங்கள் மற்றும் 2 சுவாசங்களை தொடரவும்.'
        ],
        'dos': [
          'சீரான மற்றும் வேகமான தாளத்தை பராமரிக்கவும்.',
          'நோயாளிக்கு கீழே உள்ள தரை தட்டையாகவும் கடினமாகவும் இருப்பதை உறுதிப்படுத்தவும்.',
          'சோர்வடைந்தால் மற்றொரு நபருடன் முறை மாற்றிக் கொள்ளுங்கள்.'
        ],
        'donts': [
          'கீழ் விலா எலும்புகள் அல்லது வயிற்றில் அழுத்த வேண்டாம்.',
          'மார்பு அழுத்தங்களை 10 வினாடிகளுக்கு மேல் நிறுத்த வேண்டாம்.',
          'பயிற்சி பெறவில்லை என்றால் கைகளால் மட்டுமே செய்யும் சிபிஆர் செய்யுங்கள்.'
        ]
      },
      'kn': {
        'category': 'ಸಿಪಿಆರ್ (CPR)',
        'title': 'ಕಾರ್ಡಿಯೋಪಲ್ಮನರಿ ಪುನರುಜ್ಜೀವನ (CPR) ಮಾರ್ಗದರ್ಶಿ',
        'warningText': 'ವೈದ್ಯಕೀಯ ಎಚ್ಚರಿಕೆ: ರೋಗಿಯು ಪ್ರತಿಕ್ರಿಯಿಸದಿದ್ದರೆ ಮತ್ತು ಉಸಿರಾಟ ನಿಂತಿದ್ದರೆ ತಕ್ಷಣ ಸಿಪಿಆರ್ ಪ್ರಾರಂಭಿಸಿ. ಇದು ಮೆದುಳಿಗೆ ಆಮ್ಲಜನಕದ ಹರಿವನ್ನು ಕಾಪಾಡುತ್ತದೆ.',
        'voiceGuidanceText': 'ಸಿಪಿಆರ್ ತುರ್ತು ಮಾರ್ಗದರ್ಶಿ. ಎದೆಯ ಮಧ್ಯಭಾಗದಲ್ಲಿ ನಿಮಿಷಕ್ಕೆ 100 ರಿಂದ 120 ಬಾರಿ ಬಲವಾಗಿ ಮತ್ತು ವೇಗವಾಗಿ ಒತ್ತಿರಿ. ಪ್ರತಿ 30 ಒತ್ತಡಗಳ ನಂತರ 2 ಬಾರಿ ಉಸಿರಾಟ ನೀಡಿ.',
        'steps': [
          'ವ್ಯಕ್ತಿಯು ಪ್ರತಿಕ್ರಿಯಿಸುತ್ತಿಲ್ಲ ಮತ್ತು ಉಸಿರಾಡುತ್ತಿಲ್ಲ ಎಂಬುದನ್ನು ಖಚಿತಪಡಿಸಿಕೊಳ್ಳಿ.',
          'ಒಂದು ಕೈಯ ಅಂಗೈಯನ್ನು ಎದೆಯ ಮಧ್ಯದಲ್ಲಿ ಇರಿಸಿ, ಇನ್ನೊಂದು ಕೈಯನ್ನು ಅದರ ಮೇಲೆ ಇರಿಸಿ ಲಾಕ್ ಮಾಡಿ.',
          'ಬಲವಾಗಿ ಮತ್ತು ವೇಗವಾಗಿ ಒತ್ತಿರಿ: 2 ಇಂಚು ಆಳ, ನಿಮಿಷಕ್ಕೆ 100-120 ಒತ್ತಡಗಳು.',
          'ಪ್ರತಿ 30 ಒತ್ತಡಗಳ ನಂತರ 2 ಬಾರಿ ಉಸಿರಾಟ ನೀಡಿ (ತಲೆಯನ್ನು ಹಿಂದಕ್ಕೆ ಬಗ್ಗಿಸಿ, ಮೂಗು ಮುಚ್ಚಿ, ಬಾಯಿಗೆ ಗಾಳಿ ಊದಿ).',
          'ಸಹಾಯ ಬರುವವರೆಗೆ ಅಥವಾ ವ್ಯಕ್ತಿ ಪ್ರತಿಕ್ರಿಯಿಸುವವರೆಗೆ 30 ಒತ್ತಡಗಳು ಮತ್ತು 2 ಉಸಿರಾಟಗಳ ಚಕ್ರವನ್ನು ಮುಂದುವರಿಸಿ.'
        ],
        'dos': [
          'ಸ್ಥಿರ ಮತ್ತು ವೇಗದ ಲಯವನ್ನು ಕಾಪಾಡಿಕೊಳ್ಳಿ.',
          'ರೋಗಿಯ ಕೆಳಗಿನ ಮೇಲ್ಮೈ ಸಮತಟ್ಟಾಗಿ ಮತ್ತು ಗಟ್ಟಿಯಾಗಿರುವುದನ್ನು ಖಚಿತಪಡಿಸಿಕೊಳ್ಳಿ.',
          'ಆಯಾಸವಾದರೆ ಇನ್ನೊಬ್ಬರ ಸಹಾಯ ಪಡೆಯಿರಿ.'
        ],
        'donts': [
          'ಕೆಳಗಿನ ಪಕ್ಕೆಲುಬುಗಳು ಅಥವಾ ಹೊಟ್ಟೆಯ ಮೇಲೆ ಒತ್ತಬೇಡಿ.',
          'ಎದೆಯ ಸಂಕೋಚನವನ್ನು 10 ಸೆಕೆಂಡುಗಳಿಗಿಂತ ಹೆಚ್ಚು ಕಾಲ ನಿಲ್ಲಿಸಬೇಡಿ.',
          'ತರಬೇತಿ ಪಡೆಯದಿದ್ದರೆ ಕೇವಲ ಕೈಯಿಂದ ಮಾಡುವ ಸಿಪಿಆರ್ ಮಾಡಿ.'
        ]
      }
    },
    'pregnancy_emergency': {
      'en': {
        'category': 'Pregnancy',
        'title': 'Emergency First Aid for Pregnancy Complications',
        'warningText': 'MEDICAL WARNING: Severe bleeding, convulsions, or high fever during pregnancy are life-threatening signs. Urgent hospital care is mandatory.',
        'voiceGuidanceText': 'If there is severe bleeding, persistent abdominal pain, or fluid rupture, keep the mother lying down on her left side. This improves blood flow to the baby. Do not place anything in the birth canal. Monitor vital signs and wait for the ASHA worker or ambulance.',
        'steps': [
          'Help the mother lie down on her left side. Do not support her flat on her back.',
          'Keep her warm, calm, and reassured.',
          'If there is bleeding, place a clean sanitary pad. Count pads used to estimate blood loss.',
          'If delivery is imminent, find a clean, private space and prepare clean sheets.',
          'Monitor the mother\'s pulse and breathing.'
        ],
        'dos': [
          'Position her on her left side.',
          'Keep clean water and clean towels ready.',
          'Call the local ASHA worker immediately.'
        ],
        'donts': [
          'Do NOT allow the mother to stand or walk.',
          'Do NOT perform internal examinations or insert anything into the vagina.',
          'Do NOT pull the baby\'s head or shoulders during delivery.'
        ]
      },
      'hi': {
        'category': 'गर्भावस्था आपातकाल',
        'title': 'गर्भावस्था जटिलताओं के लिए आपातकालीन प्राथमिक उपचार',
        'warningText': 'चिकित्सा चेतावनी: गर्भावस्था के दौरान अत्यधिक रक्तस्राव, दौरे या तेज बुखार जानलेवा संकेत हैं। तत्काल अस्पताल में देखभाल अनिवार्य है।',
        'voiceGuidanceText': 'गर्भावस्था आपातकाल। गर्भवती महिला को तुरंत बाईं करवट लिटाएं। शांत रखें। आशा कार्यकर्ता और एम्बुलेंस को तुरंत बुलाएं।',
        'steps': [
          'गर्भवती महिला को बाईं करवट लिटाएं। उन्हें पीठ के बल सीधा न लेटने दें।',
          'उन्हें गर्म, शांत और तनावमुक्त रखें।',
          'यदि रक्तस्राव हो रहा है, तो साफ सैनिटरी पैड लगाएं। रक्त की मात्रा का अनुमान लगाने के लिए पैड की गिनती रखें।',
          'यदि प्रसव निकट है, तो एक साफ, निजी स्थान खोजें और साफ चादरें तैयार करें।',
          'मां की नाड़ी और सांस की निगरानी करें।'
        ],
        'dos': [
          'उन्हें बाईं करवट लिटाएं।',
          'साफ पानी और साफ तौलिए तैयार रखें।',
          'स्थानीय आशा कार्यकर्ता को तुरंत बुलाएं।'
        ],
        'donts': [
          'महिला को खड़े होने या चलने न दें।',
          'कोई आंतरिक जांच न करें या कोई वस्तु अंदर न डालें।',
          'प्रसव के दौरान बच्चे को खींचने की कोशिश न करें।'
        ]
      },
      'te': {
        'category': 'గర్భధారణ అత్యవసరం',
        'title': 'గర్భధారణ సమస్యలకు అత్యవసర ప్రథమ చికిత్స',
        'warningText': 'వైద్య హెచ్చరిక: గర్భధారణ సమయంలో తీవ్ర రక్తస్రావం, మూర్ఛ లేదా అధిక జ్వరం ప్రాణాంతక సంకేతాలు. వెంటనే ఆసుపత్రికి తరలించడం తప్పనిసరి.',
        'voiceGuidanceText': 'గర్భధారణ అత్యవసర పరిస్థితి. వెంటనే తల్లిని ఎడమ వైపుకు తిప్పి పడుకోబెట్టండి. ప్రశాంతంగా ఉంచండి. ఆశా కార్యకర్త మరియు అంబులెన్స్ పిలవండి.',
        'steps': [
          'గర్భిణీని ఎడమ వైపుకు తిప్పి పడుకోబెట్టండి. వెల్లకిలా పడుకోనివ్వవద్దు.',
          'ఆమెను వెచ్చగా, ప్రశాంతంగా మరియు ధైర్యంగా ఉంచండి.',
          'రక్తస్రావం ఉంటే శుభ్రమైన ప్యాడ్ ఉంచండి. రక్త నష్టాన్ని అంచనా వేయడానికి ప్యాడ్‌లను లెక్కించండి.',
          'ప్రసవం సమీపిస్తే, శుభ్రమైన ప్రైవేట్ స్థలాన్ని మరియు శుభ్రమైన వస్త్రాలను సిద్ధం చేయండి.',
          'తల్లి నాడి మరియు శ్వాసను నిరంతరం పర్యవేక్షించండి.'
        ],
        'dos': [
          'ఆమెను ఎడమ వైపుకు పడుకోబెట్టండి.',
          'శుభ్రమైన నీరు మరియు తువ్వాళ్లను సిద్ధంగా ఉంచండి.',
          'స్థానిక ఆశా కార్యకర్తకు వెంటనే సమాచారం ఇవ్వండి.'
        ],
        'donts': [
          'తల్లిని నడవనివ్వవద్దు లేదా నిలబడనివ్వవద్దు.',
          'ఎలాంటి అంతర్గత పరీక్షలు చేయవద్దు.',
          'ప్రసవ సమయంలో బిడ్డను లాగవద్దు.'
        ]
      },
      'ta': {
        'category': 'கர்ப்பகால அவசரநிலை',
        'title': 'கர்ப்பகால சிக்கல்களுக்கான அவசர முதலுதவி',
        'warningText': 'மருத்துவ எச்சரிக்கை: கர்ப்ப காலத்தில் அதிக இரத்தப்போக்கு, வலிப்பு அல்லது அதிக காய்ச்சல் ஆகியவை உயிருக்கு ஆபத்தான அறிகுறிகள். உடனடி மருத்துவமனை சிகிச்சை அவசியம்.',
        'voiceGuidanceText': 'கர்ப்பகால அவசரநிலை. உடனடியாக தாயை இடது பக்கமாக படுக்க வைக்கவும். அமைதியாக வைத்திருங்கள். ஆஷா பணியாளர் மற்றும் ஆம்புலன்ஸை அழைக்கவும்.',
        'steps': [
          'தாயை இடது பக்கமாக படுக்க வைக்கவும். நேராக மல்லாந்து படுக்க வைக்காதீர்கள்.',
          'அவர்களை கதகதப்பாகவும், அமைதியாகவும் வைத்திருங்கள்.',
          'ரத்தப்போக்கு இருந்தால் சுத்தமான பேடை வைக்கவும். ரத்த இழப்பை கணக்கிட பயன்படுத்திய பேடுகளை எண்ணுங்கள்.',
          'பிரசவம் நெருங்கினால், சுத்தமான தனி இடத்தையும் துணிகளையும் தயார் செய்யுங்கள்.',
          'தாயின் நாடித்துடிப்பு மற்றும் சுவாசத்தை கண்காணிக்கவும்.'
        ],
        'dos': [
          'இடது பக்கமாக படுக்க வைக்கவும்.',
          'சுத்தமான தண்ணீர் மற்றும் துண்டுகளை தயார் நிலையில் வைத்திருங்கள்.',
          'உள்ளூர் ஆஷா பணியாளரை உடனடியாக அழைக்கவும்.'
        ],
        'donts': [
          'தாயை நடக்கவோ நிற்கவோ அனுமதிக்காதீர்கள்.',
          'எவ்வித உள் பரிசோதனையும் செய்யாதீர்கள்.',
          'பிரசவத்தின் போது குழந்தையை இழுக்காதீர்கள்.'
        ]
      },
      'kn': {
        'category': 'ಗರ್ಭಾವಸ್ಥೆಯ ತುರ್ತು',
        'title': 'ಗರ್ಭಧಾರಣೆಯ ತುರ್ತು ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ',
        'warningText': 'ವೈದ್ಯಕೀಯ ಎಚ್ಚರಿಕೆ: ಗರ್ಭಾವಸ್ಥೆಯಲ್ಲಿ ತೀವ್ರ ರಕ್ತಸ್ರಾವ, ನಡುಕ ಅಥವಾ ಅಧಿಕ ಜ್ವರವು ಪ್ರಾಣಾಪಾಯದ ಲಕ್ಷಣಗಳಾಗಿವೆ. ತಕ್ಷಣ ಆಸ್ಪತ್ರೆ ಚಿಕಿತ್ಸೆ ಕಡ್ಡಾಯವಾಗಿದೆ.',
        'voiceGuidanceText': 'ಗರ್ಭಾವಸ್ಥೆಯ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ತಕ್ಷಣ ತಾಯಿಯನ್ನು ಎಡಭಾಗಕ್ಕೆ ತಿರುಗಿಸಿ ಮಲಗಿಸಿ. ಶಾಂತರಾಗಿರಿ. ಆಶಾ ಕಾರ್ಯಕರ್ತೆ ಮತ್ತು ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆಯಿರಿ.',
        'steps': [
          'ತಾಯಿಯನ್ನು ಎಡಭಾಗಕ್ಕೆ ತಿರುಗಿಸಿ ಮಲಗಿಸಿ. ಬೆನ್ನಿನ ಮೇಲೆ ನೇರವಾಗಿ ಮಲಗಿಸಬೇಡಿ.',
          'ಆಕೆಯನ್ನು ಬೆಚ್ಚಗೆ, ಶಾಂತವಾಗಿ ಮತ್ತು ಧೈರ್ಯವಾಗಿ ಇರಿಸಿ.',
          'ರಕ್ತಸ್ರಾವವಿದ್ದರೆ ಸ್ವಚ್ಛವಾದ ಸ್ಯಾನಿಟರಿ ಪ್ಯಾಡ್ ಇರಿಸಿ. ರಕ್ತದ ನಷ್ಟವನ್ನು ಅಂದಾಜು ಮಾಡಲು ಪ್ಯಾಡ್‌ಗಳನ್ನು ಎಣಿಸಿ.',
          'ಹೆರಿಗೆ ಸಮೀಪಿಸಿದ್ದರೆ, ಸ್ವಚ್ಛವಾದ ಸ್ಥಳವನ್ನು ಹುಡುಕಿ ಮತ್ತು ಸ್ವಚ್ಛವಾದ ಬಟ್ಟೆಗಳನ್ನು ಸಿದ್ಧಪಡಿಸಿ.',
          'ತಾಯಿಯ ನಾಡಿಮಿಡಿತ ಮತ್ತು ಉಸಿರಾಟವನ್ನು ಗಮನಿಸಿ.'
        ],
        'dos': [
          'ಆಕೆಯನ್ನು ಎಡಭಾಗಕ್ಕೆ ಮಲಗಿಸಿ.',
          'ಸ್ವಚ್ಛವಾದ ನೀರು ಮತ್ತು ಟವೆಲ್‌ಗಳನ್ನು ಸಿದ್ಧವಾಗಿಡಿ.',
          'ಸ್ಥಳೀಯ ಆಶಾ ಕಾರ್ಯಕರ್ತೆಗೆ ತಕ್ಷಣ ಕರೆ ಮಾಡಿ.'
        ],
        'donts': [
          'ತಾಯಿಯನ್ನು ನಡೆಯಲು ಅಥವಾ ನಿಲ್ಲಲು ಬಿಡಬೇಡಿ.',
          'ಯಾವುದೇ ಆಂತರಿಕ ತಪಾಸಣೆ ಮಾಡಬೇಡಿ.',
          'ಹೆರಿಗೆಯ ಸಮಯದಲ್ಲಿ ಮಗುವನ್ನು ಎಳೆಯಬೇಡಿ.'
        ]
      }
    },
    'bleeding': {
      'en': {
        'category': 'Severe Bleeding',
        'title': 'Emergency First Aid for Severe Bleeding',
        'warningText': 'MEDICAL WARNING: Severe bleeding can lead to shock and death in minutes. Direct pressure is the single most effective way to stop it.',
        'voiceGuidanceText': 'Apply firm, direct pressure to the wound using a clean cloth or bandage. Elevate the bleeding limb above the level of the heart if possible. If the bandage gets soaked, do not remove it; place another clean cloth on top and keep pressing.',
        'steps': [
          'Apply direct pressure to the wound with a clean cloth or sterile dressing.',
          'Maintain constant pressure for at least 5 to 10 minutes without checking.',
          'Elevate the injured limb above the level of the heart.',
          'Wrap a bandage firmly around the dressing to hold it in place.',
          'If bleeding doesn\'t stop, apply pressure to the nearest artery point (inner upper arm or groin).'
        ],
        'dos': [
          'Use gloves if available to prevent infection.',
          'Add layers of cloth instead of removing soaked ones.',
          'Keep the patient lying down if they show signs of shock (pale, cold sweat).'
        ],
        'donts': [
          'Do NOT remove the original bandage once applied; this disrupts clotting.',
          'Do NOT wash a deep, heavily bleeding wound.',
          'Do NOT remove embedded objects; stabilize them with padding instead.'
        ]
      },
      'hi': {
        'category': 'गंभीर रक्तस्राव',
        'title': 'गंभीर रक्तस्राव के लिए आपातकालीन प्राथमिक उपचार',
        'warningText': 'चिकित्सा चेतावनी: गंभीर रक्तस्राव से कुछ ही मिनटों में शॉक और मृत्यु हो सकती है। सीधा दबाव इसे रोकने का सबसे प्रभावी तरीका है।',
        'voiceGuidanceText': 'गंभीर रक्तस्राव आपातकाल। साफ कपड़े से घाव पर सीधा और मजबूत दबाव डालें। घायल अंग को दिल से ऊपर उठाएं। कपड़े को न हटाएं, ऊपर से और कपड़ा लगाएं।',
        'steps': [
          'साफ कपड़े या स्टेराइल ड्रेसिंग से घाव पर सीधा दबाव डालें।',
          'बार-बार देखे बिना कम से कम 5 से 10 मिनट तक लगातार दबाव बनाए रखें।',
          'घायल अंग को दिल के स्तर से ऊपर उठाएं।',
          'पट्टी को ड्रेसिंग के चारों ओर मजबूती से लपेटें।',
          'यदि रक्तस्राव न रुके, तो निकटतम धमनी बिंदु (बांह के अंदर या कमर) पर दबाव डालें।'
        ],
        'dos': [
          'संक्रमण से बचने के लिए दस्ताने का उपयोग करें।',
          'भीगे हुए कपड़े को हटाने के बजाय ऊपर से और कपड़ा लगाएं।',
          'यदि शॉक के लक्षण (पसीना, पीलापन) हों तो मरीज को लिटाकर रखें।'
        ],
        'donts': [
          'एक बार लगाई गई पट्टी को न हटाएं; इससे थक्का जमने में बाधा आती है।',
          'गहरे और अत्यधिक बहने वाले घाव को न धोएं।',
          'घाव में धंसी वस्तु को न निकालें; उसे चारों तरफ से सहारा दें।'
        ]
      },
      'te': {
        'category': 'తీవ్ర రక్తస్రావం',
        'title': 'తీవ్ర రక్తస్రావానికి అత్యవసర ప్రథమ చికిత్స',
        'warningText': 'వైద్య హెచ్చరిక: తీవ్రమైన రక్తస్రావం కొద్ది నిమిషాల్లో షాక్ మరియు మరణానికి దారితీస్తుంది. ప్రత్యక్ష ఒత్తిడి మాత్రమే దీనిని ఆపడానికి అత్యంత ప్రభావవంతమైన మార్గం.',
        'voiceGuidanceText': 'తీవ్రమైన రక్తస్రావం అత్యవసర పరిస్థితి. శుభ్రమైన గుడ్డతో గాయంపై గట్టిగా నొక్కండి. గాయపడిన భాగాన్ని గుండె కంటే పైకి ఎత్తండి. తడిసిన గుడ్డను తీయకండి, పైన మరిన్ని పొరలు వేయండి.',
        'steps': [
          'శుభ్రమైన గుడ్డ లేదా డ్రెస్సింగ్‌తో గాయంపై నేరుగా గట్టిగా నొక్కండి.',
          'గాయాన్ని తరచుగా చూడకుండా కనీసం 5 నుండి 10 నిమిషాల పాటు నిరంతరం నొక్కండి.',
          'గాయపడిన అవయవాన్ని గుండె స్థాయి కంటే పైకి ఎత్తండి.',
          'డ్రెస్సింగ్ కదలకుండా చుట్టూ కట్టును గట్టిగా కట్టండి.',
          'రక్తస్రావం ఆగకపోతే, సమీపంలోని ధమని పాయింట్‌పై ఒత్తిడి చేయండి.'
        ],
        'dos': [
          'ఇన్‌ఫెక్షన్ రాకుండా గ్లౌజులు వాడండి.',
          'తడిసిన గుడ్డను తీయకుండా పైన మరిన్ని పొరలు వేయండి.',
          'షాక్ లక్షణాలు కనిపిస్తే రోగిని పడుకోబెట్టండి.'
        ],
        'donts': [
          'ఒకసారి వేసిన కట్టును తీయవద్దు; ఇది రక్తం గడ్డకట్టడాన్ని దెబ్బతీస్తుంది.',
          'లోతైన, అధిక రక్తస్రావం అయ్యే గాయాన్ని కడగవద్దు.',
          'గుచ్చుకున్న వస్తువులను తొలగించవద్దు; ప్యాడింగ్‌తో స్థిరీకరించండి.'
        ]
      },
      'ta': {
        'category': 'இரத்தப்போக்கு',
        'title': 'கடுமையான இரத்தப்போக்குக்கான அவசர முதலுதவி',
        'warningText': 'மருத்துவ எச்சரிக்கை: கடுமையான இரத்தப்போக்கு சில நிமிடங்களில் அதிர்ச்சி மற்றும் உயிரிழப்பை ஏற்படுத்தலாம். நேரடி அழுத்தம் மட்டுமே அதை நிறுத்துவதற்கான சிறந்த வழி.',
        'voiceGuidanceText': 'கடுமையான இரத்தப்போக்கு அவசரநிலை. சுத்தமான துணியால் காயத்தின் மீது நேரடியாக அழுத்தம் கொடுக்கவும். காயம் பட்ட பகுதியை இதயத்திற்கு மேலே உயர்த்தவும்.',
        'steps': [
          'சுத்தமான துணியால் காயத்தின் மீது நேரடியாக அழுத்தம் கொடுக்கவும்.',
          'காயத்தை அடிக்கடி பார்க்காமல் குறைந்தது 5 முதல் 10 நிமிடங்கள் தொடர்ந்து அழுத்தவும்.',
          'காயம் பட்ட உறுப்பை இதயத்தின் மட்டத்திற்கு மேலே உயர்த்தவும்.',
          'துணி நகராமல் இருக்க கட்டுத்துணியை இறுக்கமாக சுற்றவும்.',
          'ரத்தப்போக்கு நிற்கவில்லை என்றால், அருகிலுள்ள தமனி புள்ளியில் அழுத்தம் கொடுக்கவும்.'
        ],
        'dos': [
          'தொற்றுநோயைத் தடுக்க கையுறைகளைப் பயன்படுத்துங்கள்.',
          'நனைந்த துணியை எடுக்காமல் மேலே கூடுதல் துணிகளை வைக்கவும்.',
          'அதிர்ச்சி அறிகுறிகள் இருந்தால் நோயாளியை படுக்க வைக்கவும்.'
        ],
        'donts': [
          'ஒருமுறை போட்ட கட்டை அகற்ற வேண்டாம்; இது ரத்தம் உறைவதை தடுக்கும்.',
          'ஆழமான ரத்தம் வழியும் காயத்தை கழுவ வேண்டாம்.',
          'உடலில் குத்திய பொருட்களை அகற்றாதீர்கள்; சுற்றிலும் துணி வைத்து தாங்கவும்.'
        ]
      },
      'kn': {
        'category': 'ರಕ್ತಸ್ರಾವ',
        'title': 'ತೀವ್ರ ರಕ್ತಸ್ರಾವದ ತುರ್ತು ಪ್ರಥಮ ಚಿಕಿತ್ಸೆ',
        'warningText': 'ವೈದ್ಯಕೀಯ ಎಚ್ಚರಿಕೆ: ತೀವ್ರ ರಕ್ತಸ್ರಾವವು ಕೆಲವೇ ನಿಮಿಷಗಳಲ್ಲಿ ಪ್ರಾಣಾಪಾಯಕ್ಕೆ ಕಾರಣವಾಗಬಹುದು. ನೇರ ಒತ್ತಡವೇ ಇದನ್ನು ನಿಲ್ಲಿಸಲು ಅತ್ಯಂತ ಪರಿಣಾಮಕಾರಿ ಮಾರ್ಗವಾಗಿದೆ.',
        'voiceGuidanceText': 'ತೀವ್ರ ರಕ್ತಸ್ರಾವ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ಸ್ವಚ್ಛವಾದ ಬಟ್ಟೆಯಿಂದ ಗಾಯದ ಮೇಲೆ ನೇರವಾಗಿ ಒತ್ತಡ ಹಾಕಿ. ಗಾಯಗೊಂಡ ಭಾಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಮೇಲೆತ್ತಿ.',
        'steps': [
          'ಸ್ವಚ್ಛವಾದ ಬಟ್ಟೆಯಿಂದ ಗಾಯದ ಮೇಲೆ ನೇರವಾಗಿ ಒತ್ತಡ ಹಾಕಿ.',
          'ಗಾಯವನ್ನು ಪದೇ ಪದೇ ನೋಡದೆ ಕನಿಷ್ಠ 5 ರಿಂದ 10 ನಿಮಿಷಗಳ ಕಾಲ ನಿರಂತರ ಒತ್ತಡವನ್ನು ಕಾಪಾಡಿಕೊಳ್ಳಿ.',
          'ಗಾಯಗೊಂಡ ಅಂಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಮೇಲೆತ್ತಿ.',
          'ಡ್ರೆಸ್ಸಿಂಗ್ ಸ್ಥಳದಲ್ಲಿ ಇರುವಂತೆ ಬ್ಯಾಂಡೇಜ್ ಅನ್ನು ಬಿಗಿಯಾಗಿ ಸುತ್ತಿಕೊಳ್ಳಿ.',
          'ರಕ್ತಸ್ರಾವ ನಿಲ್ಲದಿದ್ದರೆ, ಹತ್ತಿರದ ಅಪಧಮನಿ ಬಿಂದುವಿನ ಮೇಲೆ ಒತ್ತಡ ಹಾಕಿ.'
        ],
        'dos': [
          'ಸೋಂಕು ತಡೆಗಟ್ಟಲು ಗ್ಲೌಸ್ ಬಳಸಿ.',
          'ನೆನೆದ ಬಟ್ಟೆಯನ್ನು ತೆಗೆಯದೆ ಮೇಲೆ ಮತ್ತಷ್ಟು ಬಟ್ಟೆಗಳನ್ನು ಸೇರಿಸಿ.',
          'ಆಘಾತದ ಲಕ್ಷಣಗಳಿದ್ದರೆ ರೋಗಿಯನ್ನು ಮಲಗಿಸಿ.'
        ],
        'donts': [
          'ಒಮ್ಮೆ ಹಾಕಿದ ಬ್ಯಾಂಡೇಜ್ ತೆಗೆಯಬೇಡಿ; ಇದು ರಕ್ತ ಹೆಪ್ಪುಗಟ್ಟುವಿಕೆಗೆ ಅಡ್ಡಿಯಾಗುತ್ತದೆ.',
          'ಆಳವಾದ, ಹೆಚ್ಚು ರಕ್ತಸ್ರಾವವಾಗುವ ಗಾಯವನ್ನು ತೊಳೆಯಬೇಡಿ.',
          'ಚುಚ್ಚಿದ ವಸ್ತುಗಳನ್ನು ಹೊರತೆಗೆಯಬೇಡಿ; ಸುತ್ತಲೂ ಪ್ಯಾಡಿಂಗ್ ಹಾಕಿ ಸ್ಥಿರವಾಗಿರಿಸಿ.'
        ]
      }
    }
  };
}

/// Convenience alias
typedef LocalizationService = LocalizationController;
