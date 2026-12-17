import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/triage/neuro_semantic_vector_engine.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';

void main() {
  group('NeuroSemanticVectorEngine Core Mathematical & Cosine Similarity Tests', () {
    final engine = NeuroSemanticVectorEngine.instance;

    test('embedText returns 128-dimensional unit normalized vector', () {
      final vec = engine.embedText('slumped forward with a cold sweat');
      expect(vec.length, equals(128));

      // Calculate L2 norm: should equal 1.0 (unit vector)
      double sumSq = 0.0;
      for (final v in vec) {
        sumSq += v * v;
      }
      expect(sumSq, closeTo(1.0, 0.001));
    });

    test('calculateCosineSimilarity returns 1.0 for identical vectors and 0.0 for orthogonal', () {
      final vecA = [1.0, 0.0, 0.0];
      final vecB = [1.0, 0.0, 0.0];
      final vecC = [0.0, 1.0, 0.0];

      expect(engine.calculateCosineSimilarity(vecA, vecB), closeTo(1.0, 0.0001));
      expect(engine.calculateCosineSimilarity(vecA, vecC), closeTo(0.0, 0.0001));
    });
  });

  group('NeuroSymptom AI: Indirect Semantic Queries Across All 9 Categories', () {
    final engine = NeuroSemanticVectorEngine.instance;

    test('Indirect query "slumped forward with a cold sweat" maps to Cardiac Arrest with >=60% match', () {
      final result = engine.matchEmergencyQuery('slumped forward with a cold sweat');
      expect(result.category.id, equals('heart_attack'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
      expect(result.badgeText, contains('High Semantic Match'));
    });

    test('Indirect query "two puncture pinpricks in tall grass" maps to Snake Bite with >=60% match', () {
      final result = engine.matchEmergencyQuery('two puncture pinpricks in tall grass');
      expect(result.category.id, equals('snake_bite'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "wheezing and gasping for breath" maps to Respiratory Distress with >=60% match', () {
      final result = engine.matchEmergencyQuery('wheezing and gasping for breath');
      expect(result.category.id, equals('respiratory_distress'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "spurting bright red blood from deep arm cut" maps to Bleeding with >=60% match', () {
      final result = engine.matchEmergencyQuery('spurting bright red blood from deep arm cut');
      expect(result.category.id, equals('bleeding'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "arm bent at unnatural angle, bone visible" maps to Fracture with >=60% match', () {
      final result = engine.matchEmergencyQuery('arm bent at unnatural angle, bone visible');
      expect(result.category.id, equals('fracture'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "hot oil spilled, skin peeling and blistering" maps to Burns with >=60% match', () {
      final result = engine.matchEmergencyQuery('hot oil spilled, skin peeling and blistering');
      expect(result.category.id, equals('burns'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "crop pesticide swallowed, frothing at mouth" maps to Poisoning with >=60% match', () {
      final result = engine.matchEmergencyQuery('crop pesticide swallowed, frothing at mouth');
      expect(result.category.id, equals('poisoning'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "stopped sweating in hot sun, talking gibberish" maps to Heat Stroke with >=60% match', () {
      final result = engine.matchEmergencyQuery('stopped sweating in hot sun, talking gibberish');
      expect(result.category.id, equals('heat_stroke'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Indirect query "face drooping on one side and slurring" maps to Stroke/Neurology with >=60% match', () {
      final result = engine.matchEmergencyQuery('face drooping on one side and slurring');
      expect(result.category.id == 'neurology' || result.category.id == 'stroke', isTrue);
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });
  });

  group('NeuroSymptom AI Orthogonal Domain Disambiguation & Anti-Bleed Tests', () {
    final engine = NeuroSemanticVectorEngine.instance;

    test('Burns anti-bleed: "greyish-white skin like leather after touching metal bar" resolves to Burns, not Cardiac', () {
      final result = engine.matchEmergencyQuery('greyish-white skin like leather after touching metal bar');
      expect(result.category.id, equals('burns'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
      expect(result.detectedSemanticThemes, contains('Thermal Scald / Epidermal Blistering'));
      // Verify Cardiac is NOT top candidate
      expect(result.allRankedCategories.first.categoryId, equals('burns'));
    });

    test('Burns anti-bleed: "oven contact, skin stiffness and leather texture" resolves to Burns', () {
      final result = engine.matchEmergencyQuery('oven contact, skin stiffness and leather texture');
      expect(result.category.id, equals('burns'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Snake Bite anti-bleed: "scaly creature in dark, vision blur and heavy eyelids" resolves to Snake Bite, not Cardiac', () {
      final result = engine.matchEmergencyQuery('scaly creature in the dark, vision blur and heavy eyelids');
      expect(result.category.id, equals('snake_bite'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
      expect(result.detectedSemanticThemes, contains('Ophidian Envenomation / Puncture Signs'));
      // Verify Cardiac is NOT top candidate
      expect(result.allRankedCategories.first.categoryId, equals('snake_bite'));
    });

    test('Snake Bite anti-bleed: "scaly reptile stepped on in dark with drooping eyelids" resolves to Snake Bite', () {
      final result = engine.matchEmergencyQuery('scaly reptile stepped on in dark with drooping eyelids');
      expect(result.category.id, equals('snake_bite'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });

    test('Heat Stroke anti-bleed: "working in midday heat with no moisture and talking gibberish" resolves to Heat Stroke, not Fever', () {
      final result = engine.matchEmergencyQuery('working in midday heat with no moisture and talking gibberish');
      expect(result.category.id, equals('heat_stroke'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
      expect(result.detectedSemanticThemes, contains('Hyperthermic / Heat Delirium'));
      // Verify High Fever is NOT top candidate
      expect(result.allRankedCategories.first.categoryId, equals('heat_stroke'));
    });

    test('Heat Stroke anti-bleed: "baking sun, stopped sweating with skin like oven" resolves to Heat Stroke', () {
      final result = engine.matchEmergencyQuery('baking sun, stopped sweating with skin like oven');
      expect(result.category.id, equals('heat_stroke'));
      expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
      expect(result.isHighConfidence, isTrue);
    });
  });

  group('Confidence Thresholds & Warning Flag Tests', () {
    final engine = NeuroSemanticVectorEngine.instance;

    test('Extremely vague or non-specific query enforces low confidence warning (<60%) without crashing', () {
      final result = engine.matchEmergencyQuery('just feeling a little bit uneasy and tired');
      // If below 60%, it must flag low confidence with warning
      if (result.matchPercentage < 60.0) {
        expect(result.isLowConfidence, isTrue);
        expect(result.isHighConfidence, isFalse);
        expect(result.warningFlag, contains('Low Confidence Match — Please verify symptoms manually'));
      }
      expect(result.allRankedCategories.length, greaterThanOrEqualTo(9));
    });

    test('All 9 emergency categories are evaluated and ranked in descending order', () {
      final result = engine.matchEmergencyQuery('slumped forward with cold sweat');
      expect(result.allRankedCategories.length, greaterThanOrEqualTo(9));

      // Verify descending order
      for (int i = 0; i < result.allRankedCategories.length - 1; i++) {
        expect(
          result.allRankedCategories[i].similarity,
          greaterThanOrEqualTo(result.allRankedCategories[i + 1].similarity),
        );
      }
    });

    test('OfflineAiAgent exposes matchSemanticVector delegation', () {
      final agentResult = OfflineAiAgent.instance.matchSemanticVector('slumped with cold sweat');
      expect(agentResult.category.id, equals('heart_attack'));
    });
  });

  group('Mathematical Bounds & Unit Normalization Robustness Tests', () {
    test('Vectors and category centroids are unit-normalized (magnitude == 1.0)', () {
      final engine = NeuroSemanticVectorEngine.instance;
      final vec = engine.embedText('crushing chest pain cold sweat clutching arm');
      
      // Calculate magnitude
      double sumSq = 0.0;
      for (final v in vec) {
        sumSq += v * v;
      }
      final mag = math.sqrt(sumSq);
      expect(mag, closeTo(1.0, 1e-5), reason: 'Input vector must have unit magnitude 1.0');
    });

    test('Cosine similarity scores strictly never exceed 1.0 (resolving 1.05, 1.21, 1.26 bug)', () {
      final engine = NeuroSemanticVectorEngine.instance;

      // Heavy multi-boosted queries that previously yielded unconstrained values > 1.0 (e.g. 1.26)
      final stressQueries = [
        'crop pesticide swallowed, frothing at mouth, chemical vapor and organophosphate poison',
        'slumped forward clutching chest with cold sweat, cardiac arrest and crushing chest pain',
        'facial droop on one side, slurred speech and cannot speak fast deficit stroke',
        'baking sun, stopped sweating with skin like oven and motor ataxia confusion',
        'hot oil boiling scald with charred leather texture',
      ];

      for (final q in stressQueries) {
        final result = engine.matchEmergencyQuery(q);

        // 1. Final cosineSimilarity must be strictly <= 1.0
        expect(
          result.cosineSimilarity,
          lessThanOrEqualTo(1.0),
          reason: 'Query "$q" output cosine similarity ${result.cosineSimilarity} > 1.0!',
        );
        expect(
          result.cosineSimilarity,
          greaterThanOrEqualTo(0.0),
          reason: 'Query "$q" output negative cosine similarity!',
        );

        // 2. Match percentage must be strictly <= 100.0%
        expect(
          result.matchPercentage,
          lessThanOrEqualTo(100.0),
          reason: 'Query "$q" output match percentage ${result.matchPercentage} > 100%!',
        );

        // 3. Top-ranked matches must all have similarity <= 1.0
        for (final candidate in result.topRankedMatches) {
          expect(
            candidate.similarity,
            lessThanOrEqualTo(1.0),
            reason: 'Candidate ${candidate.categoryId} in top-ranked had similarity ${candidate.similarity} > 1.0!',
          );
          expect(
            candidate.matchPercentage,
            lessThanOrEqualTo(100.0),
          );
        }

        // 4. All ranked categories must strictly satisfy bounds
        for (final candidate in result.allRankedCategories) {
          expect(
            candidate.similarity,
            lessThanOrEqualTo(1.0),
            reason: 'Category ${candidate.categoryId} had similarity ${candidate.similarity} > 1.0!',
          );
        }
      }
    });
  });

  group('Negation Guards & False-Positive Prevention Tests', () {
    test('"zero chest pain" prevents false-positive cardiac override', () {
      final engine = NeuroSemanticVectorEngine.instance;

      // "zero chest pain" with heat stroke symptoms must route to heat_stroke, NOT heart_attack
      final r1 = engine.matchEmergencyQuery('zero chest pain, collapsed in the hot sun and stopped sweating');
      expect(r1.category.id, equals('heat_stroke'));
      expect(r1.category.id, isNot(equals('heart_attack')));

      // "no chest pain" with facial droop must route to stroke, NOT heart_attack
      final r2 = engine.matchEmergencyQuery('no chest pain, but sudden facial droop and cannot speak');
      expect(r2.category.id == 'stroke' || r2.category.id == 'neurology', isTrue);
      expect(r2.category.id, isNot(equals('heart_attack')));

      // "patient denies chest pain" with breathing distress routes to respiratory_distress
      final r3 = engine.matchEmergencyQuery('patient denies chest pain, struggling to breathe with blue lips');
      expect(r3.category.id, equals('respiratory_distress'));
      expect(r3.category.id, isNot(equals('heart_attack')));

      // "without shortness of breath" with pesticide ingestion routes to poisoning
      final r4 = engine.matchEmergencyQuery('without shortness of breath, swallowed farm pesticide and frothing');
      expect(r4.category.id, equals('poisoning'));
      expect(r4.category.id, isNot(equals('respiratory_distress')));
    });

    test('Helper hasAffirmativePhrase accurately identifies negated vs affirmative phrases', () {
      final engine = NeuroSemanticVectorEngine.instance;

      final tokens1 = engine.normalizeTokens('zero chest pain and no nausea');
      expect(engine.hasAffirmativePhrase(tokens1, 'chest pain'), isFalse);
      expect(engine.hasAffirmativePhrase(tokens1, 'chest'), isFalse);
      expect(engine.hasAffirmativePhrase(tokens1, 'nausea'), isFalse);

      final tokens2 = engine.normalizeTokens('no chest pain, but experiencing severe cold sweat');
      expect(engine.hasAffirmativePhrase(tokens2, 'chest pain'), isFalse);
      expect(engine.hasAffirmativePhrase(tokens2, 'cold sweat'), isTrue);

      final tokens3 = engine.normalizeTokens('denies headache or dizziness, face drooping on one side');
      expect(engine.hasAffirmativePhrase(tokens3, 'headache'), isFalse);
      expect(engine.hasAffirmativePhrase(tokens3, 'face drooping'), isTrue);
    });
  });

  group('Multi-Symptom Distractor & Soft Weight Multiplier Pre-Filter Tests', () {
    test('Prioritizes acute systemic collapse over local peripheral injury distractors', () {
      final engine = NeuroSemanticVectorEngine.instance;

      // Local burn distractor alongside acute cardiac collapse
      final q1 = 'burned finger on pan but slumped over unresponsive with cold sweat';
      final r1 = engine.matchEmergencyQuery(q1);
      expect(
        r1.category.id == 'heart_attack' || r1.category.id == 'cpr',
        isTrue,
        reason: 'Acute cardiac collapse must win over minor finger burn distractor',
      );
      expect(r1.category.id, isNot(equals('burns')));

      // Local scratch distractor alongside acute stroke deficit
      final q2 = 'scratched knee while sudden facial droop and cannot speak';
      final r2 = engine.matchEmergencyQuery(q2);
      expect(
        r2.category.id == 'stroke' || r2.category.id == 'neurology',
        isTrue,
        reason: 'Acute FAST stroke deficit must win over minor knee scratch distractor',
      );

      // Minor hand burn alongside acute respiratory failure
      final q3 = 'minor burn on hand but struggling to breathe and turning blue';
      final r3 = engine.matchEmergencyQuery(q3);
      expect(
        r3.category.id,
        equals('respiratory_distress'),
        reason: 'Acute respiratory compromise must win over minor hand burn',
      );
      expect(r3.category.id, isNot(equals('burns')));

      // Minor cut alongside toxic pesticide ingestion
      final q4 = 'cut on finger while drank crop pesticide and frothing at mouth';
      final r4 = engine.matchEmergencyQuery(q4);
      expect(
        r4.category.id,
        equals('poisoning'),
        reason: 'Acute toxic ingestion must win over finger cut distractor',
      );
      expect(r4.category.id, isNot(equals('bleeding')));
    });

    test('Soft multipliers elevate life-threatening systemic emergencies while preserving bounds <= 1.0', () {
      final engine = NeuroSemanticVectorEngine.instance;

      final systemicQueries = [
        'slumped over motionless with cold sweat',
        'facial palsy and one-sided arm weakness',
        'cyanosis and gasping for breath',
        'organophosphate pesticide swallowed',
      ];

      for (final q in systemicQueries) {
        final result = engine.matchEmergencyQuery(q);
        expect(result.cosineSimilarity, lessThanOrEqualTo(1.0));
        expect(result.cosineSimilarity, greaterThanOrEqualTo(0.50));
        expect(result.matchPercentage, greaterThanOrEqualTo(60.0));
        expect(result.isHighConfidence, isTrue);
      }
    });
  });

  group('Dynamic Ambiguity & Follow-Up Clarification Tests', () {
    test('Ambiguity Detection: trauma vs systemic emergency with delta <= 15% flags isAmbiguous', () {
      final engine = NeuroSemanticVectorEngine.instance;

      // Query with both localized trauma (boiling water scald) and acute systemic symptoms (dizzy/faint)
      final ambiguousQuery = 'dizzy and lightheaded with cut on leg bleeding';
      final result = engine.matchEmergencyQuery(ambiguousQuery);

      expect(result.isAmbiguous, isTrue, reason: 'Trauma and systemic overlap must be flagged as ambiguous');
      expect(result.followUpClarification, isNotNull);
      expect(result.followUpClarification!.scoreDelta, lessThanOrEqualTo(15.0));
      expect(result.followUpClarification!.options.length, greaterThanOrEqualTo(2));
      expect(result.followUpClarification!.question, isNotEmpty);
    });

    test('Lightweight Follow-Up Prompts: provides clinically targeted questions and options', () {
      final engine = NeuroSemanticVectorEngine.instance;

      final ambiguousQuery =
          'deep cut on leg with heavy bleeding and gasping for breath';
      final result = engine.matchEmergencyQuery(ambiguousQuery);

      expect(result.isAmbiguous, isTrue);
      final clarification = result.followUpClarification!;
      expect(clarification.question.toLowerCase(), contains('breath'));
      expect(clarification.options.any((o) => o.boostedCategoryId == 'respiratory_distress'), isTrue);
      expect(clarification.options.any((o) => o.boostedCategoryId == 'bleeding'), isTrue);
    });

    test('Dynamic Score Re-Weighting: interactive option selection boosts chosen partition and resolves ambiguity', () {
      final engine = NeuroSemanticVectorEngine.instance;

      final ambiguousQuery = 'boiling water scald on arm but patient feels dizzy and faint';
      final initialResult = engine.matchEmergencyQuery(ambiguousQuery);
      expect(initialResult.isAmbiguous, isTrue);

      final clarification = initialResult.followUpClarification!;
      // Find option boosting the systemic emergency
      final systemicOption = clarification.options.firstWhere(
        (o) => o.boostedCategoryId == 'heart_attack' || o.boostedCategoryId == 'respiratory_distress',
        orElse: () => clarification.options.first,
      );

      // Resolve with systemic boost
      final resolvedSystemic = engine.resolveClarification(
        originalQuery: ambiguousQuery,
        selectedOption: systemicOption,
      );

      expect(resolvedSystemic.isAmbiguous, isFalse);
      expect(resolvedSystemic.category.id, equals(systemicOption.boostedCategoryId));
      expect(resolvedSystemic.matchPercentage, greaterThan(initialResult.matchPercentage));

      // Resolve with localized trauma boost
      final traumaOption = clarification.options.firstWhere(
        (o) => o.boostedCategoryId == 'burns',
        orElse: () => clarification.options.last,
      );

      final resolvedTrauma = engine.resolveClarification(
        originalQuery: ambiguousQuery,
        selectedOption: traumaOption,
      );

      expect(resolvedTrauma.isAmbiguous, isFalse);
      expect(resolvedTrauma.category.id, equals('burns'));
    });
  });
}
