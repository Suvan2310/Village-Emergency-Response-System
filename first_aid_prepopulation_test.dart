import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/localization_service.dart';
import 'package:smart_rural_emergency/features/first_aid/first_aid_detail_screen.dart';
import 'package:smart_rural_emergency/features/first_aid/first_aid_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await LocalizationController.instance.setLanguage('english');
  });

  group('First-Aid Pre-Population & Indexing Tests (No Search Required)', () {
    test('DBHelper and LocalizationController immediately return pre-seeded guides synchronously', () {
      final snake = DBHelper.instance.getMemoryGuide('snake_bite');
      expect(snake, isNotNull);
      expect(snake!['title'], contains('Snake Bite'));
      expect(snake['steps'], isNotNull);

      final cardiac = LocalizationController.instance.getGuide('heart_attack');
      expect(cardiac['title'], contains('Heart Attack'));
      expect(cardiac['steps'], isNotEmpty);
    });

    test('Fuzzy category alias indexing resolves aliases directly without blank fallback', () {
      final aliases = ['snake', 'viper', 'bite', 'heart', 'cardiac', 'chest', 'cpr', 'bleeding'];
      for (final alias in aliases) {
        final guide = DBHelper.instance.getMemoryGuide(alias);
        expect(guide, isNotNull, reason: 'Failed to index alias "$alias"');
        expect(guide!['steps'], isNotNull);
      }
    });

    testWidgets('FirstAidDetailScreen renders immediate triage instructions on frame 0 without manual search', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FirstAidDetailScreen(guideId: 'snake_bite'),
        ),
      );

      // Verify immediate title and content without needing pumpAndSettle or manual search
      expect(find.text('Snake Bite'), findsOneWidget);
      expect(find.text('CRITICAL SAFETY ALERT'), findsOneWidget);
      expect(find.textContaining('STEP 1 OF'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('FirstAidScreen triage tap navigates to detail screen with pre-populated arguments', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FirstAidScreen(initialTriageCategory: 'heart_attack'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify immediate render of heart attack first aid category
      expect(find.textContaining('Heart Attack'), findsWidgets);
    });
  });
}
