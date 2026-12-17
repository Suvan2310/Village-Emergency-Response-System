import '../medical_knowledge_base.dart';

/// Acute Food Poisoning & Gastroenteritis Triage Module
///
/// Dedicated clinical rule set and colloquial synonym arrays for identifying
/// acute foodborne illness, severe bacterial/viral gastroenteritis, and rapid dehydration.
class GastroenteritisTriage {
  /// Robust colloquial phrasing array covering everyday expressions
  static const List<String> synonyms = [
    'throwing up',
    'puking',
    'nausea',
    'cant keep water down',
    'stomach upset',
    'loose motions',
    'diarrhea',
    'bad food',
    'stale meal',
    'food poisoning',
    'vomiting non-stop',
    'stomach burning',
    'cannot keep water down',
    'watery stool',
    'vomiting',
    'stomach bug',
    'sour stomach',
    'loose stools',
    'spoiled food',
    'stomach cramps',
    'food sickness',
    'gut infection',
  ];

  /// High-weight anchors: Specific clinical indicators, foodborne exposure,
  /// or characteristic gastrointestinal symptoms.
  static const Set<String> anchors = {
    'food poisoning',
    'gastroenteritis',
    'stale meal',
    'bad food',
    'spoiled food',
    'loose motions',
    'diarrhea',
    'loose stool',
    'watery stool',
    'vomiting non-stop',
    'cant keep water down',
    'cannot keep water down',
    'throwing up',
    'puking',
    'stomach bug',
    'stomach upset',
    'stomach burning',
    'dysentery',
    'food sickness',
  };

  /// Low-weight descriptors: Secondary sensations, general malaise, and adjectives.
  static const Set<String> descriptors = {
    'nausea',
    'vomit',
    'vomiting',
    'stomach',
    'belly',
    'abdomen',
    'abdominal',
    'cramps',
    'cramping',
    'spasms',
    'burning',
    'dehydrated',
    'dehydration',
    'dry mouth',
    'thirsty',
    'weak',
    'weakness',
    'dizzy',
    'dizziness',
    'fever',
    'chills',
    'sweats',
    'uneasy',
    'upset',
  };

  /// MedicalCategoryData definition for registration with MedicalKnowledgeBase
  static const MedicalCategoryData categoryData = MedicalCategoryData(
    id: 'gastroenteritis',
    label: 'gastroenteritis',
    name: 'Food Poisoning & Gastroenteritis',
    title: 'Acute Food Poisoning & Gastroenteritis Triage',
    warning:
        'WARNING: Rapid fluid loss from uncontrollable vomiting and loose motions can induce hypovolemic shock and electrolyte imbalance, particularly in vulnerable populations.',
    actions: [
      'Begin Oral Rehydration Salts (ORS) solution immediately: dissolve 1 packet in 1 liter of clean drinking water.',
      'Sip fluids slowly (one sip every 2 to 3 minutes); do not gulp liquids to avoid triggering vomiting reflexes.',
      'Avoid milk, spicy curries, raw food, or carbonated beverages until gut stabilizes.',
      'Do not administer anti-diarrheal agents (like loperamide) if high fever or bloody stool is present.',
      'Seek emergency clinic evaluation if patient is unable to retain water for >6 hours, shows sunken eyes, or vomits blood.',
    ],
    guideId: 'poisoning',
    primaryTokens: anchors,
    contextualCues: {
      'bad food',
      'stale meal',
      'spoiled food',
      'outside food',
      'street food',
    },
    sensorySigns: descriptors,
    maxCategoryWeight: 5.0,
    anchors: anchors,
    descriptors: descriptors,
    synonyms: synonyms,
    directive:
        'Administer ORS in continuous small sips to counter dehydration; seek immediate clinical care if fluids cannot be retained.',
    clarificationPrompt:
        'Have you eaten suspicious or stale food, how long have vomiting/loose motions persisted, and are you able to retain small sips of water?',
  );
}
