/// NLP-Lite Preprocessing Pipeline
/// Performs lightweight, on-device text normalization, tokenization,
/// and clinical synonym / lemmatization mapping for offline Flutter applications.

class PreprocessedText {
  final String raw;
  final String normalized;
  final List<String> rawTokens;
  final List<String> canonicalTokens;
  final Set<String> ngrams;

  PreprocessedText({
    required this.raw,
    required this.normalized,
    required this.rawTokens,
    required this.canonicalTokens,
    required this.ngrams,
  });

  /// Check whether any canonical token or n-gram matches the given term/phrase
  bool matches(String term) {
    final cleanTerm = term.trim().toLowerCase();
    if (cleanTerm.isEmpty) return false;
    if (ngrams.contains(cleanTerm)) return true;
    if (canonicalTokens.contains(cleanTerm)) return true;
    if (normalized.contains(cleanTerm)) return true;
    final stripped = cleanTerm.replaceAll("'", "");
    if (stripped != cleanTerm) {
      if (ngrams.contains(stripped)) return true;
      if (canonicalTokens.contains(stripped)) return true;
      if (normalized.contains(stripped)) return true;
    }

    // Regex matching engine for multi-word clinical phrases with optional connecting/auxiliary words
    if (cleanTerm.contains(' ')) {
      final parts = cleanTerm.split(' ').map(RegExp.escape).toList();
      final regexPattern = r'\b' + parts.join(r'\s+(?:is\s+|are\s+|feels\s+|feeling\s+|was\s+|my\s+|a\s+|the\s+)?') + r'\b';
      if (RegExp(regexPattern).hasMatch(normalized)) return true;
    }

    return false;
  }
}

class NlpLitePreprocessor {
  static final NlpLitePreprocessor instance = NlpLitePreprocessor._internal();
  NlpLitePreprocessor._internal();

  /// Canonical lemmatization & synonym dictionary
  static const Map<String, String> _synonymMap = {
    // Pain & discomfort synonyms -> canonical 'pain'
    'hurts': 'pain',
    'hurt': 'pain',
    'hurting': 'pain',
    'painful': 'pain',
    'painfully': 'pain',
    'pains': 'pain',
    'ache': 'pain',
    'aches': 'pain',
    'aching': 'pain',
    'sore': 'pain',
    'soreness': 'pain',
    'discomfort': 'pain',

    // Breathing & respiratory distress -> canonical 'breath'
    'breathing': 'breath',
    'breathless': 'breath',
    'breathlessness': 'breath',
    'breathe': 'breath',
    'breathes': 'breath',
    'breathed': 'breath',
    'gasping': 'breath',
    'gasps': 'breath',
    'gasp': 'breath',
    'panting': 'breath',
    'pant': 'breath',
    'wheezing': 'breath',
    'wheeze': 'breath',

    // Bleeding & blood loss -> canonical 'bleed'
    'bleeding': 'bleed',
    'bleeds': 'bleed',
    'bled': 'bleed',
    'blood': 'bleed',
    'bloody': 'bleed',
    'hemorrhage': 'bleed',
    'hemorrhaging': 'bleed',

    // Burns & thermal trauma -> canonical 'burn' / 'scald'
    'burned': 'burn',
    'burnt': 'burn',
    'burns': 'burn',
    'scalded': 'scald',
    'scalding': 'scald',
    'scald': 'scald',

    // Bites & stings -> canonical 'bite'
    'bitten': 'bite',
    'biting': 'bite',
    'bites': 'bite',
    'stung': 'bite',
    'stinging': 'bite',
    'sting': 'bite',

    // Bone & orthopedic trauma -> canonical 'fracture'
    'fractured': 'fracture',
    'fracturing': 'fracture',
    'fractures': 'fracture',
    'broken': 'fracture',
    'breaking': 'fracture',
    'breaks': 'fracture',
    'break': 'fracture',
    'snapped': 'fracture',

    // Obstetric & pregnancy -> canonical 'pregnant'
    'pregnancy': 'pregnant',
    'pregnancies': 'pregnant',
    'laboring': 'pregnant',
    'labour': 'pregnant',
    'contractions': 'contraction',

    // Poisoning & chemical toxicity -> canonical 'poison'
    'poisoned': 'poison',
    'poisoning': 'poison',
    'poisons': 'poison',
    'toxic': 'poison',
    'toxicity': 'poison',

    // Choking & airway blockage -> canonical 'choke'
    'choking': 'choke',
    'choked': 'choke',
    'chokes': 'choke',
    'suffocating': 'choke',
    'suffocated': 'choke',
    'suffocate': 'choke',

    // Convulsions & seizures -> canonical 'convulsion'
    'convulsing': 'convulsion',
    'convulsions': 'convulsion',
    'seizing': 'convulsion',
    'seizure': 'convulsion',
    'seizures': 'convulsion',
    'fits': 'convulsion',

    // Swelling -> canonical 'swelling'
    'swollen': 'swelling',
    'swells': 'swelling',
    'swell': 'swelling',

    // Vomiting & nausea -> canonical 'vomit'
    'vomiting': 'vomit',
    'vomited': 'vomit',
    'vomits': 'vomit',
    'nauseated': 'vomit',
    'nausea': 'vomit',
    'puking': 'vomit',
    'puked': 'vomit',
    'puke': 'vomit',
    'pukes': 'vomit',

    // Unconscious & collapse -> canonical 'unconscious'
    'fainted': 'unconscious',
    'fainting': 'unconscious',
    'faint': 'unconscious',
    'collapsed': 'unconscious',

    // Puncture, holes & bite marks (rural snake/insect bite descriptions)
    'holes': 'puncture',
    'hole': 'puncture',
    'dots': 'puncture',
    'dot': 'puncture',
    'prick': 'puncture',
    'pricked': 'puncture',
    'marks': 'puncture',
    'mark': 'puncture',

    // Numbness, tingling & sensory loss -> canonical 'numbness'
    'numb': 'numbness',
    'numbed': 'numbness',
    'numbing': 'numbness',
    'tingling': 'numbness',
    'tingles': 'numbness',

    // Dizziness & vertigo -> canonical 'dizzy'
    'dizziness': 'dizzy',
    'lightheaded': 'dizzy',
    'giddy': 'dizzy',
    'spinning': 'dizzy',

    // Rapid progression -> canonical 'rapid'
    'fast': 'rapid',
    'quickly': 'rapid',
    'rapidly': 'rapid',
    'spreading': 'rapid',

    // Fall & trauma -> canonical 'fall' / 'trauma'
    'fell': 'fall',
    'falling': 'fall',
    'fallen': 'fall',
    'accident': 'trauma',
    'crash': 'trauma',
    'tractor': 'trauma',
    'hit': 'trauma',

    // Severity adjectives -> canonical 'severe'
    'badly': 'severe',
    'bad': 'severe',
    'terrible': 'severe',
    'terribly': 'severe',
    'unbearable': 'severe',
    'severely': 'severe',
    'intense': 'severe',
    'acute': 'severe',

    // High-specificity clinical & environmental indicators
    'fumes': 'fume',
    'vapors': 'fume',
    'vapor': 'fume',
    'inhalation': 'fume',
    'inhaling': 'fume',
    'inhaled': 'fume',
    'cyanotic': 'cyanosis',
    'bluish': 'cyanosis',
    'blisters': 'blister',
    'blistering': 'blister',
    'blistered': 'blister',
    'delirious': 'delirium',
    'fangs': 'fang',
    'fang': 'fang',
    'envenomation': 'venom',
    'envenomed': 'venom',
    'protruding': 'protrusion',
    'protrudes': 'protrusion',
    'protrusion': 'protrusion',
    'crepitus': 'crepitus',
    'deformed': 'deformity',
    'deforming': 'deformity',
    'spurting': 'spurting',
    'gushing': 'spurting',
    'profuse': 'profuse',
    'profusely': 'profuse',

    // Cardiac red flag behavioral & sensory indicators
    'clutching': 'clutch',
    'clutched': 'clutch',
    'holding': 'hold',
    'held': 'hold',
    'grabbing': 'grab',
    'grabbed': 'grab',
    'slumped': 'slump',
    'slumping': 'slump',
    'slumps': 'slump',
    'dropping': 'drop',
    'dropped': 'drop',
    'drops': 'drop',
    'unresponsiveness': 'unresponsive',
    'sweating': 'sweat',
    'sweaty': 'sweat',
    'sweats': 'sweat',
    'perspiring': 'sweat',
    'perspiration': 'sweat',
    'radiating': 'radiate',
    'radiates': 'radiate',
    'radiated': 'radiate',
    'crushing': 'crush',
    'crushed': 'crush',
    'squeezing': 'squeeze',
    'squeezed': 'squeeze',
    'palpitations': 'palpitation',

    // Sensory and texture descriptions (Burns, thermal trauma)
    'leathery': 'leather',
    'stiffness': 'stiff',
    'greyish': 'grey',
    'whitish': 'white',
    'sloughing': 'peel',

    // Environmental heat & dehydration (Heat Stroke / Hyperthermia)
    'parched': 'dry',
    'gibberish': 'confused',
    'midday': 'midday',
    'hyperthermic': 'hyperthermia',

    // Poisoning & chemical toxicity
    'whistling': 'whistle',
    'froth': 'frothing',
    'ingesting': 'ingest',
    'ingestion': 'ingest',

    // Bites & stings (Snake bite)
    'pinpricks': 'puncture',
    'pinprick': 'puncture',
    'scaly': 'snake',
    'reptile': 'reptile',
    'eyelids': 'eyelid',

    // Bone & orthopedic trauma (Fracture)
    'piercing': 'pierce',
    'bent': 'bend',
    'shortened': 'shorten',

    // Bleeding & blood loss
    'pooling': 'pool',
    'pulsing': 'pulse',
    'drenching': 'drench',

    // Obstetric & pregnancy
    'crowning': 'birth',
    'abruption': 'placenta',
    'prolapsed': 'cord',

    // Neurological gait / FAST indicators
    'stumbled': 'stumble',
    'stumbling': 'stumble',
    'asymmetry': 'crooked',
    'drooling': 'drool',
    'limp': 'weak',
  };

  /// Normalizes input string: lowercase, strips punctuation, normalizes whitespace
  String normalizeText(String input) {
    if (input.isEmpty) return '';

    // Convert to lowercase and strip apostrophes so contractions (e.g. can't -> cant) align with colloquial arrays
    String cleaned = input.toLowerCase().replaceAll("'", "");

    // Replace non-alphanumeric characters with spaces (preserving letters, numbers, spaces)
    cleaned = cleaned.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');

    // Collapse multiple consecutive spaces to a single space and trim
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned;
  }

  /// Maps a token through synonym/lemmatization dictionary
  String lemmatize(String token) {
    return _synonymMap[token] ?? token;
  }

  /// Full text preprocessing pipeline
  PreprocessedText process(String input) {
    final raw = input.trim();
    final normalized = normalizeText(raw);

    if (normalized.isEmpty) {
      return PreprocessedText(
        raw: raw,
        normalized: '',
        rawTokens: [],
        canonicalTokens: [],
        ngrams: {},
      );
    }

    final rawTokens = normalized.split(' ').where((t) => t.isNotEmpty).toList();
    final canonicalTokens = rawTokens.map(lemmatize).toList();

    // Generate n-grams (1-gram, 2-gram, 3-gram) from canonical and normalized tokens
    final ngrams = <String>{};

    // 1-grams
    ngrams.addAll(rawTokens);
    ngrams.addAll(canonicalTokens);

    // 2-grams
    for (int i = 0; i < rawTokens.length - 1; i++) {
      ngrams.add('${rawTokens[i]} ${rawTokens[i + 1]}');
      ngrams.add('${canonicalTokens[i]} ${canonicalTokens[i + 1]}');
    }

    // 3-grams
    for (int i = 0; i < rawTokens.length - 2; i++) {
      ngrams.add('${rawTokens[i]} ${rawTokens[i + 1]} ${rawTokens[i + 2]}');
      ngrams.add('${canonicalTokens[i]} ${canonicalTokens[i + 1]} ${canonicalTokens[i + 2]}');
    }

    return PreprocessedText(
      raw: raw,
      normalized: normalized,
      rawTokens: rawTokens,
      canonicalTokens: canonicalTokens,
      ngrams: ngrams,
    );
  }
}
