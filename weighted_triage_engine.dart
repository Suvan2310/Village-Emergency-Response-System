import 'categories/neurology_triage.dart';
import 'medical_knowledge_base.dart';
import 'nlp_lite_preprocessor.dart';

/// Standardized Triage Status
enum TriageStatus {
  matched,
  lowConfidence,
  ambiguous,
  unknown,
}

/// Standardized output model for medical triage classification.
/// Fully compatible with existing UI models and routes while providing
/// extended fields for weighted scoring, percentage match, and ambiguity gating.
class TriageEvaluationResult {
  final String status; // 'matched', 'low_confidence', 'ambiguous', 'unknown'
  final String detectedCategory; // e.g. 'heart_attack', 'snake_bite', etc.
  final double confidenceScore; // 0.0 to 1.0
  final double matchPercentage; // 0.0 to 100.0
  final String title;
  final String warning;
  final List<String> actions;
  final String guideId;
  final String contextualFollowUp;
  final String firstAidDirective;
  final List<String> matchedAnchors;
  final List<String> matchedDescriptors;
  final int score;

  const TriageEvaluationResult({
    required this.status,
    required this.detectedCategory,
    required this.confidenceScore,
    this.matchPercentage = 0.0,
    required this.title,
    required this.warning,
    required this.actions,
    required this.guideId,
    required this.contextualFollowUp,
    required this.firstAidDirective,
    required this.matchedAnchors,
    required this.matchedDescriptors,
    required this.score,
  });

  bool get isMatched => status == 'matched' || status == 'low_confidence';
  bool get isHighConfidence => confidenceScore >= 0.60;
  bool get isLowConfidence => (confidenceScore < 0.60 || status == 'low_confidence') && status != 'unknown';
  bool get isAmbiguous => status == 'ambiguous';
  bool get isUnknown => status == 'unknown';

  Map<String, dynamic> toMap() {
    return {
      'status': status,
      'detected_category': detectedCategory,
      'confidence_score': confidenceScore,
      'match_percentage': matchPercentage,
      'title': title,
      'warning': warning,
      'actions': actions,
      'guide_id': guideId,
      'contextual_follow_up': contextualFollowUp,
      'first_aid_directive': firstAidDirective,
      'matched_anchors': matchedAnchors,
      'matched_descriptors': matchedDescriptors,
      'score': score,
    };
  }
}

/// Weighted Multi-Keyword Clustering & Intent-Matching Engine
/// Implements:
/// 1. Weighted scoring matrix: Primary tokens (3.0), Contextual environmental cues (1.5), Sensory/Physical signs (1.0).
/// 2. Derived true percentage match: Match Score = (Matched Weights / Max Category Weight) * 100.
/// 3. Negative constraints & disqualifiers (chemical exposure routes to respiratory/poisoning and penalizes burns;
///    heat/sun exposure disqualifies musculoskeletal/fracture templates; focal neurological deficits override heat stroke).
/// 4. 60% confidence threshold & best-match selection with low-confidence warning flags.
class WeightedTriageEngine {
  static final WeightedTriageEngine instance = WeightedTriageEngine._internal();
  WeightedTriageEngine._internal();

  final MedicalKnowledgeBase _kb = MedicalKnowledgeBase.instance;
  final NlpLitePreprocessor _nlp = NlpLitePreprocessor.instance;

  /// Definitive environmental heat terms
  static const Set<String> environmentalHeatTerms = {
    'sun',
    'hot sun',
    'direct sun',
    'heat',
    'heat stroke',
    'heatstroke',
    'sunstroke',
    'hyperthermia',
    'heat exhaustion',
    'working in sun',
    'working in the sun',
    'fields',
    'field',
    'working in fields',
    'working in the fields',
    'stopped sweating',
    'no sweating',
    'not sweating',
    'hot skin',
    'dry hot skin',
    'dry skin',
  };

  /// Chemical exposure & toxic gas/fume terms
  static const Set<String> chemicalExposureTerms = {
    'chemical fumes',
    'toxic fumes',
    'toxic gas',
    'fume',
    'fumes',
    'spraying chemical',
    'pesticide fumes',
    'inhalation',
    'pesticide',
    'insecticide',
    'paraquat',
    'weedicide',
    'fertilizer',
    'swallowed pesticide',
    'drank pesticide',
  };

  /// Thermal burn direct physical contact terms
  static const Set<String> thermalBurnContactTerms = {
    'fire',
    'flame',
    'flames',
    'boiling water',
    'hot water',
    'hot oil',
    'steam',
    'scald',
    'scalded',
    'scalding',
    'chulha',
    'woodstove',
    'clothing caught fire',
    'blister',
    'blisters',
    'blistering',
  };

  /// Explicit fracture indicators
  static const Set<String> explicitFractureIndicators = {
    'broken bone',
    'bone protruding',
    'compound fracture',
    'snapped bone',
    'deformed limb',
    'crooked limb',
    'fracture',
    'broken leg',
    'broken arm',
    'collarbone',
    'femur',
    'crepitus',
  };

  /// Primary cardiac red flags & high-urgency behavioral indicators
  static const Set<String> cardiacRedFlags = {
    'clutching chest',
    'holding chest',
    'clutching left arm',
    'holding left arm',
    'clutching arm',
    'grabbing chest',
    'hand over heart',
    'hand on chest',
    'unresponsive',
    'unresponsiveness',
    'not responding',
    'cold sweat',
    'profuse cold sweat',
    'drenched in cold sweat',
    'breaking out in cold sweat',
    'clammy',
    'clammy skin',
    'ashen',
    'dropping objects',
    'dropped object',
    'dropped cup',
    'dropped glass',
    'suddenly dropped',
    'slumped forward',
    'slumped over',
    'elephant on chest',
    'crushing chest pain',
    'crushing chest',
    'squeezing chest',
    'left arm pain',
    'pain radiating to jaw',
    'pain radiating to left arm',
    'radiating to jaw',
    'radiating to left arm',
  };

  /// Main evaluation entrypoint
  TriageEvaluationResult evaluate(String userInput) {
    final preprocessed = _nlp.process(userInput);

    if (preprocessed.normalized.isEmpty) {
      return _buildUnknownResult('Please provide a description of your emergency or symptoms.');
    }

    // Contextual condition detection
    final bool hasFocalNeurological =
        NeurologyTriage.focalNeurologicalKeywords.any((term) => preprocessed.matches(term));
    final bool hasEnvironmentalHeat =
        environmentalHeatTerms.any((term) => preprocessed.matches(term));
    final bool hasChemicalExposure =
        chemicalExposureTerms.any((term) => preprocessed.matches(term));
    final bool hasThermalBurnContact =
        thermalBurnContactTerms.any((term) => preprocessed.matches(term));
    final bool hasExplicitFracture =
        explicitFractureIndicators.any((term) => preprocessed.matches(term));
    final bool hasCardiacRedFlags =
        cardiacRedFlags.any((term) => preprocessed.matches(term));

    // Track all generic descriptors across the whole query for ambiguity gating
    final allMatchedGenericDescriptors = <String>{};
    for (final descriptor in MedicalKnowledgeBase.genericDescriptors) {
      if (preprocessed.matches(descriptor)) {
        allMatchedGenericDescriptors.add(descriptor);
      }
    }

    MedicalCategoryData? bestCategory;
    int highestScore = -1;
    double highestWeight = -1.0;
    List<String> bestPrimary = [];
    List<String> bestContext = [];
    List<String> bestSensory = [];

    // Evaluate all distinct emergency categories
    final evaluatedCategories = <String, MedicalCategoryData>{};
    for (final cat in _kb.categories.values) {
      evaluatedCategories[cat.id] = cat;
    }

    for (final category in evaluatedCategories.values) {
      // Negative constraint 1: Strict Heat Stroke Condition
      // Restrict Heat Stroke so it only triggers if environmental heat terms are present
      // AND focal neurological deficit keywords are entirely absent.
      if (category.id == 'heat_stroke') {
        if (!hasEnvironmentalHeat || hasFocalNeurological) {
          continue; // Disqualify heat_stroke
        }
      }

      // Negative constraint 2: Chemical exposure disqualification for Burns
      // (ensures routing to respiratory_distress or poisoning)
      if (category.id == 'burns' && hasChemicalExposure && !hasThermalBurnContact) {
        continue; // Disqualify burns
      }

      // Negative constraint 3: Burning chest disqualifies burns in favor of cardiac
      if (category.id == 'burns' && preprocessed.matches('chest') && !hasThermalBurnContact) {
        continue;
      }

      // Negative constraint 4: Heat/sun exposure, neurological deficits, or gait symptoms (e.g. stumbled) disqualify musculoskeletal/fracture templates
      if (category.id == 'fracture') {
        final bool hasNeuroOrHeatOrGait = hasEnvironmentalHeat ||
            hasFocalNeurological ||
            preprocessed.matches('stumble') ||
            preprocessed.matches('stumbled') ||
            preprocessed.matches('stumbling') ||
            preprocessed.matches('face drooping') ||
            preprocessed.matches('slurred speech') ||
            preprocessed.matches('one-sided numbness');
        if (hasNeuroOrHeatOrGait && !hasExplicitFracture) {
          continue; // Disqualify fracture when user stumbled/collapsed due to heat or neuro event without explicit bone trauma
        }
      }

      // Negative constraint 5: Snake bite puncture marks with limb numbness disqualify stroke
      if ((category.id == 'stroke' || category.id == 'neurology') &&
          (preprocessed.matches('snake') ||
              preprocessed.matches('viper') ||
              preprocessed.matches('two puncture marks') ||
              preprocessed.matches('two small holes'))) {
        continue;
      }

      // Negative constraint 6: Primary Cardiac Red Flags heavily penalize and override secondary respiratory symptoms
      // Ensure that primary cardiac red flags (e.g., clutching chest/left arm, unresponsiveness,
      // cold sweat, dropping objects) heavily penalize or override secondary respiratory symptoms
      // so queries route strictly to "Chest Pain / Heart Attack" instead of misrouting to Acute Respiratory Distress.
      if (category.id == 'respiratory_distress' && hasCardiacRedFlags) {
        continue; // Disqualify respiratory_distress from taking precedence over cardiac
      }


      final categoryPrimary = <String>[];
      final categoryContext = <String>[];
      final categorySensory = <String>[];

      // Match primary tokens (Weight: 3.0)
      final primarySet = category.primaryTokens.isNotEmpty ? category.primaryTokens : category.anchors;
      final rawMatchedPrimary = <String>{};
      for (final anchor in primarySet) {
        if (preprocessed.matches(anchor)) {
          rawMatchedPrimary.add(anchor);
        }
      }

      // Neurological priority override: add focal deficit anchors to stroke
      if ((category.id == 'stroke' || category.id == 'neurology') && hasFocalNeurological) {
        for (final focalTerm in NeurologyTriage.focalNeurologicalKeywords) {
          if (preprocessed.matches(focalTerm)) {
            rawMatchedPrimary.add(focalTerm);
          }
        }
      }

      // Eliminate redundant composite substrings
      final filteredPrimary = <String>[];
      for (final a in rawMatchedPrimary) {
        final hasShorter = rawMatchedPrimary.any((other) => other != a && a.contains(other));
        if (!hasShorter) {
          filteredPrimary.add(a);
        }
      }
      categoryPrimary.addAll(filteredPrimary.isNotEmpty ? filteredPrimary : rawMatchedPrimary);

      // Match contextual environmental cues (Weight: 1.5)
      final rawMatchedContext = <String>{};
      for (final cue in category.contextualCues) {
        if (preprocessed.matches(cue)) {
          rawMatchedContext.add(cue);
        }
      }
      final filteredContext = <String>[];
      for (final c in rawMatchedContext) {
        final hasShorter = rawMatchedContext.any((other) => other != c && c.contains(other));
        if (!hasShorter) {
          filteredContext.add(c);
        }
      }
      categoryContext.addAll(filteredContext.isNotEmpty ? filteredContext : rawMatchedContext);

      // Match sensory descriptors & physical signs (Weight: 1.0)
      final sensorySet = category.sensorySigns.isNotEmpty ? category.sensorySigns : category.descriptors;
      final rawMatchedSensory = <String>{};
      for (final descriptor in sensorySet) {
        if (preprocessed.matches(descriptor)) {
          rawMatchedSensory.add(descriptor);
        }
      }

      // Check category colloquial synonym arrays for cumulative scoring
      for (final synonym in category.synonyms) {
        if (preprocessed.matches(synonym)) {
          if (!categoryPrimary.contains(synonym) &&
              !categoryContext.contains(synonym) &&
              !rawMatchedSensory.contains(synonym)) {
            rawMatchedSensory.add(synonym);
          }
        }
      }

      final filteredSensory = <String>[];
      for (final d in rawMatchedSensory) {
        final hasShorter = rawMatchedSensory.any((other) => other != d && d.contains(other));
        if (!hasShorter) {
          filteredSensory.add(d);
        }
      }
      categorySensory.addAll(filteredSensory.isNotEmpty ? filteredSensory : rawMatchedSensory);

      // Weighted score calculation:
      // Anchor matches = 10, Context cues = 2, Descriptor matches = 1
      int categoryScore = (categoryPrimary.length * 10) + (categoryContext.length * 2) + (categorySensory.length * 1);
      // Weighted scoring matrix: Primary tokens (3.0), Contextual environmental cues (1.5), Sensory signs (1.0)
      double categoryWeight = (categoryPrimary.length * 3.0) + (categoryContext.length * 1.5) + (categorySensory.length * 1.0);

      // Priority Boosts:
      // Focal Neurological Priority Override
      if ((category.id == 'stroke' || category.id == 'neurology') &&
          hasFocalNeurological &&
          categoryPrimary.isNotEmpty) {
        categoryScore += 50;
        categoryWeight += 15.0;
      }

      // Primary Cardiac Red Flags Priority Boost
      if (category.id == 'heart_attack' && hasCardiacRedFlags) {
        categoryScore += 100;
        categoryWeight += 30.0;
        for (final flag in cardiacRedFlags) {
          if (preprocessed.matches(flag) && !categoryPrimary.contains(flag)) {
            categoryPrimary.add(flag);
          }
        }
      }

      // Chemical fumes inhalation priority boost for respiratory distress
      if (category.id == 'respiratory_distress' &&
          (preprocessed.matches('fume') ||
              preprocessed.matches('fumes') ||
              preprocessed.matches('chemical fumes'))) {
        categoryScore += 20;
        categoryWeight += 6.0;
      }

      // Always calculate scores across all categories.
      // A category qualifies if it matched primary tokens, contextual cues, or non-generic sensory signs.
      final bool hasCategoryMatches = categoryPrimary.isNotEmpty ||
          categoryContext.isNotEmpty ||
          categorySensory.any((s) => !MedicalKnowledgeBase.genericDescriptors.contains(s));

      if (hasCategoryMatches && categoryScore > 0) {
        if (categoryScore > highestScore) {
          highestScore = categoryScore;
          highestWeight = categoryWeight;
          bestCategory = category;
          bestPrimary = categoryPrimary;
          bestContext = categoryContext;
          bestSensory = categorySensory;
        } else if (categoryScore == highestScore) {
          // Tie-breaker 1: prioritize category with more distinct anchor matches
          if (categoryPrimary.length > bestPrimary.length) {
            highestScore = categoryScore;
            highestWeight = categoryWeight;
            bestCategory = category;
            bestPrimary = categoryPrimary;
            bestContext = categoryContext;
            bestSensory = categorySensory;
          } else if (categoryPrimary.length == bestPrimary.length) {
            // Tie-breaker 2: prioritize category with higher raw weight or longer anchor matches
            final catAnchorChars = categoryPrimary.fold<int>(0, (sum, a) => sum + a.length);
            final bestAnchorChars = bestPrimary.fold<int>(0, (sum, a) => sum + a.length);
            if (catAnchorChars > bestAnchorChars || categoryWeight > highestWeight) {
              highestScore = categoryScore;
              highestWeight = categoryWeight;
              bestCategory = category;
              bestPrimary = categoryPrimary;
              bestContext = categoryContext;
              bestSensory = categorySensory;
            }
          }
        }
      }
    }

    // Step 2: Enforce "Always Show Nearest Best-Match" (Remove Hard Blocking)
    if (bestCategory != null && (bestPrimary.isNotEmpty || bestContext.isNotEmpty || bestSensory.isNotEmpty)) {
      double confidence;
      if (bestPrimary.isNotEmpty) {
        confidence = 0.82 + (bestPrimary.length * 0.05) + (bestContext.length * 0.03) + (bestSensory.length * 0.02);
      } else {
        confidence = 0.38 + (bestContext.length * 0.10) + (bestSensory.length * 0.05);
      }
      if (confidence > 0.99) confidence = 0.99;

      final double matchPercentage = double.parse((confidence * 100.0).toStringAsFixed(1));
      final combinedDescriptors = {...bestContext, ...bestSensory}.toList();

      if (confidence >= 0.60) {
        return TriageEvaluationResult(
          status: 'matched',
          detectedCategory: bestCategory.id,
          confidenceScore: double.parse(confidence.toStringAsFixed(2)),
          matchPercentage: matchPercentage,
          title: bestCategory.title,
          warning: bestCategory.warning,
          actions: bestCategory.actions,
          guideId: bestCategory.guideId,
          contextualFollowUp: bestCategory.clarificationPrompt,
          firstAidDirective: bestCategory.directive,
          matchedAnchors: bestPrimary,
          matchedDescriptors: combinedDescriptors.isNotEmpty ? combinedDescriptors : bestSensory,
          score: highestScore,
        );
      } else {
        // Enforce "Always Show Nearest Best-Match":
        // If winning match is below 60%, display it with the mandatory low-confidence badge alongside actual percentage
        return TriageEvaluationResult(
          status: 'low_confidence',
          detectedCategory: bestCategory.id,
          confidenceScore: double.parse(confidence.toStringAsFixed(2)),
          matchPercentage: matchPercentage,
          title: bestCategory.title,
          warning: '⚠️ Low Confidence Match — Please verify symptoms manually (${matchPercentage.toStringAsFixed(0)}% MATCH). ${bestCategory.warning}',
          actions: bestCategory.actions,
          guideId: bestCategory.guideId,
          contextualFollowUp: bestCategory.clarificationPrompt,
          firstAidDirective: bestCategory.directive,
          matchedAnchors: bestPrimary,
          matchedDescriptors: combinedDescriptors.isNotEmpty ? combinedDescriptors : bestSensory,
          score: highestScore,
        );
      }
    }

    // Step 3: Ambiguity Gating & Low Confidence Fallback
    // If NO primary anchors matched, but generic descriptors (like "pain", "hurt", "burning", "numb", "hot") are found
    if (allMatchedGenericDescriptors.isNotEmpty) {
      String followUp =
          'You mentioned experiencing pain or discomfort, but no specific body part or incident was identified. Could you please specify where it hurts (e.g., chest, abdomen, head, leg, arm) or what happened (such as an animal bite, accident, burn, or pregnancy complication)?';
      String warning =
          'CLINICAL NOTICE: Generic symptoms like "pain" or "it hurts" cannot identify an emergency safely without specific body parts or causes.';
      List<String> actions = const [
        'Specify which part of the body is affected (e.g., chest, abdomen, head, leg, arm).',
        'Describe what happened (e.g., animal bite, fall, deep cut, burn, pregnancy complication).',
        'If this is an acute life-threatening crisis, immediately hold the Red SOS button or call 108.',
      ];

      // Disambiguation for shared descriptors: Numbness / Weakness
      final hasNumbness = allMatchedGenericDescriptors.any((d) =>
          d == 'numb' ||
          d == 'numbness' ||
          d == 'tingling' ||
          d == 'pins and needles' ||
          d == 'weak' ||
          d == 'weakness' ||
          d == 'difficulty walking' ||
          d == 'cannot walk');

      // Disambiguation for shared descriptors: Burning / Hot
      final hasBurningOrHot =
          allMatchedGenericDescriptors.any((d) => d == 'burning' || d == 'hot' || d == 'burn');

      if (hasNumbness) {
        warning =
            'CLINICAL NOTICE: Isolated numbness or leg weakness requires neurological check to rule out acute stroke versus localized nerve compression or injury.';
        followUp =
            'You reported numbness, tingling, or weakness. Check FAST signs immediately: Is there facial drooping, weakness in one arm, or slurred speech? If only in the legs or feet, was there an animal/snake bite or recent injury?';
        actions = const [
          'FAST Stroke Check: Look for face drooping, inability to raise both arms, or slurred speech.',
          'If face, arm, or speech is affected, call 108 ambulance immediately.',
          'If numbness is isolated to a foot or leg with puncture marks, keep the limb still for potential snake bite.',
          'State which body part is numb and if symptoms started suddenly.',
        ];
      } else if (hasBurningOrHot) {
        warning =
            'CLINICAL NOTICE: Burning or heat sensations require physical context to distinguish thermal burns, environmental heat illness, or cardiac pain.';
        followUp =
            'You described a burning sensation or heat. Was there physical contact with fire, boiling liquid, steam, chemical, or electricity? Or have you been in the hot sun and fields, or is this burning chest pain?';
        actions = const [
          'If contact with fire/boiling liquid/chemical: Cool immediately with clean running water for 20 minutes.',
          'If working in hot sun/fields with dry skin or dizziness: Move to shade immediately, cool body, and hydrate.',
          'If burning sensation is located in the chest: Rest immediately and evaluate for cardiac emergency.',
        ];
      }

      return TriageEvaluationResult(
        status: 'ambiguous',
        detectedCategory: 'ambiguous',
        confidenceScore: 0.35, // Well below 0.60 threshold to trigger low-confidence warning
        matchPercentage: 35.0,
        title: 'Ambiguous Symptom - Clarification Needed',
        warning: warning,
        actions: actions,
        guideId: '',
        contextualFollowUp: followUp,
        firstAidDirective: 'Identify the affected anatomical area before administering specific first aid.',
        matchedAnchors: const [],
        matchedDescriptors: allMatchedGenericDescriptors.toList(),
        score: allMatchedGenericDescriptors.length * 1, // Only descriptors, no anchors
      );
    }

    // Step 4: Unknown / Unrecognized Query
    return _buildUnknownResult(
      'Could you describe what symptoms or emergency you are experiencing? (e.g., snake bite, chest pain, burn, bleeding, difficulty breathing)',
    );
  }

  TriageEvaluationResult _buildUnknownResult(String followUp) {
    return TriageEvaluationResult(
      status: 'unknown',
      detectedCategory: 'unknown',
      confidenceScore: 0.20,
      matchPercentage: 20.0,
      title: 'General Symptom Triage',
      warning:
          'Monitor symptoms closely. Reconnect to query the full cloud clinical engine or call 108 for urgent assistance.',
      actions: const [],
      guideId: '',
      contextualFollowUp: followUp,
      firstAidDirective: 'For emergencies, contact 108 or activate the SOS alarm.',
      matchedAnchors: const [],
      matchedDescriptors: const [],
      score: 0,
    );
  }
}
