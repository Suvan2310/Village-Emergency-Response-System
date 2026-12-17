import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TTSService extends ChangeNotifier {
  static final TTSService instance = TTSService._internal();
  late FlutterTts _flutterTts;
  bool _isPlaying = false;
  String _currentLanguage = 'en-US';
  double _speechRate = 0.5;
  late final bool _isTest;

  TTSService._internal() {
    _isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    _initTts();
  }

  bool get isPlaying => _isPlaying;
  String get currentLanguage => _currentLanguage;
  double get speechRate => _speechRate;

  void _initTts() {
    if (_isTest) return;

    _flutterTts = FlutterTts();

    _flutterTts.setStartHandler(() {
      _isPlaying = true;
      notifyListeners();
    });

    _flutterTts.setCompletionHandler(() {
      _isPlaying = false;
      notifyListeners();
    });

    _flutterTts.setErrorHandler((msg) {
      _isPlaying = false;
      debugPrint('TTS Error: $msg');
      notifyListeners();
    });

    _flutterTts.setCancelHandler(() {
      _isPlaying = false;
      notifyListeners();
    });

    // Default configuration
    _flutterTts.setLanguage(_currentLanguage);
    _flutterTts.setSpeechRate(_speechRate);
    _flutterTts.setVolume(1.0);
    _flutterTts.setPitch(1.0);
  }

  Future<void> setLanguage(String langCode) async {
    // Map custom simple language names to locales
    String locale;
    switch (langCode.toLowerCase()) {
      case 'hindi':
      case 'hi':
        locale = 'hi-IN';
        break;
      case 'telugu':
      case 'te':
        locale = 'te-IN';
        break;
      case 'tamil':
      case 'ta':
        locale = 'ta-IN';
        break;
      case 'kannada':
      case 'kn':
        locale = 'kn-IN';
        break;
      case 'english':
      case 'en':
      default:
        locale = 'en-US';
        break;
    }
    
    _currentLanguage = locale;
    if (!_isTest) {
      try {
        await _flutterTts.setLanguage(locale);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> setRate(double rate) async {
    _speechRate = rate;
    if (!_isTest) {
      try {
        await _flutterTts.setSpeechRate(rate);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;
    await stop();
    if (!_isTest) {
      try {
        await _flutterTts.speak(text);
      } catch (_) {}
    } else {
      _isPlaying = true;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    if (!_isTest) {
      try {
        await _flutterTts.stop();
      } catch (_) {}
    }
    _isPlaying = false;
    notifyListeners();
  }

  // Multi-lingual translations for common first aid instructions (static helpers for quick speech fallback)
  String getTranslatedText(String id, String langCode) {
    final translations = {
      'snake_bite': {
        'en': 'Snake Bite emergency. Remain calm. Immobilize the limb below heart level. Do not cut the wound or suck venom. Seek immediate help.',
        'hi': 'सांप काटने की आपातकालीन स्थिति। शांत रहें। काटे गए अंग को दिल के स्तर से नीचे स्थिर रखें। घाव को न काटें और न ही जहर चूसें। तुरंत मदद लें।',
        'te': 'పాము కాటు అత్యవసర పరిస్థితి. ప్రశాంతంగా ఉండండి. కాటు వేసిన భాగాన్ని గుండె కంటే తక్కువ ఎత్తులో కదలకుండా ఉంచండి. గాయాన్ని కోయవద్దు, విషాన్ని పీల్చవద్దు. వెంటనే సహాయం కోరండి.',
        'ta': 'பாம்பு கடி அவசரநிலை. அமைதியாக இருங்கள். கடித்த பகுதியை இதய அளவிற்கு கீழே அசைக்காமல் வைக்கவும். காயத்தை அறுக்கவோ, விஷத்தை உறிஞ்சவோ வேண்டாம். உடனடியாக உதவி பெறவும்.',
        'kn': 'ಹಾವಿನ ಕಡಿತದ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ಶಾಂತರಾಗಿರಿ. ಕಚ್ಚಿದ ಭಾಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಕೆಳಗೆ ಇರಿಸಿ, ಕದಲದಂತೆ ನೋಡಿಕೊಳ್ಳಿ. ಗಾಯವನ್ನು ಕತ್ತರಿಸಬೇಡಿ ಅಥವಾ ವಿಷವನ್ನು ಹೀರಬೇಡಿ. ತಕ್ಷಣ ಸಹಾಯ ಪಡೆಯಿರಿ.'
      },
      'heart_attack': {
        'en': 'Heart attack signs detected. Help patient sit down comfortably. Loosen tight clothing. Call ambulance. If unresponsive, start CPR.',
        'hi': 'दिल के दौरे के लक्षण। मरीज को आराम से बैठने में मदद करें। तंग कपड़े ढीले करें। एम्बुलेंस बुलाएं। यदि कोई प्रतिक्रिया न हो, तो सीपीआर शुरू करें।',
        'te': 'గుండెపోటు లక్షణాలు. రోగిని సౌకర్యవంతంగా కూర్చోబెట్టండి. బిగుతుగా ఉన్న దుస్తులను సడలించండి. అంబులెన్స్ పిలవండి. స్పందన లేకుంటే, సి పి ఆర్ ప్రారంభించండి.',
        'ta': 'மாரடைப்பு அறிகுறிகள். நோயாளி வசதியாக அமர உதவுங்கள். இறுக்கமான ஆடைகளை தளர்த்தவும். ஆம்புலன்ஸை அழைக்கவும். பதில் இல்லை என்றால், சிபிஆர் தொடங்கவும்.',
        'kn': 'ಹೃದಯಾಘಾತದ ಲಕ್ಷಣಗಳು. ರೋಗಿಗೆ ಆರಾಮವಾಗಿ ಕುಳಿತುಕೊಳ್ಳಲು ಸಹಾಯ ಮಾಡಿ. ಬಿಗಿಯಾದ ಬಟ್ಟೆಗಳನ್ನು ಸಡಿಲಗೊಳಿಸಿ. ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆ ಮಾಡಿ. ಪ್ರತಿಕ್ರಿಯಿಸದಿದ್ದರೆ, ಸಿಪಿಆರ್ ಪ್ರಾರಂಭಿಸಿ.'
      },
      'cpr': {
        'en': 'CPR emergency guide. Push hard and fast in center of chest, 100 to 120 compressions per minute. Give 2 rescue breaths every 30 compressions.',
        'hi': 'सीपीआर आपातकालीन गाइड। छाती के बीच में 100 से 120 प्रति मिनट की गति से जोर से दबाएं। हर 30 दबाव के बाद 2 बार सांस दें।',
        'te': 'సిపిఆర్ అత్యవసర మార్గదర్శకం. ఛాతీ మధ్యలో నిమిషానికి 100 నుండి 120 సార్లు వేగంగా మరియు బలంగా నొక్కండి. ప్రతి 30 ప్రెస్‌ల తర్వాత 2 రెస్క్యూ శ్వಾసలను ఇవ్వండి.',
        'ta': 'சிபிஆர் அவசர வழிகாட்டி. மார்பின் நடுவில் நிமிடத்திற்கு 100 முதல் 120 முறை வேகமாகவும் அழுத்தமாகவும் அழுத்தவும். ஒவ்வொரு 30 அழுத்தங்களுக்கும் 2 முறை சுவாசம் கொடுக்கவும்.',
        'kn': 'ಸಿಪಿಆರ್ ತುರ್ತು ಮಾರ್ಗದರ್ಶಿ. ಎದೆಯ ಮಧ್ಯಭಾಗದಲ್ಲಿ ನಿಮಿಷಕ್ಕೆ 100 ರಿಂದ 120 ಬಾರಿ ಬಲವಾಗಿ ಮತ್ತು ವೇಗವಾಗಿ ಒತ್ತಿರಿ. ಪ್ರತಿ 30 ಒತ್ತಡಗಳ ನಂತರ 2 ಬಾರಿ ಉಸಿರಾಟ ನೀಡಿ.'
      },
      'pregnancy_emergency': {
        'en': 'Pregnancy emergency. Lay mother on her left side immediately. Keep calm and warm. Call ASHA worker and ambulance. Do not insert anything into birth canal.',
        'hi': 'गर्भावस्था आपातकाल। गर्भवती महिला को तुरंत बाईं करवट लिटाएं। शांत रखें। आशा कार्यकर्ता और एम्बुलेंस को तुरंत बुलाएं।',
        'te': 'గర్భధారణ అత్యవసర పరిస్థితి. వెంటనే తల్లిని ఎడమ వైపుకు తిప్పి పడుకోబెట్టండి. ప్రశాంతంగా ఉంచండి. ఆశా కార్యకర్త మరియు అంబులెన్స్ పిలవండి.',
        'ta': 'கர்ப்பகால அவசரநிலை. உடனடியாக தாயை இடது பக்கமாக படுக்க வைக்கவும். அமைதியாக வைத்திருங்கள். ஆஷா பணியாளர் மற்றும் ஆம்புலன்ஸை அழைக்கவும்.',
        'kn': 'ಗರ್ಭಾವಸ್ಥೆಯ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ತಕ್ಷಣ ತಾಯಿಯನ್ನು ಎಡಭಾಗಕ್ಕೆ ತಿರುಗಿಸಿ ಮಲಗಿಸಿ. ಶಾಂತರಾಗಿರಿ. ಆಶಾ ಕಾರ್ಯಕರ್ತೆ ಮತ್ತು ಆಂಬ್ಯುಲೆನ್ಸ್ ಕರೆಯಿರಿ.'
      },
      'bleeding': {
        'en': 'Severe bleeding emergency. Apply direct firm pressure on wound with clean cloth. Elevate injured limb above heart level. Do not remove soaked cloths, add more layers.',
        'hi': 'गंभीर रक्तस्राव आपातकाल। साफ कपड़े से घाव पर सीधा और मजबूत दबाव डालें। घायल अंग को दिल से ऊपर उठाएं। कपड़े को न हटाएं, ऊपर से और कपड़ा लगाएं।',
        'te': 'తీవ్రమైన రక్తస్రావం అత్యవసర పరిస్థితి. శుభ్రమైన గుడ్డతో గాయంపై గట్టిగా నొక్కండి. గాయపడిన భాగాన్ని గుండె కంటే పైకి ఎత్తండి. తడిసిన గుడ్డను తీయకండి, పైన మరిన్ని పొరలు వేయండి.',
        'ta': 'கடுமையான இரத்தப்போக்கு அவசரநிலை. சுத்தமான துணியால் காயத்தின் மீது நேரடியாக அழுத்தம் கொடுக்கவும். காயம் பட்ட பகுதியை இதயத்திற்கு மேலே உயர்த்தவும்.',
        'kn': 'ತೀವ್ರ ರಕ್ತಸ್ರಾವ ತುರ್ತು ಪರಿಸ್ಥಿತಿ. ಸ್ವಚ್ಛವಾದ ಬಟ್ಟೆಯಿಂದ ಗಾಯದ ಮೇಲೆ ನೇರವಾಗಿ ಒತ್ತಡ ಹಾಕಿ. ಗಾಯಗೊಂಡ ಭಾಗವನ್ನು ಹೃದಯದ ಮಟ್ಟಕ್ಕಿಂತ ಮೇಲೆತ್ತಿ.'
      }
    };

    if (translations.containsKey(id)) {
      return translations[id]?['en'] ?? '';
    }
    return '';
  }
}
