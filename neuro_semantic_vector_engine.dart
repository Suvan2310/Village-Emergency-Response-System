import 'dart:math' as math;
import 'medical_knowledge_base.dart';

/// Semantic Candidate Score for multi-category ranking in NeuroSymptom AI
class SemanticCandidateScore {
  final int rank;
  final String categoryId;
  final String categoryName;
  final double similarity;
  final double matchPercentage;
  final bool isAboveThreshold;
  final String? guideId;
  final String? warningSnippet;

  const SemanticCandidateScore({
    this.rank = 1,
    required this.categoryId,
    required this.categoryName,
    required this.similarity,
    required this.matchPercentage,
    required this.isAboveThreshold,
    this.guideId,
    this.warningSnippet,
  });
}

/// Out-of-Domain (OOD) evaluation result from Layer 1
class OodGateResult {
  final bool isOod;
  final String reason;
  final String fallbackResponse;

  const OodGateResult({
    required this.isOod,
    required this.reason,
    required this.fallbackResponse,
  });
}

/// 3 distinct semantic layers per category (Layer A, Layer B, Layer C)
class CategorySemanticLayerProfile {
  final String categoryId;
  final String layerAClinical; // Textbook medical terms
  final String layerBEnvironmental; // Real-world contexts
  final String layerCBehavioral; // Physical non-verbal manifestations

  const CategorySemanticLayerProfile({
    required this.categoryId,
    required this.layerAClinical,
    required this.layerBEnvironmental,
    required this.layerCBehavioral,
  });
}

/// Represents a targeted, low-overhead clarifying option for resolving ambiguous triage
class ClarificationOption {
  final String label;
  final String boostedCategoryId;
  final double boostWeight;
  final String clarificationText;

  const ClarificationOption({
    required this.label,
    required this.boostedCategoryId,
    this.boostWeight = 0.35,
    required this.clarificationText,
  });
}

/// Structured clarification prompt for ambiguous or close-call differential matches
class FollowUpClarification {
  final String question;
  final List<ClarificationOption> options;
  final String top1CategoryId;
  final String top2CategoryId;
  final double scoreDelta;

  const FollowUpClarification({
    required this.question,
    required this.options,
    required this.top1CategoryId,
    required this.top2CategoryId,
    required this.scoreDelta,
  });
}

/// Comprehensive Evaluation Output from NeuroSymptom AI Vector Engine
class SemanticMatchResult {
  final MedicalCategoryData category;
  final double cosineSimilarity;
  final double matchPercentage;
  final bool isHighConfidence;
  final bool isLowConfidence;
  final bool isOutOfDomain;
  final String? conversationalFallback;
  final String badgeText;
  final String warningFlag;
  final List<SemanticCandidateScore> topRankedMatches;
  final List<SemanticCandidateScore> allRankedCategories;
  final List<String> detectedSemanticThemes;
  final List<double> queryVector;
  final bool isAmbiguous;
  final FollowUpClarification? followUpClarification;

  const SemanticMatchResult({
    required this.category,
    required this.cosineSimilarity,
    required this.matchPercentage,
    required this.isHighConfidence,
    required this.isLowConfidence,
    this.isOutOfDomain = false,
    this.conversationalFallback,
    required this.badgeText,
    required this.warningFlag,
    this.topRankedMatches = const [],
    required this.allRankedCategories,
    required this.detectedSemanticThemes,
    required this.queryVector,
    this.isAmbiguous = false,
    this.followUpClarification,
  });
}

/// Local, Lightweight Semantic Embedding and Vector Similarity Matching Pipeline.
/// Operates 100% offline with zero cloud API reliance and sub-millisecond execution.
/// Projects medical queries into a 128-dimensional dense vector space and performs
/// multi-layered cosine similarity ranking across all 9 emergency categories.
///
/// 4-Layer Semantic Architecture:
/// - Layer 1: Out-of-Domain (OOD) & Conversational Gate (pre-vector filtering)
/// - Layer 2: Multi-Layered Reference Vectors (Clinical, Environmental, Behavioral)
/// - Layer 3: Rule-Based Cross-Bleeding Correction Matrix (conditional boosts/penalties)
/// - Layer 4: Top-K Ranked Multi-Match System & Dynamic Confidence Thresholds
class NeuroSemanticVectorEngine {
  static final NeuroSemanticVectorEngine instance =
      NeuroSemanticVectorEngine._internal();

  NeuroSemanticVectorEngine._internal() {
    _initializeCategoryCentroids();
  }

  static const int vectorDimensions = 128;
  static const double confidenceThreshold = 60.0; // 60% confidence threshold
  static const double lowConfidenceThreshold = 35.0; // 35% minimum confidence gate

  // Pre-computed category vector representations (centroids)
  final Map<String, List<double>> _categoryCentroids = {};

  // Layer-specific embeddings per category for detailed inspection
  final Map<String, Map<String, List<double>>> _categoryLayerEmbeddings = {};

  /// Comprehensive Semantic Feature Lexicon mapping clinical concepts,
  /// behavioral observations, sensory impressions, and environmental markers
  /// into specific semantic dimension clusters (0 to 127).
  static final Map<String, List<int>> _semanticLexicon = {
    // 1. CARDIAC / ISCHEMIA / SYNCOPE / DIAPHORESIS (Dims 0-14)
    'chest': [0, 1, 2],
    'heart': [0, 1, 2],
    'cardiac': [0, 1, 3],
    'angina': [0, 2, 4],
    'sternum': [0, 1, 4],
    'myocardial': [0, 1, 5],
    'infarct': [0, 1, 5],
    'infarction': [0, 1, 5],
    'ventricular fibrillation': [0, 1, 3, 5],
    'fibrillation': [0, 1, 3, 5],
    'left arm': [1, 6],
    'radiating': [2, 6, 7],
    'jaw': [2, 7],
    'shoulder': [2, 6, 7],
    'crushing': [0, 3, 8],
    'squeezing': [0, 3, 8],
    'pressure': [0, 3, 8],
    'elephant': [0, 3, 8],
    'heavy': [0, 3, 9],
    'tightness': [0, 3, 9],
    'slumped forward': [0, 1, 2, 9, 10, 11],
    'slumped posture': [0, 1, 10, 11, 12],
    'slumped': [0, 1, 10, 11, 12],
    'slump': [0, 1, 10, 11, 12],
    'slumping': [0, 1, 10, 11, 12],
    'collapsed': [10, 11, 12],
    'collapse': [10, 11, 12],
    'cold sweat': [0, 1, 2, 9, 13, 14],
    'cold diaphoresis': [0, 1, 9, 13, 14],
    'clammy': [0, 1, 2, 9, 13, 14],
    'diaphoresis': [0, 1, 2, 9, 13, 14],
    'passed out': [10, 11, 12],
    'unconscious': [10, 11, 12],
    'unresponsive': [10, 11, 12],
    'faint': [10, 11, 12],
    'fainting': [10, 11, 12],
    'syncope': [10, 11, 12],
    'dizzy': [0, 9, 10, 11],
    'dizziness': [0, 9, 10, 11],
    'lightheaded': [0, 9, 10, 11],
    'no pulse': [0, 10, 11],
    'cpr': [0, 10, 11],
    'palpitation': [0, 4, 5],
    'palpitations': [0, 4, 5],

    // 2. OPHIDIAN / SNAKE BITE / ENVENOMATION (Dims 15-28)
    'snake': [15, 16, 17],
    'bite': [15, 16, 18],
    'bitten': [15, 16, 18],
    'fang': [15, 17, 19],
    'fangs': [15, 17, 19],
    'fang marks': [15, 17, 19],
    'envenomation': [15, 17, 20, 23],
    'puncture': [16, 17, 19],
    'punctures': [16, 17, 19],
    'two holes': [16, 17, 19],
    'two dots': [16, 17, 19],
    'pinpricks': [16, 17, 19],
    'viper': [15, 18, 20],
    'cobra': [15, 18, 20],
    'krait': [15, 18, 20],
    'scaly creature': [15, 16, 21, 23],
    'scaly': [15, 16, 21, 23],
    'creature': [15, 21, 23],
    'reptile': [15, 21, 23],
    'slither': [15, 21],
    'slithered': [15, 21],
    'antivenom': [15, 23],
    'swelling leg': [18, 24],
    'swelling foot': [18, 24],
    'blackening': [18, 25],
    'oozing blood': [16, 18, 26],
    'burning bite': [16, 18, 27],
    'vision blur': [17, 24, 27, 28],
    'blurred vision': [17, 24, 27, 28],
    'blurry vision': [17, 24, 27, 28],
    'vision': [17, 24, 28],
    'drooping eyelids': [17, 24, 27, 28],
    'heavy eyelids': [17, 24, 27, 28],
    'eyelids': [17, 24, 28],
    'eyelid': [17, 24, 28],
    'ptosis': [17, 24, 27, 28],
    'dark': [21, 22],
    'in the dark': [15, 21, 22],
    'stepped on': [15, 16, 18],
    'stepped on something': [15, 16, 18],
    'tall grass': [21, 22],
    'deep grass': [21, 22],
    'grass': [21, 22],
    'paddy': [21, 22],
    'bush': [21, 22],

    // 3. RESPIRATORY DISTRESS / AIRWAY / WHEEZING (Dims 29-42)
    'breath': [29, 30, 31],
    'breathing': [29, 30, 31],
    'shortness of breath': [29, 30, 32],
    'gasping': [29, 31, 33],
    'gasp': [29, 31, 33],
    'wheeze': [29, 32, 34],
    'wheezing': [29, 32, 34],
    'stridor': [29, 32, 35],
    'suffocate': [29, 31, 36],
    'suffocating': [29, 31, 36],
    'choke': [30, 35, 37],
    'choking': [30, 35, 37],
    'asthma': [29, 32, 38],
    'inhaler': [29, 32, 38],
    'air hunger': [29, 31, 33],
    'cannot breathe': [29, 30, 31],
    'blue lips': [31, 39, 40],
    'cyanosis': [31, 39, 40],
    'bluish': [31, 39, 40],
    'tripod': [29, 41],
    'tripoding': [29, 41],
    'throat closed': [30, 35, 37],

    // 4. HEMORRHAGE / BLEEDING / VASCULAR TRAUMA (Dims 43-56)
    'bleed': [43, 44, 45],
    'bleeding': [43, 44, 45],
    'blood': [43, 44, 46],
    'spurting': [43, 45, 47],
    'spurt': [43, 45, 47],
    'gushing': [43, 45, 47],
    'gush': [43, 45, 47],
    'artery': [43, 47, 48],
    'arterial': [43, 47, 48],
    'pulsing blood': [43, 47, 48],
    'soaking': [44, 49],
    'soaked': [44, 49],
    'pool of blood': [44, 46, 50],
    'tourniquet': [43, 51],
    'wound': [44, 52],
    'deep cut': [44, 52, 53],
    'gash': [44, 52, 53],
    'laceration': [44, 52, 53],
    'machete': [44, 53, 54],
    'knife': [44, 53, 54],
    'scythe': [44, 53, 54],
    'firm pressure': [43, 55],
    'vehicular trauma': [44, 57, 60],

    // 5. MUSCULOSKELETAL / FRACTURE / BONE TRAUMA (Dims 57-70)
    'fracture': [57, 58, 59],
    'broken': [57, 58, 60],
    'bone': [57, 59, 61],
    'bones': [57, 59, 61],
    'protruding': [57, 61, 62],
    'protrusion': [57, 61, 62],
    'piercing': [57, 61, 62],
    'compound': [57, 61, 62],
    'open fracture': [57, 61, 62],
    'crepitus': [58, 63],
    'grating': [58, 63],
    'crunching': [58, 63],
    'deformed': [59, 64],
    'deformity': [59, 64],
    'crooked': [59, 64],
    'bent backwards': [59, 64, 65],
    'bent unnaturally': [59, 64, 65],
    'splint': [57, 66],
    'snap': [58, 67],
    'snapped': [58, 67],
    'fall from tree': [60, 68],
    'tractor accident': [60, 68],
    'vehicle impact': [44, 57, 60, 68],
    'impact trauma': [57, 60, 68],
    'cannot bear weight': [59, 69],

    // 6. THERMAL / BURNS / SCALDS / LEATHERY SKIN (Dims 71-84)
    'burn': [71, 72, 73],
    'burns': [71, 72, 73],
    'burned': [71, 72, 73],
    'scald': [71, 74, 75],
    'scalded': [71, 74, 75],
    'blister': [72, 75, 76],
    'blisters': [72, 75, 76],
    'blistering': [72, 75, 76],
    'peeling skin': [72, 76, 77],
    'skin peeling': [72, 76, 77],
    'peeling': [72, 76, 77],
    'charred': [71, 73, 78],
    'blackened skin': [71, 73, 78],
    'blackened': [71, 73, 78],
    'fire': [71, 73, 79],
    'flame': [71, 73, 79],
    'hot oil': [74, 80],
    'oil': [74, 80],
    'spilled': [74, 80],
    'spill': [74, 80],
    'boiling water': [74, 80],
    'boiling milk': [74, 80],
    'steaming': [74, 80],
    'cool water': [71, 81],
    'running water': [71, 81],
    'stove': [73, 82],
    'kerosene lamp': [73, 82],
    'chulha': [73, 82],
    'silencer': [73, 82],
    'exhaust pipe': [73, 82],
    'oven': [71, 73, 82],
    'hot oven': [71, 73, 82],
    'metal bar': [73, 74, 80, 82],
    'hot metal': [73, 74, 80, 82],
    'hot machinery': [73, 74, 82, 100],
    'machinery': [73, 82],
    'machinery collision': [60, 68],
    'metal': [73, 74, 82],
    'greyish-white skin': [71, 72, 77, 78],
    'greyish-white': [71, 72, 77],
    'greyish white': [71, 72, 77],
    'greyish': [71, 72, 77],
    'leather': [71, 72, 76, 77],
    'leathery': [71, 72, 76, 77],
    'leathery skin': [71, 72, 76, 77],
    'skin stiffness': [72, 76, 83, 84],
    'stiff skin': [72, 76, 83, 84],
    'stiffness': [72, 76, 83],
    'white skin': [71, 72, 77],
    'deep burn': [71, 73, 78],
    'full thickness': [71, 73, 78],

    // 7. TOXICOLOGY / POISONING / CHEMICAL (Dims 85-98)
    'poison': [85, 86, 87],
    'poisoning': [85, 86, 87],
    'poisoned': [85, 86, 87],
    'pesticide': [85, 87, 88],
    'insecticide': [85, 87, 88],
    'organophosphate': [85, 87, 89],
    'crop spray': [87, 88, 90],
    'spraying': [87, 88, 90],
    'swallowed': [86, 91],
    'drank': [86, 91],
    'ingested': [86, 91],
    'frothing': [87, 92, 93],
    'froth': [87, 92, 93],
    'foaming': [87, 92, 93],
    'salivation': [87, 92, 93],
    'drooling': [87, 92, 93],
    'chemical': [85, 86, 94],
    'chemicals': [85, 86, 94],
    'chemical smell': [85, 94],
    'chemical exposure': [85, 94, 95],
    'chemical fumes': [85, 94, 95],
    'chemical vapor': [85, 94, 95],
    'chemical vapors': [85, 94, 95],
    'chemical spill': [85, 88, 94],
    'fumes': [85, 94, 95],
    'toxic': [85, 86, 94],
    'toxin': [85, 86, 94],
    'toxins': [85, 86, 94],
    'toxic fumes': [85, 94, 95],
    'toxic gas': [85, 94, 95],
    'toxic vapor': [85, 94, 95],
    'toxic vapors': [85, 94, 95],
    'toxic inhalation': [85, 94, 95],
    'vapor': [85, 94, 95],
    'vapors': [85, 94, 95],
    'vapour': [85, 94, 95],
    'vapours': [85, 94, 95],
    'solvent': [85, 94, 95],
    'solvents': [85, 94, 95],
    'solvent fumes': [85, 94, 95],
    'solvent vapor': [85, 94, 95],
    'solvent exposure': [85, 94, 95],
    'paint thinner': [85, 94, 95],
    'thinner': [85, 94, 95],
    'bleach': [85, 94, 95],
    'bleach fumes': [85, 94, 95],
    'ammonia': [85, 94, 95],
    'ammonia fumes': [85, 94, 95],
    'chlorine': [85, 94, 95],
    'chlorine gas': [85, 94, 95],
    'acid fumes': [85, 94, 95],
    'cleaning chemical': [85, 94, 95],
    'cleaning fumes': [85, 94, 95],
    'hazardous material': [85, 86, 94, 95],
    'hazardous': [85, 86, 94],
    'hazmat': [85, 86, 94, 95],
    'weedicide': [85, 87, 88],
    'herbicide': [85, 87, 88],
    'paraquat': [85, 87, 88],
    'rat poison': [85, 86, 87],
    'fertilizer ingestion': [85, 86, 91],
    'inhaled fumes': [85, 94, 95],
    'inhaled chemical': [85, 94, 95],
    'inhaled toxic': [85, 94, 95],
    'chemical inhalation': [85, 94, 95],
    'pinpoint pupils': [87, 96],
    'vomiting poison': [86, 97],
    // Food poisoning & gastroenteritis cues in Dims 85-98
    'food poisoning': [85, 86, 91],
    'bad food': [85, 86, 91],
    'spoiled food': [85, 86, 91],
    'puking': [86, 91, 97],
    'puke': [86, 91, 97],
    'vomiting': [86, 91, 97],
    'vomit': [86, 91, 97],
    'loose motions': [86, 91, 97],
    'loose motion': [86, 91, 97],
    'diarrhea': [86, 91, 97],
    'diarrhoea': [86, 91, 97],
    'watery stool': [86, 91, 97],
    'watery stools': [86, 91, 97],
    'stomach cramps': [86, 91],
    'ors': [86, 91],
    'dehydration': [86, 91],

    // 8. HEAT STROKE / HYPERTHERMIA / ANHIDROSIS (Dims 99-108)
    'heat stroke': [99, 100, 101],
    'heatstroke': [99, 100, 101],
    'sunstroke': [99, 100, 101],
    'hyperthermia': [99, 101, 102],
    'thermal': [99, 100, 101],
    'thermal cues': [99, 100, 101],
    'midday heat': [99, 100, 103, 104],
    'midday sun': [100, 103, 104],
    'midday': [100, 103],
    'noon': [100, 103],
    'noon sun': [100, 103, 104],
    'hot sun': [100, 103],
    'sun': [100, 103],
    'blazing noon sun': [100, 103, 104],
    'blazing sun': [100, 103, 104],
    'blazing': [100, 103, 104],
    'baking sun': [100, 103, 104],
    'scorching sun': [100, 103, 104],
    'scorching heat': [99, 100, 103],
    'field labor': [100, 103, 104],
    'working in sun': [100, 103, 104],
    'stopped sweating': [101, 105, 106],
    'anhidrosis': [101, 105, 106],
    'no moisture': [101, 105, 106],
    'moisture': [101, 105, 106],
    'no sweating': [101, 105, 106],
    'not sweating': [101, 105, 106],
    'cannot sweat': [101, 105, 106],
    'dry hot skin': [101, 105, 106],
    'dry skin': [101, 105, 106],
    'skin like oven': [101, 105, 106],
    'collapsed in sun': [99, 100, 103],
    'collapsed in heat': [99, 100, 103],
    'fell in sun': [99, 100, 103],
    'fell in heat': [99, 100, 103],
    'fell in field': [99, 100, 103],
    'sun exposure': [99, 100, 103],
    'heat wave': [99, 100, 103],
    'extreme heat': [99, 100, 103],
    'overheating': [99, 100, 103],
    'stumbling in sun': [99, 100, 107, 108],
    'stumbling in heat': [99, 100, 107, 108],
    'disoriented in sun': [99, 100, 107, 108],
    'disoriented in heat': [99, 100, 107, 108],
    'delirium in heat': [102, 107, 108],
    'heat delirium': [102, 107, 108],
    'delirious in sun': [102, 107, 108],
    'delirium': [102, 107, 108],
    'delirious': [102, 107, 108],
    'gibberish': [102, 107, 108],
    'talking nonsense': [102, 107, 108],
    'muttering nonsense': [102, 107, 108],
    'muttering': [102, 107, 108],
    'motor ataxia': [99, 107, 108, 120],
    'ataxia': [99, 107, 108, 120],
    'staggering sideways': [99, 107, 108, 120],
    'staggering': [99, 107, 108, 120],
    'stagger': [99, 107, 108, 120],
    'hallucinating': [102, 107, 108],
    'heat exhaustion': [99, 100, 102],

    // 9. HIGH FEVER & FEBRILE ILLNESS (Dims 109-116)
    'fever': [109, 110, 111],
    'high fever': [109, 110, 111],
    'febrile': [109, 110, 112],
    'malaria': [109, 112, 113],
    'dengue': [109, 112, 113],
    'mosquito bite': [112, 113],
    'shivering': [110, 114, 115],
    'chills': [110, 114, 115],
    'severe chills': [110, 114, 115],
    'rigor': [110, 114, 115],
    'rigors': [110, 114, 115],
    'shaking with chills': [110, 114, 115],
    'febrile convulsion': [109, 115, 116],
    'fever spike': [109, 110],

    // 10. NEUROLOGICAL / STROKE / FAST DEFICITS (Dims 117-127)
    'stroke': [117, 118, 119],
    'paralysis': [117, 119, 120],
    'paralyzed': [117, 119, 120],
    'face droop': [118, 120, 121],
    'face drooping': [118, 120, 121],
    'facial droop': [118, 120, 121],
    'facial drooping': [118, 120, 121],
    'facial palsy': [118, 120, 121],
    'droop': [118, 120, 121],
    'drooping': [118, 120, 121],
    'crooked smile': [118, 120, 121],
    'asymmetrical smile': [118, 120, 121],
    'slurred speech': [118, 122, 123],
    'slurring': [118, 122, 123],
    'cannot speak': [118, 122, 123],
    'garbled': [118, 122, 123],
    'arm weakness': [119, 124, 125],
    'cannot lift arm': [119, 124, 125],
    'cant lift arm': [119, 124, 125],
    'arm numb': [119, 124, 125],
    'arm limp': [119, 124, 125],
    'limp arm': [119, 124, 125],
    'leg numb': [117, 119, 125],
    'leg weakness': [117, 119, 125],
    'leg limp': [117, 119, 125],
    'limp leg': [117, 119, 125],
    'dropped cup': [119, 124, 126],
    'dropped spoon': [119, 124, 126],
    'dropping things': [119, 124, 126],
    'one sided weakness': [117, 119, 125],
    'one sided numbness': [117, 119, 125],
    'numbness': [117, 119, 125],
    'hemiplegia': [117, 119, 125],
    'hemiparesis': [117, 119, 125],
    'lopsided': [118, 120, 125],
    'loss of balance': [117, 119, 120],
    'loss of coordination': [117, 119, 120],
    'unsteady gait': [117, 119, 120],
    'sudden weakness': [117, 119, 125],
    'cannot walk': [117, 119, 120],
    'fast': [117, 118, 127],
    'fast deficit': [117, 118, 127],
    'sudden confusion': [117, 127],
  };

  /// Set of generic/vague symptom words to differentiate vague symptom inputs from totally out-of-domain text
  static const Set<String> _vagueSymptomWords = {
    'tired',
    'uneasy',
    'sick',
    'ill',
    'unwell',
    'exhausted',
    'fatigue',
    'feeling',
    'feels',
    'problem',
    'issue',
    'ache',
    'pain',
    'hurt',
    'hurts',
    'discomfort',
    'dizzy',
    'weak',
    'weakness',
    'headache',
  };

  /// Structured multi-layered semantic profiles for all 9 emergency categories:
  /// Layer A: Clinical Nomenclature (textbook terms)
  /// Layer B: Environmental / Situational Contexts (real-world settings)
  /// Layer C: Behavioral / Non-Verbal Manifestations (physical clues)
  static final Map<String, CategorySemanticLayerProfile> _semanticProfiles = {
    'heart_attack': const CategorySemanticLayerProfile(
      categoryId: 'heart_attack',
      layerAClinical:
          'myocardial infarction acute coronary syndrome ventricular fibrillation angina pectoris cardiac arrest coronary thrombosis retrosternal necrosis cardiogenic shock ischemia dysrhythmia asystole diaphoresis',
      layerBEnvironmental:
          'sudden collapse physical exertion climbing steep stairs heavy field labor emotional stress seated at desk cold morning shock strenuous farm activity',
      layerCBehavioral:
          'slumped forward slumped over slumped posture clutching chest clutching left arm grabbing sternum cold sweat profuse diaphoresis cold diaphoresis ashen pale face gasping muttering pain retrosternal crushing weight elephant on chest dropped cup dropped glass unresponsive lifeless motionless',
    ),
    'snake_bite': const CategorySemanticLayerProfile(
      categoryId: 'snake_bite',
      layerAClinical:
          'ophidian envenomation viperidae elapidae hemotoxic neurotoxic cytotoxic venom coagulopathy systemic envenoming local tissue necrosis ptosis polyvalent antivenom',
      layerBEnvironmental:
          'tall grass deep grass paddy field walking barefoot firewood pile thatch roof darkness night walking near bushes stepped on snake field harvest creek bank stone pile scaly creature',
      layerCBehavioral:
          'two puncture pinpricks fang marks two dots small puncture holes rapid dark swelling oozing blood drooping eyelids heavy eyelids ptosis blurred vision double vision staggering limp limb numbness paralysis burning bite pain',
    ),
    'respiratory_distress': const CategorySemanticLayerProfile(
      categoryId: 'respiratory_distress',
      layerAClinical:
          'acute respiratory distress bronchospasm status asthmaticus stridor hypoxemia laryngospasm cyanosis hypercapnia airway obstruction asthma foreign body aspiration dyspnea',
      layerBEnvironmental:
          'choking on food foreign object swallowed small toy lodged in throat dust storm cold air exercise allergen exposure kitchen smoke firewood smoke',
      layerCBehavioral:
          'gasping for breath wheezing stridor whistling breath sound air hunger tripoding posture leaning forward clutching throat blue lips cyanosis struggling to speak short gasps flaring nostrils panic silent choking hands around neck',
    ),
    'bleeding': const CategorySemanticLayerProfile(
      categoryId: 'bleeding',
      layerAClinical:
          'arterial hemorrhage profuse exsanguination vascular transection hypovolemic shock hematoma deep laceration vascular trauma coagulopathy hemodynamic collapse',
      layerBEnvironmental:
          'machete cut scythe accident knife wound farm machinery sickle angle grinder broken glass vehicle collision vehicular trauma vehicle impact barbed wire tractor blade',
      layerCBehavioral:
          'spurting bright red blood gushing blood rhythmic pulsing blood pooling soaked clothing soaked bandage firm pressure deep open wound pale cold clammy dizziness fainting shivering clutching wound',
    ),
    'fracture': const CategorySemanticLayerProfile(
      categoryId: 'fracture',
      layerAClinical:
          'compound fracture open fracture closed fracture osseous deformity crepitus periosteal trauma comminuted fracture dislocation musculoskeletal trauma bone displacement',
      layerBEnvironmental:
          'fall from tree fall from roof ladder slip tractor overturn heavy machinery collision motorcycle crash falling timber high impact impact trauma vehicle impact',
      layerCBehavioral:
          'protruding bone bone piercing skin jagged white bone visible unnatural angle bent unnaturally crooked limb grinding crunching sound crepitus cannot bear weight severe deformity localized agony inability to move limb',
    ),
    'burns': const CategorySemanticLayerProfile(
      categoryId: 'burns',
      layerAClinical:
          'thermal scald full thickness burn coagulative necrosis dermal eschar epidermolysis erythema blistering thermal trauma heat burn inhalation burn',
      layerBEnvironmental:
          'hot oil spill boiling water vessel boiling milk pressure cooker blast chulha open stove wood fire flame exhaust pipe motorcycle silencer hot metal bar hot machinery electrical contact',
      layerCBehavioral:
          'greyish-white skin like leather leather texture skin stiffness charred blackened skin peeling skin fluid-filled blisters screaming agony shivering holding burned limb away stiff parchment skin',
    ),
    'poisoning': const CategorySemanticLayerProfile(
      categoryId: 'poisoning',
      layerAClinical:
          'organophosphate poisoning toxidrome acetylcholinesterase inhibition cholinergic crisis chemical ingestion herbicide toxicity toxic inhalation chemical pneumonitis caustic ingestion hazardous material exposure solvent toxicity solvent exposure chemical vapor inhalation muscarinic stimulation nicotinic fasciculation miosis',
      layerBEnvironmental:
          'crop spraying pesticide bottle mixing insecticide agricultural chemical storage drinking from unlabeled container pesticide tanker chemical fumes chemical vapor solvent fumes cleaning chemicals bleach ammonia industrial solvent paint thinner hazardous chemical farm storage chemical exposure toxic gas',
      layerCBehavioral:
          'frothing at mouth white foam from mouth salivation excessive drooling vomiting poison chemical odor solvent smell garlic odor pinpoint pupils twitching muscles confusion delirium convulsions unresponsive burning sensation in throat and chest',
    ),
    'heat_stroke': const CategorySemanticLayerProfile(
      categoryId: 'heat_stroke',
      layerAClinical:
          'exertional heat stroke severe hyperthermia anhidrosis thermal pyrexia metabolic encephalopathy core body temperature elevation heat exhaustion systemic inflammatory response',
      layerBEnvironmental:
          'blazing noon sun blazing sun scorching midday sun working in open field hot machinery brick kiln tin roof foundry summer heat wave high humidity direct sun exposure dehydration lack of water',
      layerCBehavioral:
          'stopped sweating completely dry hot skin skin like oven anhidrosis muttering nonsense talking gibberish delirium staggering sideways motor ataxia confusion hallucinations stumbling disorientation collapsing in heat convulsions',
    ),
    'neurology': const CategorySemanticLayerProfile(
      categoryId: 'neurology',
      layerAClinical:
          'cerebrovascular accident acute ischemic stroke intracranial hemorrhage transient ischemic attack hemiparesis hemiplegia dysarthria aphasia facial nerve palsy FAST deficit',
      layerBEnvironmental:
          'sudden morning onset waking up unable to move sitting at breakfast dropping teacup bathroom collapse sudden unsteadiness without trip',
      layerCBehavioral:
          'face drooping on one side lopsided face crooked smile slurred speech garbled words cannot speak arm weakness cannot lift arm arm drifting down dropping spoon dropping cup one-sided numbness hemiplegia sudden confusion loss of balance',
    ),
    'stroke': const CategorySemanticLayerProfile(
      categoryId: 'stroke',
      layerAClinical:
          'cerebrovascular accident acute ischemic stroke intracranial hemorrhage transient ischemic attack hemiparesis hemiplegia dysarthria aphasia facial nerve palsy FAST deficit',
      layerBEnvironmental:
          'sudden morning onset waking up unable to move sitting at breakfast dropping teacup bathroom collapse sudden unsteadiness without trip',
      layerCBehavioral:
          'face drooping on one side lopsided face crooked smile slurred speech garbled words cannot speak arm weakness cannot lift arm arm drifting down dropping spoon dropping cup one-sided numbness hemiplegia sudden confusion loss of balance',
    ),
    'gastroenteritis': const CategorySemanticLayerProfile(
      categoryId: 'gastroenteritis',
      layerAClinical:
          'acute gastroenteritis foodborne illness bacterial toxin enteritis dehydration electrolyte depletion hypovolemia oral rehydration solution watery diarrhea puking',
      layerBEnvironmental:
          'bad food contaminated water spoiled food feast food street food stale meal bacterial contamination food poisoning',
      layerCBehavioral:
          'puking vomiting loose motions frequent watery stools abdominal cramps sunken eyes extreme thirst lethargy dizziness nausea dry mouth unable to keep fluids down',
    ),
    'food_poisoning': const CategorySemanticLayerProfile(
      categoryId: 'food_poisoning',
      layerAClinical:
          'acute gastroenteritis foodborne illness bacterial toxin enteritis dehydration electrolyte depletion hypovolemia oral rehydration solution watery diarrhea puking',
      layerBEnvironmental:
          'bad food contaminated water spoiled food feast food street food stale meal bacterial contamination food poisoning',
      layerCBehavioral:
          'puking vomiting loose motions frequent watery stools abdominal cramps sunken eyes extreme thirst lethargy dizziness nausea dry mouth unable to keep fluids down',
    ),
  };

  /// Initializes high-precision pre-computed reference vectors (centroids)
  /// seeded with the 3 distinct semantic layers (Clinical, Environmental, Behavioral)
  /// across all 9 emergency categories.
  void _initializeCategoryCentroids() {
    final kb = MedicalKnowledgeBase.instance;
    for (final entry in kb.categories.entries) {
      final category = entry.value;
      final categoryKey = entry.key;

      // Check if we have a structured 3-layer semantic profile
      final profile = _semanticProfiles[categoryKey] ??
          (categoryKey == 'stroke' ? _semanticProfiles['neurology'] : null);

      List<double> centroid;

      if (profile != null) {
        // Embed Layer A (Clinical), Layer B (Environmental), Layer C (Behavioral)
        final vecA = embedText(profile.layerAClinical);
        final vecB = embedText(profile.layerBEnvironmental);
        final vecC = embedText(profile.layerCBehavioral);

        // Also build standard knowledge base corpus
        final corpus = StringBuffer();
        corpus.write('${category.name} ${category.title} ${category.warning} ');
        corpus.write(category.actions.join(' '));
        corpus.write(' ');
        corpus.write(category.primaryTokens.join(' '));
        corpus.write(' ');
        corpus.write(category.contextualCues.join(' '));
        corpus.write(' ');
        corpus.write(category.sensorySigns.join(' '));
        corpus.write(' ');
        corpus.write(category.anchors.join(' '));
        corpus.write(' ');
        corpus.write(category.synonyms.join(' '));
        final vecCorpus = embedText(corpus.toString());

        // Cache layer embeddings for diagnostics
        _categoryLayerEmbeddings[categoryKey] = {
          'layer_a_clinical': vecA,
          'layer_b_environmental': vecB,
          'layer_c_behavioral': vecC,
          'corpus': vecCorpus,
        };

        // Combine weighted 3-layer dense vector
        final combined = List<double>.filled(vectorDimensions, 0.0);
        for (int i = 0; i < vectorDimensions; i++) {
          combined[i] =
              (0.35 * vecA[i]) +
              (0.35 * vecB[i]) +
              (0.35 * vecC[i]) +
              (0.20 * vecCorpus[i]);
        }
        centroid = _normalize(combined);
      } else {
        // Fallback for secondary categories (cpr, high_fever, pregnancy, gastroenteritis)
        final corpus = StringBuffer();
        corpus.write('${category.name} ${category.title} ${category.warning} ');
        corpus.write(category.actions.join(' '));
        corpus.write(' ');
        corpus.write(category.primaryTokens.join(' '));
        corpus.write(' ');
        corpus.write(category.contextualCues.join(' '));
        corpus.write(' ');
        corpus.write(category.sensorySigns.join(' '));
        corpus.write(' ');
        corpus.write(category.anchors.join(' '));
        corpus.write(' ');
        corpus.write(category.synonyms.join(' '));

        if (categoryKey == 'cpr') {
          corpus.write(
            ' cardiopulmonary resuscitation cpr chest compressions rescue breaths not breathing stopped breathing no pulse unresponsive cardiac arrest sudden collapse',
          );
        } else if (categoryKey == 'high_fever') {
          corpus.write(
            ' high fever malaria dengue mosquito bite shivering chills severe chills rigor febrile convulsion burning temperature violent shaking',
          );
        }

        centroid = embedText(corpus.toString());
      }

      _categoryCentroids[categoryKey] = _normalize(centroid);
    }
  }

  static const Set<String> _stopWords = {
    'a',
    'an',
    'the',
    'and',
    'or',
    'with',
    'for',
    'after',
    'from',
    'about',
    'just',
    'been',
    'this',
    'that',
    'were',
    'what',
    'when',
    'some',
    'there',
    'having',
    'feels',
    'feeling',
    'like',
    'in',
    'on',
    'at',
    'to',
    'of',
    'by',
    'is',
    'are',
    'was',
    'very',
    'it',
    'its',
    'has',
    'had',
    'have',
  };

  /// Checks if the query contains recognized medical or symptom cues
  bool _hasSymptomOrMedicalContext(String text) {
    final lower = text.toLowerCase();
    for (final key in _semanticLexicon.keys) {
      if (lower.contains(key)) return true;
    }
    for (final word in _vagueSymptomWords) {
      if (lower.contains(word)) return true;
    }
    for (final desc in MedicalKnowledgeBase.genericDescriptors) {
      if (lower.contains(desc)) return true;
    }
    return false;
  }

  /// Layer 1: Out-of-Domain (OOD) & Conversational Gate
  /// Intercepts non-medical inputs, casual greetings, bot inquiries, and keyboard spam
  /// before vector evaluation.
  OodGateResult evaluateOodGate(String query) {
    final clean = query.trim();
    final lower = clean.toLowerCase();

    // 1. Low input length / empty string gate
    if (clean.length < 4) {
      return const OodGateResult(
        isOod: true,
        reason: 'low_length',
        fallbackResponse:
            "I didn't quite catch that. Please describe the patient's symptoms or situation (e.g., 'slumped over with cold sweat' or 'swallowed farm pesticide') so I can provide immediate first-aid instructions.",
      );
    }

    // 2. Keyboard spam / non-word detection (repeated characters or no vowels)
    final alphaOnly = lower.replaceAll(RegExp(r'[^a-z]'), '');
    if (alphaOnly.isNotEmpty) {
      // Repetitive identical letters (e.g., 'aaaaa', 'zzzzz')
      if (RegExp(r'^(.)\1+$').hasMatch(alphaOnly)) {
        return const OodGateResult(
          isOod: true,
          reason: 'keyboard_spam',
          fallbackResponse:
              "It looks like an accidental key press. Please describe the emergency symptoms or accident details to receive instant first-aid guidance.",
        );
      }
      // Vowel-less non-words (excluding medical acronyms CPR / FAST)
      if (!alphaOnly.contains(RegExp(r'[aeiou]')) &&
          !alphaOnly.contains('cpr') &&
          !alphaOnly.contains('fast')) {
        return const OodGateResult(
          isOod: true,
          reason: 'keyboard_spam',
          fallbackResponse:
              "I couldn't recognize valid symptoms in your message. Please describe what happened to the patient (e.g., chest pain, snake bite, burns, difficulty breathing).",
        );
      }
    }

    // 3. First check if any medical keywords are present: if so, DO NOT intercept!
    bool containsMedicalCues = false;
    for (final phrase in _semanticLexicon.keys) {
      if (lower.contains(phrase)) {
        containsMedicalCues = true;
        break;
      }
    }

    if (containsMedicalCues) {
      return const OodGateResult(
        isOod: false,
        reason: 'medical_domain',
        fallbackResponse: '',
      );
    }

    // 4. Conversational / Identity / Greeting / Casual Chat patterns
    final casualPatterns = [
      'what is your name',
      'whats your name',
      'who are you',
      'what are you',
      'who made you',
      'what can you do',
      'tell me about yourself',
      'are you a doctor',
      'are you ai',
      'are you real',
      'how are you',
      'how are you doing',
      'how r u',
      'whats up',
      "what's up",
      'tell me a joke',
      'joke',
      'sing a song',
      'how is the weather',
      'weather today',
      'help with homework',
      'who is president',
      'thank you',
      'thanks',
      'bye',
      'goodbye',
      'see you',
      'test',
      'testing',
      'testing 123',
      'hello',
      'hi there',
      'hey there',
      'good morning',
      'good evening',
      'good afternoon',
      'namaste',
      'vanakkam',
    ];

    for (final pattern in casualPatterns) {
      if (lower == pattern ||
          lower.startsWith('$pattern ') ||
          lower.endsWith(' $pattern') ||
          lower.contains(pattern)) {
        return const OodGateResult(
          isOod: true,
          reason: 'conversational_greeting',
          fallbackResponse:
              "👋 Hello! I am NeuroSymptom AI, your offline emergency triage assistant.\n\n"
              "I analyze physical symptoms, behavioral signs, and injury mechanisms (such as chest pain, snake bites, severe burns, or bleeding) to provide immediate life-saving first aid instructions.\n\n"
              "Please describe what happened to the patient or what symptoms you observe.",
        );
      }
    }

    return const OodGateResult(
      isOod: false,
      reason: 'pass_to_vector',
      fallbackResponse: '',
    );
  }

  /// Projects an arbitrary textual query into a normalized 128-dimensional dense vector.
  List<double> embedText(String text) {
    final vector = List<double>.filled(vectorDimensions, 0.0);
    final clean = text.toLowerCase().trim();
    if (clean.isEmpty) {
      return vector;
    }

    // 1. Multi-word phrase matching (Max Anchor Weight: 3.5)
    for (final phrase in _semanticLexicon.keys) {
      if (phrase.contains(' ') && clean.contains(phrase)) {
        final dims = _semanticLexicon[phrase]!;
        for (final dim in dims) {
          vector[dim] += 3.5;
        }
      }
    }

    // 2. Tokenize into individual words
    final tokens = clean
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'));
    for (final token in tokens) {
      if (token.isEmpty || _stopWords.contains(token)) continue;

      if (_semanticLexicon.containsKey(token)) {
        final dims = _semanticLexicon[token]!;
        for (final dim in dims) {
          vector[dim] += 2.0;
        }
      } else {
        // 3. Subword & morphological root matching (single-token keys only)
        for (final entry in _semanticLexicon.entries) {
          if (!entry.key.contains(' ') && entry.key.length >= 4) {
            if (token.startsWith(entry.key) ||
                (token.length >= 5 && entry.key.startsWith(token))) {
              for (final dim in entry.value) {
                vector[dim] += 1.0;
              }
            }
          }
        }
      }
    }

    // 4. Character N-Gram hashing fallback: ONLY executed if no clinical dimensions matched
    final hasClinicalDimensions = vector.any((v) => v > 0.0);
    if (!hasClinicalDimensions) {
      for (final token in tokens) {
        if (token.length >= 3 && !_stopWords.contains(token)) {
          final hash = token.hashCode.abs() % vectorDimensions;
          vector[hash] += 0.5;
        }
      }
    }

    // 5. L2 Normalization to unit length (||v|| = 1.0)
    return _normalize(vector);
  }

  /// Calculates the Cosine Similarity between two dense vectors:
  /// cos(theta) = (A . B) / (||A|| * ||B||)
  /// Strictly clamped to [0.0, 1.0].
  double calculateCosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) return 0.0;
    double dotProduct = 0.0;
    double normA = 0.0;
    double normB = 0.0;

    for (int i = 0; i < a.length; i++) {
      dotProduct += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }

    if (normA <= 0.0 || normB <= 0.0) return 0.0;
    final magA = math.sqrt(normA);
    final magB = math.sqrt(normB);
    if (magA <= 0.0 || magB <= 0.0) return 0.0;

    final similarity = dotProduct / (magA * magB);
    return similarity.clamp(0.0, 1.0);
  }

  /// Set of negative modifier tokens that negate following clinical phrases
  static const Set<String> _negationTokens = {
    'no',
    'zero',
    'not',
    'without',
    'never',
    'denies',
    'denied',
    'none',
    'neither',
    'nor',
    'free',
    'negative',
    'absent',
  };

  /// Set of boundary tokens that reset negation scope
  static const Set<String> _clauseBoundaries = {
    '__break__',
    'but',
    'however',
    'although',
    'yet',
    'while',
    'then',
    'instead',
  };

  /// Normalizes input text into lowercase tokens, inserting '__break__' for clause-breaking punctuation.
  List<String> normalizeTokens(String text) {
    final preprocessed = text
        .toLowerCase()
        .replaceAll(RegExp(r'[,;\.\!\?]'), ' __break__ ')
        .replaceAll(RegExp(r'[^a-z0-9_\s]'), ' ');
    return preprocessed
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// Checks if a phrase occurs affirmatively in tokens (not negated by a preceding negative modifier).
  bool hasAffirmativePhrase(List<String> tokens, String phrase) {
    final phraseTokens = normalizeTokens(phrase)
        .where((t) => t != '__break__')
        .toList();
    if (phraseTokens.isEmpty || tokens.isEmpty) return false;
    final pLen = phraseTokens.length;

    for (int i = 0; i <= tokens.length - pLen; i++) {
      bool matches = true;
      for (int j = 0; j < pLen; j++) {
        if (tokens[i + j] != phraseTokens[j]) {
          matches = false;
          break;
        }
      }

      if (matches) {
        // Look back up to 3 tokens before index i
        bool isNegated = false;
        final lookbackStart = math.max(0, i - 3);
        for (int k = i - 1; k >= lookbackStart; k--) {
          if (_clauseBoundaries.contains(tokens[k])) {
            break; // Boundary encountered; negation does not cross
          }
          if (_negationTokens.contains(tokens[k])) {
            isNegated = true;
            break;
          }
        }

        if (!isNegated) {
          return true;
        }
      }
    }

    return false;
  }

  /// Checks if any phrase in [phrases] occurs affirmatively in [tokens].
  bool hasAffirmativeAny(List<String> tokens, List<String> phrases) {
    for (final phrase in phrases) {
      if (hasAffirmativePhrase(tokens, phrase)) {
        return true;
      }
    }
    return false;
  }

  /// Layer 2.5: Negation-Aware Red-Flag Pre-Filter Matrix
  /// Runs alongside vector similarity to intercept multi-symptom distractor failures
  /// and apply calibrated soft multipliers (1.3x to 1.5x) to high-priority systemic emergencies
  /// (Cardiac, Stroke, Respiratory, Poisoning) while strictly clamping scores <= 1.0.
  Map<String, double> applyRedFlagPreFilter(
    String query,
    Map<String, double> rawScores,
  ) {
    final adjusted = Map<String, double>.from(rawScores);
    final tokens = normalizeTokens(query);

    // 1. Systemic Collapse & Cardiac / CPR Red Flags
    final hasCardiacRedFlags = hasAffirmativeAny(tokens, [
      'cold sweat',
      'profuse cold sweat',
      'elephant on chest',
      'crushing chest',
      'clutching chest',
      'gripping chest',
      'tight chest',
      'chest pressure',
      'chest pain',
      'heart attack',
      'cardiac arrest',
    ]);

    final hasAcuteCollapse = hasAffirmativeAny(tokens, [
      'slumped over',
      'slumped forward',
      'collapsed',
      'sudden collapse',
      'unresponsive',
      'unconscious',
      'motionless',
      'lifeless',
      'no pulse',
      'stopped breathing',
      'not breathing',
    ]);

    if (hasCardiacRedFlags || hasAcuteCollapse) {
      if (hasCardiacRedFlags) {
        adjusted['heart_attack'] =
            ((adjusted['heart_attack'] ?? 0.0) * 1.40).clamp(0.0, 1.0);
      }
      if (hasAcuteCollapse) {
        adjusted['cpr'] = ((adjusted['cpr'] ?? 0.0) * 1.40).clamp(0.0, 1.0);
        if (!hasCardiacRedFlags && (adjusted['heart_attack'] ?? 0.0) > 0.0) {
          adjusted['heart_attack'] =
              ((adjusted['heart_attack'] ?? 0.0) * 1.30).clamp(0.0, 1.0);
        }
      }
    }

    // 2. Focal Neurological / Stroke (FAST) Red Flags
    final hasStrokeRedFlags = hasAffirmativeAny(tokens, [
      'facial droop',
      'face droop',
      'face drooping',
      'facial drooping',
      'facial palsy',
      'crooked smile',
      'asymmetrical smile',
      'lopsided face',
      'slurred speech',
      'cannot speak',
      'cant speak',
      'garbled speech',
      'one sided weakness',
      'one-sided weakness',
      'arm weakness',
      'cannot lift arm',
      'cant lift arm',
      'arm drifting',
      'arm limp',
      'limp arm',
      'hemiplegia',
      'hemiparesis',
      'fast deficit',
      'stroke',
    ]);

    if (hasStrokeRedFlags) {
      if (adjusted.containsKey('stroke')) {
        adjusted['stroke'] =
            ((adjusted['stroke'] ?? 0.0) * 1.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('neurology')) {
        adjusted['neurology'] =
            ((adjusted['neurology'] ?? 0.0) * 1.40).clamp(0.0, 1.0);
      }
    }

    // 3. Respiratory Distress / Airway Obstruction Red Flags
    final hasRespiratoryRedFlags = hasAffirmativeAny(tokens, [
      'cannot breathe',
      'cant breathe',
      'struggling to breathe',
      'unable to breathe',
      'blue lips',
      'cyanosis',
      'turning blue',
      'stridor',
      'choking on food',
      'food stuck in throat',
      'air hunger',
      'silent choking',
      'gasping for breath',
      'gasping for air',
      'wheezing',
      'airway blocked',
      'suffocating',
      'shortness of breath',
    ]);

    if (hasRespiratoryRedFlags) {
      if (adjusted.containsKey('respiratory_distress')) {
        adjusted['respiratory_distress'] =
            ((adjusted['respiratory_distress'] ?? 0.0) * 1.35).clamp(0.0, 1.0);
      }
    }

    // 4. Acute Poisoning / Toxic Ingestion Red Flags
    final hasPoisoningRedFlags = hasAffirmativeAny(tokens, [
      'swallowed pesticide',
      'drank pesticide',
      'pesticide',
      'insecticide',
      'organophosphate',
      'paraquat',
      'weedicide',
      'swallowed poison',
      'drank poison',
      'poisoning',
      'chemical vapor',
      'toxic gas',
      'solvent fumes',
      'paint thinner',
      'cleaning chemicals',
      'frothing at mouth',
      'froth from mouth',
      'foaming at mouth',
      'salivation',
    ]);

    if (hasPoisoningRedFlags) {
      if (adjusted.containsKey('poisoning')) {
        adjusted['poisoning'] =
            ((adjusted['poisoning'] ?? 0.0) * 1.40).clamp(0.0, 1.0);
      }
    }

    // 5. Multi-Symptom Distractor Resolution:
    // If acute systemic collapse or critical emergency co-occurs with a local peripheral injury
    // (e.g., minor burn, cut, sore limb), prioritize life-threatening systemic collapse
    // and dampen peripheral distractors.
    final hasAnySystemicLifeThreat = hasCardiacRedFlags ||
        hasAcuteCollapse ||
        hasStrokeRedFlags ||
        hasRespiratoryRedFlags ||
        hasPoisoningRedFlags;

    final hasPeripheralDistractor = hasAffirmativeAny(tokens, [
      'burned finger',
      'burn',
      'burned',
      'burns',
      'scald',
      'cut finger',
      'cut on hand',
      'minor cut',
      'small cut',
      'scratch',
      'bruise',
      'sore limb',
    ]);

    if (hasAnySystemicLifeThreat && hasPeripheralDistractor) {
      // Moderately dampen peripheral distractor scores to prevent distractor overrides
      if (adjusted.containsKey('burns') &&
          !hasAffirmativeAny(tokens, [
            'charred',
            'leather skin',
            'greyish-white',
            'third degree',
          ])) {
        adjusted['burns'] = ((adjusted['burns'] ?? 0.0) * 0.70).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('fracture') &&
          !hasAffirmativeAny(tokens, [
            'protruding bone',
            'compound fracture',
            'crooked bone',
          ])) {
        adjusted['fracture'] =
            ((adjusted['fracture'] ?? 0.0) * 0.70).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('bleeding') &&
          !hasAffirmativeAny(tokens, [
            'spurting',
            'gushing',
            'arterial blood',
            'pool of blood',
          ])) {
        adjusted['bleeding'] =
            ((adjusted['bleeding'] ?? 0.0) * 0.75).clamp(0.0, 1.0);
      }
    }

    // Final safety clamp on all scores: strictly [0.0, 1.0]
    for (final key in adjusted.keys.toList()) {
      adjusted[key] = adjusted[key]!.clamp(0.0, 1.0);
    }

    return adjusted;
  }

  /// Layer 3: Rule-Based Cross-Bleeding Correction Matrix
  /// Implements conditional score adjustments, boosts, and penalties to prevent
  /// overlapping misroutes across emergency domains.
  /// All outputs are strictly clamped to [0.0, 1.0].
  Map<String, double> applyCrossBleedingCorrections(
    String query,
    Map<String, double> rawScores,
  ) {
    final adjusted = Map<String, double>.from(rawScores);
    final tokens = normalizeTokens(query);

    // Rule 1: Motor Ataxia / Disorientation / Staggering + Thermal / Sun Cues -> Exclusively Heat Stroke
    // (NEVER Bone Fracture or Neurology)
    final hasThermalCues = hasAffirmativeAny(tokens, [
      'sun',
      'heat',
      'hot',
      'midday',
      'noon',
      'blazing',
      'scorching',
      'baking',
      'stopped sweating',
      'anhidrosis',
      'oven',
      'dry hot skin',
      'heat stroke',
      'sunstroke',
      'hyperthermia',
      'heat exhaustion',
    ]);

    final hasExplicitFracture = hasAffirmativeAny(tokens, [
      'bone',
      'fracture',
      'broken bone',
      'broken bones',
      'compound',
      'crepitus',
      'protruding',
      'crooked bone',
      'splint',
      'bent unnaturally',
    ]);

    final hasAtaxiaDisorientation = hasAffirmativeAny(tokens, [
      'ataxia',
      'motor ataxia',
      'stagger',
      'staggering',
      'muttering',
      'nonsense',
      'gibberish',
      'delirium',
      'delirious',
      'confus',
      'hallucinat',
      'sideways',
    ]);

    if (hasThermalCues) {
      adjusted['heat_stroke'] =
          ((adjusted['heat_stroke'] ?? 0.0) + 0.35).clamp(0.0, 1.0);
      // Guarantee environmental heat illnesses NEVER map to bone fractures
      if (!hasExplicitFracture && adjusted.containsKey('fracture')) {
        adjusted['fracture'] = (adjusted['fracture']! - 0.50).clamp(0.0, 1.0);
      }
      if (hasAtaxiaDisorientation) {
        if (adjusted.containsKey('neurology')) {
          adjusted['neurology'] =
              (adjusted['neurology']! - 0.30).clamp(0.0, 1.0);
        }
        if (adjusted.containsKey('stroke')) {
          adjusted['stroke'] = (adjusted['stroke']! - 0.30).clamp(0.0, 1.0);
        }
        if (adjusted.containsKey('high_fever')) {
          adjusted['high_fever'] =
              (adjusted['high_fever']! - 0.25).clamp(0.0, 1.0);
        }
      }
    }

    // Rule 2: Burns vs Cardiac / Shock / Airway Collapse
    final hasCardiacChest = hasAffirmativeAny(tokens, [
      'chest',
      'heart',
      'cold sweat',
      'elephant on chest',
      'clutching chest',
      'chest pain',
    ]);

    final hasAcuteAirwayEmergency = hasAffirmativeAny(tokens, [
      'cannot breathe',
      'cant breathe',
      'struggling to breathe',
      'unable to breathe',
      'blue lips',
      'cyanosis',
      'turning blue',
      'choking',
      'gasping for breath',
      'suffocating',
    ]);

    final hasBurnCues = hasAffirmativeAny(tokens, [
      'burn',
      'scald',
      'hot oil',
      'boiling',
      'metal bar',
      'hot metal',
      'leather',
      'greyish-white',
      'greyish white',
      'charred',
      'skin stiffness',
      'stiff skin',
      'oven',
      'stove',
      'silencer',
      'exhaust pipe',
    ]);

    final hasSystemicDistress = hasAffirmativeAny(tokens, [
      'dizzy',
      'dizziness',
      'faint',
      'fainting',
      'lightheaded',
      'sweat',
      'cold sweat',
      'passed out',
      'unconscious',
      'blackout',
      'collapse',
      'chest tightness',
      'chest heaviness',
      'short of breath',
      'shortness of breath',
      'breathless',
    ]);

    if (hasCardiacChest) {
      adjusted['heart_attack'] =
          ((adjusted['heart_attack'] ?? 0.0) + 0.35).clamp(0.0, 1.0);
      if (!hasBurnCues && adjusted.containsKey('burns')) {
        adjusted['burns'] = (adjusted['burns']! - 0.50).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('respiratory_distress')) {
        adjusted['respiratory_distress'] =
            (adjusted['respiratory_distress']! - 0.30).clamp(0.0, 1.0);
      }
    } else if (hasAcuteAirwayEmergency) {
      if (!hasBurnCues && adjusted.containsKey('burns')) {
        adjusted['burns'] = (adjusted['burns']! - 0.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('respiratory_distress')) {
        adjusted['respiratory_distress'] =
            ((adjusted['respiratory_distress'] ?? 0.0) + 0.35).clamp(0.0, 1.0);
      }
    }

    if (hasBurnCues) {
      adjusted['burns'] = ((adjusted['burns'] ?? 0.0) + 0.30).clamp(0.0, 1.0);
      if (!hasCardiacChest && !hasSystemicDistress && adjusted.containsKey('heart_attack')) {
        adjusted['heart_attack'] =
            (adjusted['heart_attack']! - 0.35).clamp(0.0, 1.0);
      }
      if (hasSystemicDistress) {
        adjusted['heart_attack'] =
            ((adjusted['heart_attack'] ?? 0.0) + 0.28).clamp(0.0, 1.0);
      }
      if (!hasSystemicDistress && adjusted.containsKey('cpr')) {
        adjusted['cpr'] = (adjusted['cpr']! - 0.25).clamp(0.0, 1.0);
      }
    }

    // Rule 3: Snake Bite vs Neurology / Cardiac
    final hasSnakeCues = hasAffirmativeAny(tokens, [
          'snake',
          'viper',
          'cobra',
          'krait',
          'fang',
          'puncture',
          'pinprick',
          'two dots',
          'two holes',
          'scaly',
          'antivenom',
        ]) ||
        (hasAffirmativeAny(tokens, ['grass']) &&
            hasAffirmativeAny(tokens, ['bite', 'prick']));

    if (hasSnakeCues) {
      adjusted['snake_bite'] =
          ((adjusted['snake_bite'] ?? 0.0) + 0.30).clamp(0.0, 1.0);
      if (adjusted.containsKey('neurology')) {
        adjusted['neurology'] =
            (adjusted['neurology']! - 0.30).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('stroke')) {
        adjusted['stroke'] = (adjusted['stroke']! - 0.30).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('heart_attack')) {
        adjusted['heart_attack'] =
            (adjusted['heart_attack']! - 0.35).clamp(0.0, 1.0);
      }
    }

    // Rule 4: Poisoning / Toxic Chemical / Solvent Exposure vs Mechanical Choking & Asthma
    final hasChemicalCues = hasAffirmativeAny(tokens, [
      'pesticide',
      'insecticide',
      'poison',
      'crop spray',
      'organophosphate',
      'paraquat',
      'weedicide',
      'herbicide',
      'chemical',
      'toxic',
      'solvent',
      'fume',
      'fumes',
      'vapor',
      'vapors',
      'vapour',
      'vapours',
      'paint thinner',
      'thinner',
      'bleach',
      'ammonia',
      'chlorine',
      'acid fumes',
      'hazardous',
      'hazmat',
      'cleaning chemical',
      'froth',
      'foaming',
      'salivation',
    ]);

    final hasMechanicalChokingOrAsthma = hasAffirmativeAny(tokens, [
      'choking on food',
      'food stuck',
      'object stuck',
      'swallowed coin',
      'swallowed toy',
      'asthma',
      'inhaler',
      'salbutamol',
    ]);

    if (hasChemicalCues) {
      adjusted['poisoning'] =
          ((adjusted['poisoning'] ?? 0.0) + 0.35).clamp(0.0, 1.0);
      // Isolate chemical/solvent exposures so chemical vapor incidents NEVER trigger
      // mechanical choking or asthma templates (Heimlich / Salbutamol)
      if (!hasMechanicalChokingOrAsthma &&
          adjusted.containsKey('respiratory_distress')) {
        adjusted['respiratory_distress'] =
            (adjusted['respiratory_distress']! - 0.50).clamp(0.0, 1.0);
      }
      final hasThermalContact = hasAffirmativeAny(tokens, [
        'fire',
        'flame',
        'boiling water',
        'hot oil',
        'scald',
        'charred',
      ]);
      if (!hasThermalContact && adjusted.containsKey('burns')) {
        adjusted['burns'] = (adjusted['burns']! - 0.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('fracture')) {
        adjusted['fracture'] = (adjusted['fracture']! - 0.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('heart_attack')) {
        adjusted['heart_attack'] =
            (adjusted['heart_attack']! - 0.30).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('cpr')) {
        adjusted['cpr'] = (adjusted['cpr']! - 0.30).clamp(0.0, 1.0);
      }
    }

    // Rule 5: Arterial Bleeding vs Bone Fracture
    final hasArterialBleeding = hasAffirmativeAny(tokens, [
      'spurting',
      'gushing',
      'arterial',
      'pulsing blood',
      'pool of blood',
      'deep cut',
      'laceration',
      'tourniquet',
    ]);
    final hasBoneDeformity = hasAffirmativeAny(tokens, [
      'bone',
      'fracture',
      'protruding',
      'crepitus',
      'crooked',
      'bent unnaturally',
      'splint',
    ]);

    if (hasArterialBleeding && !hasBoneDeformity) {
      adjusted['bleeding'] =
          ((adjusted['bleeding'] ?? 0.0) + 0.25).clamp(0.0, 1.0);
      if (adjusted.containsKey('fracture')) {
        adjusted['fracture'] = (adjusted['fracture']! - 0.30).clamp(0.0, 1.0);
      }
    }

    // Rule 6: Focal Neurological (FAST) vs Bone Fracture & Heat Stroke
    final hasTrueFocalNeurological = hasAffirmativeAny(tokens, [
      'face droop',
      'face drooping',
      'facial droop',
      'facial drooping',
      'facial palsy',
      'crooked smile',
      'asymmetrical smile',
      'lopsided',
      'slurred speech',
      'slurring',
      'cannot speak',
      'garbled',
      'one sided',
      'one-sided',
      'hemiplegia',
      'hemiparesis',
      'fast deficit',
    ]);

    final hasNeurologicalCues = hasTrueFocalNeurological ||
        hasAffirmativeAny(tokens, [
          'stroke',
          'paralysis',
          'paralyzed',
          'arm weakness',
          'cannot lift arm',
          'cant lift arm',
          'arm limp',
          'limp arm',
          'leg limp',
          'limp leg',
          'dropped cup',
          'dropped spoon',
          'dropping things',
          'loss of balance',
          'loss of coordination',
          'unsteady gait',
        ]) ||
        (!hasCardiacChest &&
            hasAffirmativeAny(tokens, [
              'numbness',
              'numb',
              'arm numb',
              'leg numb',
            ]));

    if (hasNeurologicalCues && (!hasCardiacChest || hasTrueFocalNeurological)) {
      if (adjusted.containsKey('neurology')) {
        adjusted['neurology'] =
            (adjusted['neurology']! + 0.35).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('stroke')) {
        adjusted['stroke'] = (adjusted['stroke']! + 0.35).clamp(0.0, 1.0);
      }
      // Guarantee neurological symptoms NEVER map to bone fractures
      if (!hasExplicitFracture && adjusted.containsKey('fracture')) {
        adjusted['fracture'] = (adjusted['fracture']! - 0.50).clamp(0.0, 1.0);
      }
      if (!hasThermalCues && adjusted.containsKey('heat_stroke')) {
        adjusted['heat_stroke'] =
            (adjusted['heat_stroke']! - 0.35).clamp(0.0, 1.0);
      }
    } else if (hasCardiacChest && !hasTrueFocalNeurological) {
      if (adjusted.containsKey('stroke')) {
        adjusted['stroke'] = (adjusted['stroke']! - 0.30).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('neurology')) {
        adjusted['neurology'] =
            (adjusted['neurology']! - 0.30).clamp(0.0, 1.0);
      }
    }

    // Rule 7: Anhidrosis (Heat Stroke) vs Shivering / Rigors (Fever)
    final hasAnhidrosis = hasAffirmativeAny(tokens, [
      'stopped sweating',
      'anhidrosis',
      'no moisture',
      'cannot sweat',
      'dry hot skin',
    ]);
    final hasFebrileChills = hasAffirmativeAny(tokens, [
      'shivering',
      'chills',
      'rigor',
      'mosquito bite',
    ]);

    if (hasAnhidrosis && !hasFebrileChills) {
      adjusted['heat_stroke'] =
          ((adjusted['heat_stroke'] ?? 0.0) + 0.25).clamp(0.0, 1.0);
      if (adjusted.containsKey('high_fever')) {
        adjusted['high_fever'] =
            (adjusted['high_fever']! - 0.30).clamp(0.0, 1.0);
      }
    } else if (hasFebrileChills && !hasAnhidrosis) {
      if (adjusted.containsKey('high_fever')) {
        adjusted['high_fever'] =
            (adjusted['high_fever']! + 0.25).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('heat_stroke')) {
        adjusted['heat_stroke'] =
            (adjusted['heat_stroke']! - 0.30).clamp(0.0, 1.0);
      }
    }

    // Rule 8: Food Poisoning & Gastroenteritis
    final hasGastroCues = hasAffirmativeAny(tokens, [
      'puking',
      'puke',
      'vomit',
      'vomiting',
      'loose motion',
      'loose motions',
      'diarrhea',
      'diarrhoea',
      'bad food',
      'spoiled food',
      'food poisoning',
      'watery stool',
      'stomach cramps',
    ]);

    if (hasGastroCues) {
      if (adjusted.containsKey('gastroenteritis')) {
        adjusted['gastroenteritis'] =
            (adjusted['gastroenteritis']! + 0.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('food_poisoning')) {
        adjusted['food_poisoning'] =
            (adjusted['food_poisoning']! + 0.40).clamp(0.0, 1.0);
      }
      if (!hasChemicalCues && adjusted.containsKey('poisoning')) {
        adjusted['poisoning'] =
            (adjusted['poisoning']! - 0.30).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('fracture')) {
        adjusted['fracture'] = (adjusted['fracture']! - 0.40).clamp(0.0, 1.0);
      }
      if (adjusted.containsKey('heart_attack')) {
        adjusted['heart_attack'] =
            (adjusted['heart_attack']! - 0.30).clamp(0.0, 1.0);
      }
    }

    // Rule 9: Obstetric / Pregnancy Emergency isolation
    final hasPregnancyCues = hasAffirmativeAny(tokens, [
      'pregnant',
      'pregnancy',
      'labor',
      'contractions',
      'water broke',
      'trimester',
      'fetus',
      'baby kicking',
      'placenta',
      'vaginal bleed',
      'vaginal bleeding',
    ]);
    if (!hasPregnancyCues && adjusted.containsKey('pregnancy_emergency')) {
      adjusted['pregnancy_emergency'] =
          (adjusted['pregnancy_emergency']! - 0.45).clamp(0.0, 1.0);
    }

    // Strict safety clamp ensuring every score is within [0.0, 1.0]
    for (final key in adjusted.keys.toList()) {
      adjusted[key] = adjusted[key]!.clamp(0.0, 1.0);
    }

    return adjusted;
  }

  /// Converts cosine similarity to calibrated 0-100% confidence percentage.
  /// 0.44+ raw similarity -> >= 60.0% (High Confidence)
  /// 0.16 to 0.43 -> 35.0% to 59.9% (Low Confidence Top-3 Match)
  /// < 0.16 -> < 35.0% (OOD Fallback)
  double similarityToPercentage(
    double rawSimilarity, {
    bool hasContext = true,
  }) {
    final clampedSim = rawSimilarity.clamp(0.0, 1.0);
    if (clampedSim <= 0.0) return 0.0;
    if (!hasContext) {
      // Pure non-medical / non-symptom queries capped below 35%
      return (clampedSim * 35.0).clamp(0.0, 30.0);
    }
    final pct = ((clampedSim + 0.25) / 1.15) * 100.0;
    return pct.clamp(0.0, 100.0);
  }

  /// Layer 4: Top-K Ranked Multi-Match Evaluation
  /// Evaluates an emergency query across all categories using the 4-layer architecture.
  /// Layer 4: Top-K Ranked Multi-Match Evaluation & Dynamic Clarification Ambiguity
  /// Evaluates an emergency query across all categories using the 4-layer architecture.
  SemanticMatchResult matchEmergencyQuery(
    String query, {
    String? boostCategoryId,
    double boostWeight = 0.0,
    bool enableAmbiguityCheck = true,
  }) {
    final kb = MedicalKnowledgeBase.instance;
    final defaultCategory = kb.categories['heart_attack']!;

    // -------------------------------------------------------------
    // LAYER 1: Out-of-Domain & Conversational Gate
    // -------------------------------------------------------------
    final oodCheck = evaluateOodGate(query);
    if (oodCheck.isOod) {
      return SemanticMatchResult(
        category: defaultCategory,
        cosineSimilarity: 0.0,
        matchPercentage: 0.0,
        isHighConfidence: false,
        isLowConfidence: true,
        isOutOfDomain: true,
        conversationalFallback: oodCheck.fallbackResponse,
        badgeText: '💬 Conversational / Out-of-Domain',
        warningFlag:
            '⚠️ Conversational input detected. Please describe physical symptoms.',
        topRankedMatches: const [],
        allRankedCategories: const [],
        detectedSemanticThemes: const ['Conversational / Non-Medical'],
        queryVector: List<double>.filled(vectorDimensions, 0.0),
      );
    }

    // -------------------------------------------------------------
    // LAYER 2: Vector Embedding & Multi-Category Similarity
    // -------------------------------------------------------------
    final queryVec = embedText(query);
    final hasContext = _hasSymptomOrMedicalContext(query);
    final rawScores = <String, double>{};

    for (final categoryId in _categoryCentroids.keys) {
      final centroid = _categoryCentroids[categoryId]!;
      final similarity = calculateCosineSimilarity(queryVec, centroid);
      rawScores[categoryId] = similarity;
    }

    // -------------------------------------------------------------
    // LAYER 3A: Negation-Aware Red-Flag Pre-Filter Matrix
    // -------------------------------------------------------------
    final preFilteredScores = applyRedFlagPreFilter(query, rawScores);

    // -------------------------------------------------------------
    // LAYER 3B: Rule-Based Cross-Bleeding Correction Matrix
    // -------------------------------------------------------------
    final correctedScores =
        applyCrossBleedingCorrections(query, preFilteredScores);

    // Build candidate scores list with strict mathematical clamps [0.0, 1.0]
    final candidateScores = <SemanticCandidateScore>[];
    for (final entry in correctedScores.entries) {
      final catId = entry.key;
      double rawSim = entry.value.clamp(0.0, 1.0);

      // Dynamic Score Re-Weighting if a clarification option was selected
      if (boostCategoryId != null) {
        if (catId == boostCategoryId) {
          rawSim = (rawSim + boostWeight).clamp(0.0, 1.0);
        } else if (boostWeight > 0) {
          rawSim = (rawSim - (boostWeight * 0.35)).clamp(0.0, 1.0);
        }
      }

      final pct = similarityToPercentage(rawSim, hasContext: hasContext);
      final categoryData = kb.categories[catId] ?? defaultCategory;

      candidateScores.add(
        SemanticCandidateScore(
          categoryId: catId,
          categoryName: categoryData.name,
          similarity: rawSim,
          matchPercentage: double.parse(pct.toStringAsFixed(1)),
          isAboveThreshold: pct >= confidenceThreshold,
          guideId: categoryData.guideId,
          warningSnippet: categoryData.warning,
        ),
      );
    }

    // Sort descending by similarity
    candidateScores.sort((a, b) => b.similarity.compareTo(a.similarity));

    // Assign ranking indices (1, 2, 3...)
    final rankedCandidates = <SemanticCandidateScore>[];
    for (int i = 0; i < candidateScores.length; i++) {
      final c = candidateScores[i];
      rankedCandidates.add(
        SemanticCandidateScore(
          rank: i + 1,
          categoryId: c.categoryId,
          categoryName: c.categoryName,
          similarity: c.similarity,
          matchPercentage: c.matchPercentage,
          isAboveThreshold: c.isAboveThreshold,
          guideId: c.guideId,
          warningSnippet: c.warningSnippet,
        ),
      );
    }

    final bestCandidate = rankedCandidates.first;
    final bestCategory =
        kb.categories[bestCandidate.categoryId] ?? defaultCategory;

    // -------------------------------------------------------------
    // LAYER 4: Top-K Extraction & Confidence Thresholds
    // -------------------------------------------------------------
    // Extract distinct Top 3 candidates (avoiding duplicate guides/titles)
    final top3 = <SemanticCandidateScore>[];
    final seenGuides = <String>{};

    for (final candidate in rankedCandidates) {
      final guide = candidate.guideId ?? candidate.categoryId;
      if (!seenGuides.contains(guide)) {
        seenGuides.add(guide);
        top3.add(
          SemanticCandidateScore(
            rank: top3.length + 1,
            categoryId: candidate.categoryId,
            categoryName: candidate.categoryName,
            similarity: candidate.similarity,
            matchPercentage: candidate.matchPercentage,
            isAboveThreshold: candidate.isAboveThreshold,
            guideId: candidate.guideId,
            warningSnippet: candidate.warningSnippet,
          ),
        );
        if (top3.length == 3) break;
      }
    }

    // Fallback if less than 3 unique guides
    while (top3.length < 3 && top3.length < rankedCandidates.length) {
      final next = rankedCandidates[top3.length];
      top3.add(
        SemanticCandidateScore(
          rank: top3.length + 1,
          categoryId: next.categoryId,
          categoryName: next.categoryName,
          similarity: next.similarity,
          matchPercentage: next.matchPercentage,
          isAboveThreshold: next.isAboveThreshold,
          guideId: next.guideId,
          warningSnippet: next.warningSnippet,
        ),
      );
    }

    final themes = _extractThemes(queryVec);

    // -------------------------------------------------------------
    // LAYER 4B: Semantic Ambiguity & Multi-Symptom Overlap Detection
    // -------------------------------------------------------------
    bool isAmbiguous = false;
    FollowUpClarification? clarification;

    if (enableAmbiguityCheck && top3.length >= 2 && !oodCheck.isOod) {
      const systemicCategories = {
        'heart_attack',
        'cpr',
        'stroke',
        'neurology',
        'respiratory_distress',
        'poisoning',
        'heat_stroke',
        'pregnancy_emergency',
        'high_fever',
      };
      const localizedTraumaCategories = {
        'burns',
        'fracture',
        'bleeding',
        'snakebite',
      };

      // Find highest ranking systemic and localized trauma candidates among top differentials
      final systemicCandidates =
          top3.where((c) => systemicCategories.contains(c.categoryId)).toList();
      final traumaCandidates = top3
          .where((c) => localizedTraumaCategories.contains(c.categoryId))
          .toList();

      if (systemicCandidates.isNotEmpty && traumaCandidates.isNotEmpty) {
        final topSystemic = systemicCandidates.first;
        final topTrauma = traumaCandidates.first;
        final deltaPct =
            (topSystemic.matchPercentage - topTrauma.matchPercentage).abs();

        // Close margin delta <= 15% between localized trauma and systemic emergency
        // with viable emergency signal (at least 40% match on the leading candidate)
        if (deltaPct <= 15.0 &&
            (topSystemic.matchPercentage >= 40.0 ||
                topTrauma.matchPercentage >= 40.0)) {
          isAmbiguous = true;
          clarification = _generateClarificationPrompt(
            query,
            top3[0],
            top3[0].categoryId == topSystemic.categoryId
                ? topTrauma
                : topSystemic,
            deltaPct,
          );
        }
      }
    }

    // Zero suppression: NEVER suppress, block, or hide results based on low confidence scores.
    // Pure non-medical queries with no symptom context and score < 35% trigger OOD fallback.
    // All queries with symptom or health context immediately render the top-1 triage card.
    if (!hasContext && bestCandidate.matchPercentage < lowConfidenceThreshold) {
      return SemanticMatchResult(
        category: bestCategory,
        cosineSimilarity: bestCandidate.similarity,
        matchPercentage: bestCandidate.matchPercentage,
        isHighConfidence: false,
        isLowConfidence: true,
        isOutOfDomain: true,
        conversationalFallback:
            "I couldn't detect clear emergency or medical symptoms from your description (Score: ${bestCandidate.matchPercentage.toStringAsFixed(0)}%).\n\n"
            "If this is an urgent health crisis, please call 108 immediately or describe the physical symptoms in more detail (such as breathing distress, chest pain, burns, or bleeding).",
        badgeText: '💬 Conversational / Out-of-Domain',
        warningFlag:
            '⚠️ [LOW CONFIDENCE MATCH - ${bestCandidate.matchPercentage.toStringAsFixed(0)}%] - Please verify symptoms manually',
        topRankedMatches: top3,
        allRankedCategories: rankedCandidates,
        detectedSemanticThemes: themes,
        queryVector: queryVec,
        isAmbiguous: isAmbiguous,
        followUpClarification: clarification,
      );
    }

    // Confidence tiers (< 60% triggers low confidence warning banner)
    final isHigh = bestCandidate.matchPercentage >= confidenceThreshold;
    final isLow = !isHigh;

    final badge = isHigh
        ? '🎯 High Semantic Match (${bestCandidate.matchPercentage.toStringAsFixed(0)}%)'
        : '⚠️ Low Confidence Match (${bestCandidate.matchPercentage.toStringAsFixed(0)}%)';

    final warning = isLow
        ? '⚠️ [LOW CONFIDENCE MATCH - ${bestCandidate.matchPercentage.toStringAsFixed(0)}%] — Low Confidence Match — Please verify symptoms manually'
        : '';

    return SemanticMatchResult(
      category: bestCategory,
      cosineSimilarity: bestCandidate.similarity.clamp(0.0, 1.0),
      matchPercentage: bestCandidate.matchPercentage.clamp(0.0, 100.0),
      isHighConfidence: isHigh,
      isLowConfidence: isLow,
      isOutOfDomain: false,
      badgeText: badge,
      warningFlag: warning,
      topRankedMatches: top3,
      allRankedCategories: rankedCandidates,
      detectedSemanticThemes: themes,
      queryVector: queryVec,
      isAmbiguous: isAmbiguous,
      followUpClarification: clarification,
    );
  }

  /// Resolves an ambiguous triage query using the selected clarification option,
  /// boosting the chosen partition weight and returning the verified emergency match.
  SemanticMatchResult resolveClarification({
    required String originalQuery,
    required ClarificationOption selectedOption,
  }) {
    final enrichedQuery = '$originalQuery ${selectedOption.clarificationText}';
    return matchEmergencyQuery(
      enrichedQuery,
      boostCategoryId: selectedOption.boostedCategoryId,
      boostWeight: selectedOption.boostWeight,
      enableAmbiguityCheck: false,
    );
  }

  FollowUpClarification _generateClarificationPrompt(
    String query,
    SemanticCandidateScore c1,
    SemanticCandidateScore c2,
    double deltaPct,
  ) {
    const systemicCategories = {
      'heart_attack',
      'cpr',
      'stroke',
      'neurology',
      'respiratory_distress',
      'poisoning',
      'heat_stroke',
    };
    final c1IsSystemic = systemicCategories.contains(c1.categoryId);
    final c2IsSystemic = systemicCategories.contains(c2.categoryId);

    // Identify which candidate is systemic (if any) and which is localized trauma
    final systemicCand = c1IsSystemic ? c1 : (c2IsSystemic ? c2 : null);
    final localizedCand = !c1IsSystemic ? c1 : (!c2IsSystemic ? c2 : null);

    String question;
    List<ClarificationOption> options;

    if (systemicCand != null && localizedCand != null) {
      // Trauma vs systemic ambiguity
      if (systemicCand.categoryId == 'heart_attack' ||
          systemicCand.categoryId == 'cpr') {
        question =
            'Is the patient experiencing chest heaviness, difficulty breathing, or dizziness right now, or is it strictly localized ${localizedCand.categoryName.toLowerCase()}?';
        options = [
          ClarificationOption(
            label: '⚠️ Yes, chest pain / breathing difficulty',
            boostedCategoryId: systemicCand.categoryId,
            boostWeight: 0.40,
            clarificationText:
                'Severe systemic chest distress or collapse confirmed',
          ),
          ClarificationOption(
            label: '🩹 No, only localized ${localizedCand.categoryName.toLowerCase()}',
            boostedCategoryId: localizedCand.categoryId,
            boostWeight: 0.35,
            clarificationText:
                'Isolated physical trauma without systemic collapse',
          ),
          ClarificationOption(
            label: '🚨 Both are present / Patient unresponsive',
            boostedCategoryId: systemicCand.categoryId,
            boostWeight: 0.45,
            clarificationText:
                'Critical systemic emergency with concurrent trauma',
          ),
        ];
      } else if (systemicCand.categoryId == 'respiratory_distress') {
        question =
            'Is the patient struggling to breathe, gasping, or wheezing right now?';
        options = [
          ClarificationOption(
            label: '🫁 Yes, severe breathing struggle / gasping',
            boostedCategoryId: 'respiratory_distress',
            boostWeight: 0.40,
            clarificationText:
                'Active respiratory emergency prioritizing airway support',
          ),
          ClarificationOption(
            label: '🩹 Breathing normal, issue is ${localizedCand.categoryName.toLowerCase()}',
            boostedCategoryId: localizedCand.categoryId,
            boostWeight: 0.35,
            clarificationText: 'Stable breathing with isolated local injury',
          ),
        ];
      } else if (systemicCand.categoryId == 'stroke' ||
          systemicCand.categoryId == 'neurology') {
        question =
            'Is there facial drooping, arm weakness, slurred speech, or sudden confusion?';
        options = [
          ClarificationOption(
            label: '🧠 Yes, facial droop / arm weakness / confusion',
            boostedCategoryId: systemicCand.categoryId,
            boostWeight: 0.40,
            clarificationText: 'Acute neurological signs detected (FAST protocol)',
          ),
          ClarificationOption(
            label: '🩹 No, patient is alert with localized injury',
            boostedCategoryId: localizedCand.categoryId,
            boostWeight: 0.35,
            clarificationText: 'Neurologically intact patient with local trauma',
          ),
        ];
      } else {
        // Generic systemic vs trauma
        question =
            'Is the patient experiencing acute systemic distress (dizziness, fainting, breathing issues), or is this isolated to ${localizedCand.categoryName.toLowerCase()}?';
        options = [
          ClarificationOption(
            label: '⚠️ Yes, systemic distress / fainting / breathing',
            boostedCategoryId: systemicCand.categoryId,
            boostWeight: 0.40,
            clarificationText: 'Systemic acute emergency prioritization',
          ),
          ClarificationOption(
            label: '🩹 Only localized ${localizedCand.categoryName.toLowerCase()}',
            boostedCategoryId: localizedCand.categoryId,
            boostWeight: 0.35,
            clarificationText: 'Isolated trauma management',
          ),
        ];
      }
    } else {
      // Ambiguity between two systemic or two localized categories
      question =
          'Multiple urgent signs detected. Which symptom is the most severe right now?';
      options = [
        ClarificationOption(
          label: 'Primary: ${c1.categoryName}',
          boostedCategoryId: c1.categoryId,
          boostWeight: 0.35,
          clarificationText: 'Primary symptom prioritized as ${c1.categoryName}',
        ),
        ClarificationOption(
          label: 'Primary: ${c2.categoryName}',
          boostedCategoryId: c2.categoryId,
          boostWeight: 0.35,
          clarificationText: 'Primary symptom prioritized as ${c2.categoryName}',
        ),
      ];
    }

    return FollowUpClarification(
      question: question,
      options: options,
      top1CategoryId: c1.categoryId,
      top2CategoryId: c2.categoryId,
      scoreDelta: deltaPct,
    );
  }

  List<String> _extractThemes(List<double> vec) {
    final themes = <String>[];
    double sumRange(int start, int end) {
      double s = 0.0;
      for (int i = start; i <= end; i++) {
        s += vec[i];
      }
      return s;
    }

    if (sumRange(0, 14) > 0.3) {
      themes.add('Cardiovascular / Diaphoresis / Collapse');
    }
    if (sumRange(15, 28) > 0.3) {
      themes.add('Ophidian Envenomation / Puncture Signs');
    }
    if (sumRange(29, 42) > 0.3) {
      themes.add('Respiratory Compromise / Airway Obstruction');
    }
    if (sumRange(43, 56) > 0.3) {
      themes.add('Hemorrhage / Vascular Trauma');
    }
    if (sumRange(57, 70) > 0.3) {
      themes.add('Orthopedic / Skeletal Deformity');
    }
    if (sumRange(71, 84) > 0.3) {
      themes.add('Thermal Scald / Epidermal Blistering');
    }
    if (sumRange(85, 98) > 0.3) {
      themes.add('Chemical / Toxic Ingestion');
    }
    if (sumRange(99, 108) > 0.3) {
      themes.add('Hyperthermic / Heat Delirium');
    }
    if (sumRange(109, 116) > 0.3) {
      themes.add('Febrile Infection / Shivering Rigors');
    }
    if (sumRange(117, 127) > 0.3) {
      themes.add('Neurological Deficit (FAST / Hemiparesis)');
    }

    if (themes.isEmpty) {
      themes.add('Non-Specific Clinical Markers');
    }
    return themes;
  }

  List<double> _normalize(List<double> v) {
    double sumSq = 0.0;
    for (final val in v) {
      sumSq += val * val;
    }
    if (sumSq == 0.0) return v;
    final norm = math.sqrt(sumSq);
    return v.map((val) => val / norm).toList();
  }
}
