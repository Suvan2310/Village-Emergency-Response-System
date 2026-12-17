import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';
import 'package:smart_rural_emergency/core/services/triage/medical_knowledge_base.dart';
import 'package:smart_rural_emergency/core/services/triage/nlp_lite_preprocessor.dart';
import 'package:smart_rural_emergency/core/services/triage/weighted_triage_engine.dart';

void main() {
  group('1. Comprehensive Synonym & Behavioral Dictionary Expansion (No-Overlap Policy)', () {
    final kb = MedicalKnowledgeBase.instance;
    final nineCoreCategoryIds = [
      'heart_attack',
      'snake_bite',
      'respiratory_distress',
      'bleeding',
      'fracture',
      'burns',
      'poisoning',
      'heat_stroke',
      'neurology',
    ];

    test('all 9 core emergency categories exist in knowledge base', () {
      for (final catId in nineCoreCategoryIds) {
        expect(kb.categories.containsKey(catId), isTrue, reason: 'Missing category $catId');
        final cat = kb.categories[catId]!;
        expect(cat.primaryTokens.isNotEmpty, isTrue, reason: '$catId has empty primaryTokens');
        expect(cat.contextualCues.isNotEmpty, isTrue, reason: '$catId has empty contextualCues');
        expect(cat.sensorySigns.isNotEmpty, isTrue, reason: '$catId has empty sensorySigns');
      }
    });

    test('STRICT NO-OVERLAP / MUTUAL EXCLUSION POLICY: Zero overlap between primary token sets', () {
      for (int i = 0; i < nineCoreCategoryIds.length; i++) {
        for (int j = i + 1; j < nineCoreCategoryIds.length; j++) {
          final catA = kb.categories[nineCoreCategoryIds[i]]!;
          final catB = kb.categories[nineCoreCategoryIds[j]]!;

          final intersection = catA.primaryTokens.intersection(catB.primaryTokens);
          expect(
            intersection,
            isEmpty,
            reason: 'Strict No-Overlap Violation between "${catA.id}" and "${catB.id}": $intersection',
          );
        }
      }
    });

    test('High-specificity tokens strictly assigned to one and only one primary category', () {
      // "chemical fumes" strictly in respiratory_distress
      final resp = kb.categories['respiratory_distress']!;
      expect(resp.primaryTokens.contains('chemical fumes'), isTrue);
      for (final id in nineCoreCategoryIds.where((id) => id != 'respiratory_distress')) {
        expect(kb.categories[id]!.primaryTokens.contains('chemical fumes'), isFalse);
      }

      // "cyanosis" strictly in respiratory_distress
      expect(resp.primaryTokens.contains('cyanosis'), isTrue);
      for (final id in nineCoreCategoryIds.where((id) => id != 'respiratory_distress')) {
        expect(kb.categories[id]!.primaryTokens.contains('cyanosis'), isFalse);
      }

      // "blistering" strictly in burns
      final burns = kb.categories['burns']!;
      expect(burns.primaryTokens.contains('blistering'), isTrue);
      for (final id in nineCoreCategoryIds.where((id) => id != 'burns')) {
        expect(kb.categories[id]!.primaryTokens.contains('blistering'), isFalse);
      }

      // "heat delirium" strictly in heat_stroke
      final heat = kb.categories['heat_stroke']!;
      expect(heat.primaryTokens.contains('heat delirium'), isTrue);
      for (final id in nineCoreCategoryIds.where((id) => id != 'heat_stroke')) {
        expect(kb.categories[id]!.primaryTokens.contains('heat delirium'), isFalse);
      }

      // "snake fangs" strictly in snake_bite
      final snake = kb.categories['snake_bite']!;
      expect(snake.primaryTokens.contains('snake fangs'), isTrue);
      for (final id in nineCoreCategoryIds.where((id) => id != 'snake_bite')) {
        expect(kb.categories[id]!.primaryTokens.contains('snake fangs'), isFalse);
      }
    });

    test('NLP-Lite preprocessor expands indirect sensory, behavioral, and environmental tokens', () {
      final nlp = NlpLitePreprocessor.instance;
      expect(nlp.lemmatize('fumes'), equals('fume'));
      expect(nlp.lemmatize('inhalation'), equals('fume'));
      expect(nlp.lemmatize('cyanotic'), equals('cyanosis'));
      expect(nlp.lemmatize('blisters'), equals('blister'));
      expect(nlp.lemmatize('delirious'), equals('delirium'));
      expect(nlp.lemmatize('protruding'), equals('protrusion'));
    });
  });

  group('2. Weighted Multi-Keyword Clustering & True Percentage Match Engine', () {
    final engine = WeightedTriageEngine.instance;

    test('Primary token (3.0) alone achieves >= 60% percentage match', () {
      final result = engine.evaluate('snake bite');
      expect(result.status, equals('matched'));
      expect(result.detectedCategory, equals('snake_bite'));
      expect(result.confidenceScore, greaterThanOrEqualTo(0.60));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Cumulative scoring increases with multi-keyword clusters', () {
      final single = engine.evaluate('broken bone');
      final cluster = engine.evaluate('broken bone in leg after fall from tree and severe pain');

      expect(cluster.confidenceScore, greaterThanOrEqualTo(single.confidenceScore));
      expect(cluster.matchPercentage, greaterThanOrEqualTo(single.matchPercentage));
      expect(cluster.score, greaterThan(single.score));
    });

    test('Indirect contextual phrasing accurately matches category without cloud reliance', () {
      // Snake bite indirect clues: tall grass, two small holes, swelling fast
      final snakeResult = engine.evaluate('walking in tall grass, two small holes on foot and swelling fast');
      expect(snakeResult.detectedCategory, equals('snake_bite'));
      expect(snakeResult.confidenceScore, greaterThanOrEqualTo(0.75));

      // Cardiac indirect clues: elephant on chest, squeezing pressure
      final cardiacResult = engine.evaluate('feels like elephant on chest with squeezing pressure');
      expect(cardiacResult.detectedCategory, equals('heart_attack'));
      expect(cardiacResult.confidenceScore, greaterThanOrEqualTo(0.75));

      // Respiratory indirect clues: chemical fumes and blue lips
      final respResult = engine.evaluate('inhaled chemical fumes and lips turning blue');
      expect(respResult.detectedCategory, equals('respiratory_distress'));
      expect(respResult.confidenceScore, greaterThanOrEqualTo(0.75));
    });
  });

  group('3. Negative Constraints & Disqualifiers', () {
    final engine = WeightedTriageEngine.instance;

    test('Chemical exposure / fumes penalizes & disqualifies burns to ensure respiratory routing', () {
      // When chemical fumes/inhalation are present without thermal fire/boiling contact, burns is disqualified
      final result = engine.evaluate('inhaled chemical fumes while spraying and struggling to breathe');
      expect(result.detectedCategory, equals('respiratory_distress'));
      expect(result.detectedCategory, isNot(equals('burns')));
      expect(result.status, equals('matched'));
    });

    test('Dominant heat/sun exposure disqualifies musculoskeletal/fracture template', () {
      // User collapsed in hot sun without bone injury -> heat stroke, NOT fracture
      final result = engine.evaluate('working in the sun and fields, hot skin, stopped sweating and collapsed');
      expect(result.detectedCategory, equals('heat_stroke'));
      expect(result.detectedCategory, isNot(equals('fracture')));
    });

    test('Focal neurological deficits override and disqualify heat stroke', () {
      // Under hot sun with facial droop -> stroke takes absolute priority
      final result = engine.evaluate('working in hot sun and face drooping suddenly');
      expect(result.detectedCategory, equals('stroke'));
      expect(result.detectedCategory, isNot(equals('heat_stroke')));
    });

    test('Burning chest pain disqualifies burns in favor of cardiac triage', () {
      final result = engine.evaluate('burning chest pain and heavy pressure');
      expect(result.detectedCategory, equals('heart_attack'));
      expect(result.detectedCategory, isNot(equals('burns')));
    });

    test('Primary cardiac red flags strictly override respiratory symptoms to route to heart_attack', () {
      // Clutching chest + shortness of breath + cold sweat -> heart_attack, NOT respiratory_distress
      final clutchingResult = engine.evaluate('patient is clutching chest and struggling to breathe with cold sweat');
      expect(clutchingResult.detectedCategory, equals('heart_attack'));
      expect(clutchingResult.detectedCategory, isNot(equals('respiratory_distress')));
      expect(clutchingResult.isMatched, isTrue);

      // Clutching left arm + difficulty breathing -> heart_attack
      final armResult = engine.evaluate('clutching left arm and shortness of breath');
      expect(armResult.detectedCategory, equals('heart_attack'));
      expect(armResult.detectedCategory, isNot(equals('respiratory_distress')));

      // Dropping objects + cold sweat -> heart_attack
      final dropResult = engine.evaluate('dropping objects suddenly, cold sweat and pressure');
      expect(dropResult.detectedCategory, equals('heart_attack'));

      // Unresponsive + cold sweat + gasping -> heart_attack
      final unresponsiveResult = engine.evaluate('unresponsive slumped in chair with cold sweat and gasping');
      expect(unresponsiveResult.detectedCategory, equals('heart_attack'));
      expect(unresponsiveResult.detectedCategory, isNot(equals('respiratory_distress')));
    });
  });

  group('4. Enforce Best-Match Selection with 60% Confidence Threshold & Warning Badges', () {
    final engine = WeightedTriageEngine.instance;

    test('Always evaluates all 9 categories and returns single highest-scoring match', () {
      final result = engine.evaluate('deep cut wound on arm with spurting blood');
      expect(result.detectedCategory, equals('bleeding'));
      expect(result.isMatched, isTrue);
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.title, contains('Bleeding'));
      expect(result.actions.isNotEmpty, isTrue);
    });

    test('Matches >= 60% display normally with verified response status', () {
      final result = engine.evaluate('severe bone fracture after motorcycle accident');
      expect(result.status, equals('matched'));
      expect(result.confidenceScore, greaterThanOrEqualTo(0.60));
      expect(result.isHighConfidence, isTrue);
      expect(result.isLowConfidence, isFalse);
    });

    test('Generic symptoms with no primary anchor trigger low-confidence / ambiguity badge below 60%', () {
      final result = engine.evaluate('it hurts so bad');
      expect(result.confidenceScore, lessThan(0.60));
      expect(result.isHighConfidence, isFalse);
      expect(result.isAmbiguous, isTrue);
      expect(result.warning, contains('CLINICAL NOTICE'));
    });

    test('TriageResult model cleanly exposes isHighConfidence and isLowConfidence getters', () {
      final highConfResult = OfflineAiAgent.instance.classifySymptom('snake bite')!;
      expect(highConfResult.isHighConfidence, isTrue);
      expect(highConfResult.isLowConfidence, isFalse);

      final lowConfResult = OfflineAiAgent.instance.classifySymptom('it hurts')!;
      expect(lowConfResult.isHighConfidence, isFalse);
      expect(lowConfResult.isLowConfidence, isTrue);
    });
  });

  group('5. SQLite & In-Memory Database Stable First Aid Guides', () {
    final db = DBHelper.instance;

    test('all 5 stable emergency categories seeded and accessible via getMemoryGuide', () {
      final testIds = [
        'heart_attack',
        'snake_bite',
        'cpr',
        'pregnancy_emergency',
        'bleeding',
      ];

      for (final id in testIds) {
        final guide = db.getMemoryGuide(id);
        expect(guide, isNotNull, reason: 'Guide for $id not found in memory store');
        expect(guide!['category'], isNotEmpty);
        expect(guide['title'], isNotEmpty);
        expect(guide['voiceGuidanceText'], isNotEmpty);
      }
    });

    test('searchFirstAid resolves indirect symptoms to correct emergency guides', () async {
      // Indirect snake bite
      final snakeMatches = await db.searchFirstAid('two small holes and fang marks');
      expect(snakeMatches.isNotEmpty, isTrue);
      expect(snakeMatches.first['id'], equals('snake_bite'));

      // Indirect heart attack
      final cardiacMatches = await db.searchFirstAid('clutching left arm and crushing chest pressure');
      expect(cardiacMatches.isNotEmpty, isTrue);
      expect(cardiacMatches.first['id'], equals('heart_attack'));

      // Indirect CPR
      final cprMatches = await db.searchFirstAid('unresponsive not breathing chest compressions');
      expect(cprMatches.isNotEmpty, isTrue);
      expect(cprMatches.first['id'], equals('cpr'));

      // Indirect bleeding
      final bleedMatches = await db.searchFirstAid('deep cut spurting blood apply pressure');
      expect(bleedMatches.isNotEmpty, isTrue);
      expect(bleedMatches.first['id'], equals('bleeding'));

      // Indirect pregnancy
      final pregMatches = await db.searchFirstAid('pregnant woman severe bleeding and abdominal pain');
      expect(pregMatches.isNotEmpty, isTrue);
      expect(pregMatches.first['id'], equals('pregnancy_emergency'));
    });
  });
}
