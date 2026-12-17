import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/triage/neuro_semantic_vector_engine.dart';
import 'package:smart_rural_emergency/features/chat/ai_chat_screen.dart';

void main() {
  final vectorEngine = NeuroSemanticVectorEngine.instance;

  group('1. SSOT Master Controller Coupling & Dual-Brain Contradiction Elimination', () {
    testWidgets('AIChatScreen: SSOT ensures generative text and UI triage card align to same category', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'drank from pesticide container in shed, frothing at mouth');
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // SSOT verification: Both text and triage card MUST reflect Poisoning
      expect(find.textContaining('Agricultural Poisoning Triage'), findsWidgets);
      expect(find.textContaining('Poisoning & Toxic Ingestion'), findsWidgets);
      expect(find.textContaining('128-D VECTOR AI MATCH'), findsOneWidget);

      // Must NOT contain conflicting emergency categories
      expect(find.textContaining('Bone Fracture & Musculoskeletal Triage'), findsNothing);
      expect(find.textContaining('Acute Respiratory Distress'), findsNothing);
    });

    testWidgets('AIChatScreen: winning vector candidate category drives card title, actions, and guide ID', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'face drooping suddenly and unable to lift right arm');
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // Telemetry card must show stroke/neurology guide and title
      expect(find.textContaining('Neurological & Stroke Triage'), findsWidgets);
      expect(find.textContaining('Neurological & Stroke Emergency'), findsWidgets);
      expect(find.textContaining('Guide'), findsOneWidget);
    });
  });

  group('2. Zero Suppression & Transparent Low-Confidence Handling', () {
    test('Low-confidence symptom queries (30-50%) are NEVER suppressed, blocked, or hidden', () {
      // Very faint/low-confidence symptom queries with contextual hint
      final queries = [
        'feeling faint and thirsty after working outside in heat',
        'slight numbness in fingers and feeling uneasy',
        'throat feels irritated after spraying farm crops',
        'minor stumble with sore limb',
      ];

      for (final q in queries) {
        final result = vectorEngine.matchEmergencyQuery(q);

        // ZERO SUPPRESSION: Must immediately render top-1 category
        expect(result.isOutOfDomain, isFalse, reason: 'Failed zero-suppression on: "$q"');
        expect(result.category.id.isNotEmpty, isTrue);
        expect(result.topRankedMatches.isNotEmpty, isTrue);
        expect(result.allRankedCategories.isNotEmpty, isTrue);
      }
    });

    test('Match score < 60% displays prominent warning banner: [LOW CONFIDENCE MATCH - X%]', () {
      final result = vectorEngine.matchEmergencyQuery('just feeling a little bit uneasy and tired');
      expect(result.isHighConfidence, isFalse);
      expect(result.isLowConfidence, isTrue);
      expect(result.matchPercentage, lessThan(60.0));
      expect(result.warningFlag, contains('LOW CONFIDENCE MATCH'));
      expect(result.warningFlag, contains('Please verify symptoms manually'));
    });

    testWidgets('AIChatScreen: renders prominent low-confidence warning banner on UI card for <60% matches', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      final inputFinder = find.byType(TextField);
      await tester.enterText(inputFinder, 'just feeling a little bit uneasy and tired');
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      // Verify the warning banner is prominently rendered in the UI
      expect(find.textContaining('LOW CONFIDENCE MATCH'), findsWidgets);
      expect(find.textContaining('Please verify symptoms manually'), findsWidgets);
    });
  });

  group('3. Clinical Separation & Anti-Cross-Bleed Verification', () {
    test('Environmental heat illness NEVER maps to bone fracture', () {
      final heatQueries = [
        'collapsed while working in scorching midday sun, hot dry skin and stopped sweating',
        'field laborer staggering sideways under blazing sun and talking gibberish',
        'tin roof worker passed out from severe heat exhaustion with skin like oven',
        'brick kiln worker dizzy and dehydrated with anhidrosis in hot summer',
      ];

      for (final q in heatQueries) {
        final result = vectorEngine.matchEmergencyQuery(q);
        expect(
          result.category.id,
          equals('heat_stroke'),
          reason: 'Heat query "$q" misrouted to ${result.category.id}',
        );
        expect(
          result.category.id,
          isNot(equals('fracture')),
          reason: 'Heat query "$q" cross-contaminated to fracture!',
        );
      }
    });

    test('Neurological symptoms NEVER map to bone fracture', () {
      final neuroQueries = [
        'face drooping on one side with slurred speech and dropping cup',
        'sudden arm weakness cannot lift right arm and lopsided smile',
        'sudden hemiparesis and inability to walk after waking up',
        'one sided numbness and garbled speech with loss of balance',
      ];

      for (final q in neuroQueries) {
        final result = vectorEngine.matchEmergencyQuery(q);
        expect(
          result.category.id == 'neurology' || result.category.id == 'stroke',
          isTrue,
          reason: 'Neurology query "$q" misrouted to ${result.category.id}',
        );
        expect(
          result.category.id,
          isNot(equals('fracture')),
          reason: 'Neurology query "$q" cross-contaminated to fracture!',
        );
      }
    });

    test('Toxic chemical & solvent vapors isolate from mechanical choking and asthma templates', () {
      final chemicalQueries = [
        'inhaled chemical vapors from open paint thinner in closed room',
        'industrial solvent exposure and breathing toxic gas fumes',
        'hazardous material vapor leak from pesticide tank, feeling nauseous and dizzy',
        'cleaning chemicals mixed causing toxic fumes, burning in throat and coughing',
      ];

      for (final q in chemicalQueries) {
        final result = vectorEngine.matchEmergencyQuery(q);
        // Must route strictly to poisoning protocol, NEVER mechanical choking/asthma
        expect(
          result.category.id,
          equals('poisoning'),
          reason: 'Chemical vapor query "$q" misrouted to ${result.category.id}',
        );
        expect(
          result.category.id,
          isNot(equals('respiratory_distress')),
          reason: 'Chemical vapor query "$q" incorrectly triggered choking/asthma!',
        );
        // Ensure Heimlich or Inhaler actions are not given for chemical vapors
        expect(result.category.actions.any((a) => a.contains('abdominal thrusts') || a.contains('inhaler')), isFalse);
      }
    });
  });

  group('4. Stress Tests: Negation, Colloquial Metaphors & Keyword Distractors', () {
    test('Negation constraints prevent misrouting', () {
      // Negation of bone injury
      final q1 = 'no broken bones but burning up in the sun and stopped sweating';
      final r1 = vectorEngine.matchEmergencyQuery(q1);
      expect(r1.category.id, equals('heat_stroke'));
      expect(r1.category.id, isNot(equals('fracture')));

      // Negation of choking on food
      final q2 = 'not choking on food but inhaled noxious chemical vapor fumes';
      final r2 = vectorEngine.matchEmergencyQuery(q2);
      expect(r2.category.id, equals('poisoning'));
      expect(r2.category.id, isNot(equals('respiratory_distress')));
    });

    test('Colloquial metaphors route accurately', () {
      // "head feels like oven" -> heat stroke
      final q1 = 'head feels like oven and bone-dry skin after working fields';
      final r1 = vectorEngine.matchEmergencyQuery(q1);
      expect(r1.category.id, equals('heat_stroke'));

      // "arm feels like heavy dead wood with crooked smile" -> stroke
      final q2 = 'arm feels like heavy dead wood with crooked smile';
      final r2 = vectorEngine.matchEmergencyQuery(q2);
      expect(r2.category.id == 'neurology' || r2.category.id == 'stroke', isTrue);

      // "chest squeezed like elephant" -> cardiac
      final q3 = 'chest squeezed like elephant vise with cold sweat';
      final r3 = vectorEngine.matchEmergencyQuery(q3);
      expect(r3.category.id, equals('heart_attack'));
    });

    test('Keyword distractors do not cross-contaminate', () {
      // "broken" machinery in hot sun -> heat stroke, NOT fracture
      final q1 = 'broken tractor machinery in hot sun with dizziness and anhidrosis';
      final r1 = vectorEngine.matchEmergencyQuery(q1);
      expect(r1.category.id, equals('heat_stroke'));
      expect(r1.category.id, isNot(equals('fracture')));

      // "fire burning" chest pain -> cardiac, NOT thermal burn
      final q2 = 'fire burning sensation in chest with arm numbness and cold sweat';
      final r2 = vectorEngine.matchEmergencyQuery(q2);
      expect(r2.category.id, equals('heart_attack'));
      expect(r2.category.id, isNot(equals('burns')));

      // "coughing" from paint thinner -> poisoning, NOT asthma
      final q3 = 'coughing from paint thinner chemical vapor and solvent fumes';
      final r3 = vectorEngine.matchEmergencyQuery(q3);
      expect(r3.category.id, equals('poisoning'));
      expect(r3.category.id, isNot(equals('respiratory_distress')));
    });
  });
}
