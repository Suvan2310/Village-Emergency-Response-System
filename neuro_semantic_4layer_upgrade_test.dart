import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/triage/neuro_semantic_vector_engine.dart';
import 'package:smart_rural_emergency/features/chat/semantic_chat_screen.dart';

void main() {
  final engine = NeuroSemanticVectorEngine.instance;

  group('Layer 1: Out-of-Domain (OOD) & Conversational Gate Tests', () {
    test('Intercepts short strings ("jk", "nb", short strings < 4 chars) before vector evaluation', () {
      final resJk = engine.matchEmergencyQuery('jk');
      expect(resJk.isOutOfDomain, isTrue);
      expect(resJk.isHighConfidence, isFalse);
      expect(resJk.conversationalFallback, isNotNull);
      expect(resJk.conversationalFallback, contains("didn't quite catch that"));
      expect(resJk.badgeText, contains('Conversational / Out-of-Domain'));

      final resNb = engine.matchEmergencyQuery('nb');
      expect(resNb.isOutOfDomain, isTrue);

      final resA = engine.matchEmergencyQuery('a');
      expect(resA.isOutOfDomain, isTrue);
    });

    test('Intercepts bot identity questions ("what is your name", "who are you")', () {
      final resName = engine.matchEmergencyQuery('what is your name');
      expect(resName.isOutOfDomain, isTrue);
      expect(resName.conversationalFallback, contains('I am NeuroSymptom AI'));
      expect(resName.badgeText, contains('Conversational / Out-of-Domain'));

      final resWho = engine.matchEmergencyQuery('who are you');
      expect(resWho.isOutOfDomain, isTrue);
      expect(resWho.conversationalFallback, contains('NeuroSymptom AI'));
    });

    test('Intercepts casual greetings and chit-chat ("hello", "how are you", "good morning")', () {
      final resHello = engine.matchEmergencyQuery('hello');
      expect(resHello.isOutOfDomain, isTrue);
      expect(resHello.conversationalFallback, contains('Hello! I am NeuroSymptom AI'));

      final resMorning = engine.matchEmergencyQuery('good morning');
      expect(resMorning.isOutOfDomain, isTrue);

      final resHow = engine.matchEmergencyQuery('how are you');
      expect(resHow.isOutOfDomain, isTrue);
    });

    test('Intercepts keyboard spam and non-words ("aaaaa", "asdfghjkl", "qwerty")', () {
      final resSpam1 = engine.matchEmergencyQuery('aaaaa');
      expect(resSpam1.isOutOfDomain, isTrue);
      expect(resSpam1.conversationalFallback, contains('accidental key press'));

      final resSpam2 = engine.matchEmergencyQuery('asdfghjkl');
      expect(resSpam2.isOutOfDomain, isTrue);
    });

    test('Does NOT intercept queries containing real clinical/medical symptoms even if accompanied by greeting', () {
      final res = engine.matchEmergencyQuery('hello, the patient is slumped forward with cold sweat');
      expect(res.isOutOfDomain, isFalse);
      expect(res.category.id, equals('heart_attack'));
      expect(res.matchPercentage, greaterThanOrEqualTo(60.0));
    });
  });

  group('Layer 2: Multi-Layered Reference Vectors for All 9 Categories', () {
    test('Layer A (Clinical Nomenclature): Textbook terms map to correct categories', () {
      // Hyperthermia -> Heat Stroke
      final heatRes = engine.matchEmergencyQuery('severe hyperthermia with core temperature elevation');
      expect(heatRes.category.id, equals('heat_stroke'));

      // Envenomation -> Snake Bite
      final snakeRes = engine.matchEmergencyQuery('ophidian envenomation with coagulopathy');
      expect(snakeRes.category.id, equals('snake_bite'));

      // Ventricular fibrillation -> Cardiac
      final cardiacRes = engine.matchEmergencyQuery('ventricular fibrillation and myocardial infarction');
      expect(cardiacRes.category.id, equals('heart_attack'));

      // Organophosphate -> Poisoning
      final poisonRes = engine.matchEmergencyQuery('organophosphate toxicosis with cholinergic crisis');
      expect(poisonRes.category.id, equals('poisoning'));

      // Compound fracture -> Fracture
      final fractureRes = engine.matchEmergencyQuery('compound fracture with periosteal bone trauma');
      expect(fractureRes.category.id, equals('fracture'));

      // Arterial hemorrhage -> Bleeding
      final bleedRes = engine.matchEmergencyQuery('arterial hemorrhage with profuse exsanguination');
      expect(bleedRes.category.id, equals('bleeding'));

      // Status asthmaticus -> Respiratory
      final respRes = engine.matchEmergencyQuery('status asthmaticus with acute bronchospasm and stridor');
      expect(respRes.category.id, equals('respiratory_distress'));

      // Full thickness thermal burn -> Burns
      final burnRes = engine.matchEmergencyQuery('full thickness thermal burn with deep coagulative necrosis');
      expect(burnRes.category.id, equals('burns'));

      // Cerebrovascular accident -> Neurology/Stroke
      final strokeRes = engine.matchEmergencyQuery('cerebrovascular accident with hemiplegia and facial palsy');
      expect(strokeRes.category.id == 'neurology' || strokeRes.category.id == 'stroke', isTrue);
    });

    test('Layer B (Environmental / Situational): Real-world contexts resolve accurately', () {
      // Blazing noon sun -> Heat Stroke
      final sunRes = engine.matchEmergencyQuery('collapsed under blazing noon sun in crop field');
      expect(sunRes.category.id, equals('heat_stroke'));

      // Deep grass / paddy field -> Snake Bite
      final grassRes = engine.matchEmergencyQuery('bit by something in deep grass while walking in paddy field');
      expect(grassRes.category.id, equals('snake_bite'));

      // Hot machinery / oven contact -> Burns
      final machRes = engine.matchEmergencyQuery('hand touched hot machinery and metal exhaust pipe');
      expect(machRes.category.id, equals('burns'));

      // Vehicle impact / tractor rollover -> Fracture
      final impactRes = engine.matchEmergencyQuery('tractor rollover impact with severe bone displacement');
      expect(impactRes.category.id, equals('fracture'));

      // Pesticide crop spraying -> Poisoning
      final cropRes = engine.matchEmergencyQuery('inhaled fumes during agricultural crop spraying');
      expect(cropRes.category.id, equals('poisoning'));
    });

    test('Layer C (Behavioral / Non-Verbal): Physical manifestations resolve accurately', () {
      // Staggering sideways + muttering nonsense -> Heat Stroke
      final ataxiaRes = engine.matchEmergencyQuery('staggering sideways and muttering nonsense in blazing sun');
      expect(ataxiaRes.category.id, equals('heat_stroke'));

      // Slumped posture + cold diaphoresis -> Cardiac
      final slumpRes = engine.matchEmergencyQuery('slumped posture with cold diaphoresis clutching chest');
      expect(slumpRes.category.id, equals('heart_attack'));

      // Frothing saliva -> Poisoning
      final frothRes = engine.matchEmergencyQuery('drooling excessive saliva with white frothing at mouth');
      expect(frothRes.category.id, equals('poisoning'));

      // Protruding bone visible -> Fracture
      final boneRes = engine.matchEmergencyQuery('jagged bone piercing through skin at unnatural angle');
      expect(boneRes.category.id, equals('fracture'));

      // Face drooping on one side -> Neurology/Stroke
      final faceRes = engine.matchEmergencyQuery('face drooping on one side with arm weakness');
      expect(faceRes.category.id == 'neurology' || faceRes.category.id == 'stroke', isTrue);
    });
  });

  group('Layer 3: Rule-Based Cross-Bleeding Correction Matrix Tests', () {
    test('Rule 1: Motor ataxia + thermal cues in blazing sun resolves exclusively to Heat Stroke (NOT Bone Fracture or Neurology)', () {
      final res = engine.matchEmergencyQuery('staggering sideways with motor ataxia in blazing noon sun');
      expect(res.category.id, equals('heat_stroke'));
      expect(res.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(res.isHighConfidence, isTrue);

      // Verify Bone Fracture and Neurology are not falsely top ranked
      expect(res.allRankedCategories.first.categoryId, equals('heat_stroke'));
      final fractureRank = res.allRankedCategories.indexWhere((c) => c.categoryId == 'fracture');
      expect(fractureRank, greaterThan(0));
    });

    test('Rule 2: Leathery skin and hot metal bar resolves to Burns, penalizing Cardiac', () {
      final res = engine.matchEmergencyQuery('greyish-white skin like leather after touching hot metal bar');
      expect(res.category.id, equals('burns'));
      expect(res.allRankedCategories.first.categoryId, equals('burns'));
    });

    test('Rule 3: Scaly creature with ptosis and blurred vision resolves to Snake Bite, penalizing Stroke', () {
      final res = engine.matchEmergencyQuery('scaly reptile in tall grass with heavy drooping eyelids');
      expect(res.category.id, equals('snake_bite'));
      expect(res.allRankedCategories.first.categoryId, equals('snake_bite'));
    });

    test('Rule 4: Crop pesticide swallowed with frothing resolves to Poisoning, penalizing Cardiac/CPR', () {
      final res = engine.matchEmergencyQuery('swallowed farm pesticide crop spray, frothing at mouth');
      expect(res.category.id, equals('poisoning'));
      expect(res.allRankedCategories.first.categoryId, equals('poisoning'));
    });

    test('Rule 5: Arterial spurting blood without bone deformity resolves to Bleeding, penalizing Fracture', () {
      final res = engine.matchEmergencyQuery('spurting bright red arterial blood from deep arm laceration');
      expect(res.category.id, equals('bleeding'));
      expect(res.allRankedCategories.first.categoryId, equals('bleeding'));
    });

    test('Rule 6: Focal FAST signs (face droop, crooked smile) without thermal cues resolve to Neurology', () {
      final res = engine.matchEmergencyQuery('facial droop and crooked smile with slurred speech');
      expect(res.category.id == 'neurology' || res.category.id == 'stroke', isTrue);
    });

    test('Rule 7: Anhidrosis (stopped sweating) in hot sun resolves to Heat Stroke, penalizing High Fever', () {
      final res = engine.matchEmergencyQuery('stopped sweating in hot sun with skin like oven');
      expect(res.category.id, equals('heat_stroke'));
      final feverRank = res.allRankedCategories.indexWhere((c) => c.categoryId == 'high_fever');
      expect(feverRank, greaterThan(0));
    });
  });

  group('Layer 4: Top-K Ranked Multi-Match & Confidence UI Logic Tests', () {
    test('High confidence match (>=60%) provides Green badge and high confidence flags', () {
      final res = engine.matchEmergencyQuery('slumped forward with a cold sweat');
      expect(res.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(res.isHighConfidence, isTrue);
      expect(res.isLowConfidence, isFalse);
      expect(res.badgeText, contains('🎯 High Semantic Match'));
      expect(res.isOutOfDomain, isFalse);
      expect(res.topRankedMatches.length, equals(3));
    });

    test('Low confidence match (35% to 59%) provides Top-3 Ranked candidates and warning badge', () {
      final res = engine.matchEmergencyQuery('just feeling a little bit uneasy and tired');
      expect(res.matchPercentage, greaterThanOrEqualTo(35.0));
      expect(res.matchPercentage, lessThan(60.0));
      expect(res.isHighConfidence, isFalse);
      expect(res.isLowConfidence, isTrue);
      expect(res.isOutOfDomain, isFalse);
      expect(res.badgeText, contains('⚠️ Low Confidence Match'));
      expect(res.warningFlag, contains('Low Confidence Match — Please verify symptoms manually'));

      // Top 3 ranked candidates must be populated with ranks 1, 2, 3
      expect(res.topRankedMatches.length, equals(3));
      expect(res.topRankedMatches[0].rank, equals(1));
      expect(res.topRankedMatches[1].rank, equals(2));
      expect(res.topRankedMatches[2].rank, equals(3));

      // Must be sorted descending
      expect(res.topRankedMatches[0].similarity, greaterThanOrEqualTo(res.topRankedMatches[1].similarity));
      expect(res.topRankedMatches[1].similarity, greaterThanOrEqualTo(res.topRankedMatches[2].similarity));
    });

    test('Sub-35% score triggers OOD conversational fallback', () {
      // Non-medical concept that yields sub-35% similarity
      final res = engine.matchEmergencyQuery('quantum physics equations');
      expect(res.matchPercentage, lessThan(35.0));
      expect(res.isOutOfDomain, isTrue);
      expect(res.conversationalFallback, contains("couldn't detect clear emergency or medical symptoms"));
      expect(res.badgeText, contains('Conversational / Out-of-Domain'));
    });
  });

  group('SemanticChatScreen Widget Integration Tests for 4-Layer Architecture', () {
    testWidgets('Entering conversational OOD input ("what is your name") renders OOD Assistant Card', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      final inputField = find.byType(TextField);
      await tester.enterText(inputField, 'what is your name');
      final sendBtn = find.byIcon(Icons.send_rounded);
      await tester.tap(sendBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Should render OOD Assistant card with conversational assistant badge
      expect(find.textContaining('Conversational Assistant (OOD Filter)'), findsOneWidget);
      expect(find.textContaining('Hello! I am NeuroSymptom AI'), findsOneWidget);
      expect(find.text('Call 108 Emergency Ambulance'), findsOneWidget);
    });

    testWidgets('Entering short spam ("jk") renders short-input guidance card', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      final inputField = find.byType(TextField);
      await tester.enterText(inputField, 'jk');
      final sendBtn = find.byIcon(Icons.send_rounded);
      await tester.tap(sendBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.textContaining("didn't quite catch that"), findsOneWidget);
      expect(find.textContaining('Conversational Assistant (OOD Filter)'), findsOneWidget);
    });

    testWidgets('Entering 35-59% query renders Top 3 Ranked Differential Triage UI card with #1, #2, #3 badges', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SemanticChatScreen(),
        ),
      );

      final inputField = find.byType(TextField);
      await tester.enterText(inputField, 'just feeling a bit tired today');
      final sendBtn = find.byIcon(Icons.send_rounded);
      await tester.tap(sendBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Should render Low Confidence Warning badge
      expect(find.textContaining('Low Confidence Match — Please verify symptoms manually'), findsOneWidget);

      // Should render Top 3 Differential card
      expect(find.text('TOP 3 RANKED MATCHES (DIFFERENTIAL TRIAGE)'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
      expect(find.text('#3'), findsOneWidget);
      expect(find.text('Guide'), findsWidgets);
    });
  });
}
