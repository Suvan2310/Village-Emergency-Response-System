import 'triage/medical_knowledge_base.dart';
import 'triage/nlp_lite_preprocessor.dart';
import 'triage/weighted_triage_engine.dart';
import 'triage/neuro_semantic_vector_engine.dart';

export 'triage/medical_knowledge_base.dart';
export 'triage/nlp_lite_preprocessor.dart';
export 'triage/weighted_triage_engine.dart';
export 'triage/neuro_semantic_vector_engine.dart';

/// Standardized Triage Result model.
/// Preserves 100% backward compatibility with all existing screens and routes,
/// while adding comprehensive fields for weighted scoring and ambiguity gating.
class TriageResult {
  final String label;
  final double confidence;
  final String title;
  final String warning;
  final List<String> actions;
  final String guideId;

  // Extended standardized fields
  final String status; // 'matched' | 'low_confidence' | 'ambiguous' | 'unknown'
  final String detectedCategory;
  final double confidenceScore;
  final double matchPercentage;
  final String contextualFollowUp;
  final String firstAidDirective;
  final List<String> matchedAnchors;
  final List<String> matchedDescriptors;
  final int score;

  TriageResult({
    required this.label,
    required this.confidence,
    required this.title,
    required this.warning,
    required this.actions,
    required this.guideId,
    this.status = 'matched',
    String? detectedCategory,
    double? confidenceScore,
    this.matchPercentage = 0.0,
    this.contextualFollowUp = '',
    this.firstAidDirective = '',
    this.matchedAnchors = const [],
    this.matchedDescriptors = const [],
    this.score = 0,
  })  : detectedCategory = detectedCategory ?? label,
        confidenceScore = confidenceScore ?? confidence;

  factory TriageResult.fromEvaluation(TriageEvaluationResult eval) {
    return TriageResult(
      label: eval.detectedCategory,
      confidence: eval.confidenceScore,
      title: eval.title,
      warning: eval.warning,
      actions: eval.actions,
      guideId: eval.guideId,
      status: eval.status,
      detectedCategory: eval.detectedCategory,
      confidenceScore: eval.confidenceScore,
      matchPercentage: eval.matchPercentage,
      contextualFollowUp: eval.contextualFollowUp,
      firstAidDirective: eval.firstAidDirective,
      matchedAnchors: eval.matchedAnchors,
      matchedDescriptors: eval.matchedDescriptors,
      score: eval.score,
    );
  }

  bool get isMatched => status == 'matched' || status == 'low_confidence';
  bool get isHighConfidence => confidence >= 0.60;
  bool get isLowConfidence => (confidence < 0.60 || status == 'low_confidence') && status != 'unknown';
  bool get isAmbiguous => status == 'ambiguous';
  bool get isUnknown => status == 'unknown';

  Map<String, dynamic> toMap() {
    return {
      'status': status,
      'detected_category': detectedCategory,
      'confidence_score': confidenceScore,
      'confidence': confidence,
      'label': label,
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

/// Offline Medical AI Agent
/// Powered by Weighted Anchor-Descriptor Triage Engine and NLP-Lite pipeline.
class OfflineAiAgent {
  static final OfflineAiAgent instance = OfflineAiAgent._internal();
  OfflineAiAgent._internal();

  bool _isModelLoaded = false;
  bool get isModelLoaded => _isModelLoaded;

  Future<void> initialize() async {
    try {
      print("OfflineAiAgent: Initializing on-device NLP-Lite medical triage engine...");
      // Simulate/perform fast on-device dictionary & rule loading
      await Future.delayed(const Duration(milliseconds: 50));
      _isModelLoaded = true;
      print("OfflineAiAgent: Universal medical problem-identification engine initialized successfully.");
    } catch (e) {
      print("OfflineAiAgent: Failed to initialize offline engine: $e");
    }
  }

  /// Classifies user symptom input using weighted anchor-descriptor matching
  /// and ambiguity gating.
  TriageResult? classifySymptom(String symptomText) {
    if (symptomText.trim().isEmpty) return null;

    // Automatically ensure model is ready if called before explicit initialization
    if (!_isModelLoaded) {
      _isModelLoaded = true;
    }

    final eval = WeightedTriageEngine.instance.evaluate(symptomText);
    return TriageResult.fromEvaluation(eval);
  }

  /// Direct structured evaluation returning full TriageEvaluationResult
  TriageEvaluationResult evaluateStructured(String symptomText) {
    return WeightedTriageEngine.instance.evaluate(symptomText);
  }

  /// Direct offline semantic vector embedding & cosine similarity matching
  SemanticMatchResult matchSemanticVector(String query) {
    return NeuroSemanticVectorEngine.instance.matchEmergencyQuery(query);
  }
}
