import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/emergency_alarm_service.dart';
import 'package:smart_rural_emergency/features/emergency/emergency_siren_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await EmergencyAlarmService.instance.acknowledgeAlarm();
  });

  tearDown(() async {
    await EmergencyAlarmService.instance.acknowledgeAlarm();
  });

  group('EmergencyAlarmService Priority Escalation & Audio Tests', () {
    test('verifies vibration patterns match medical priorities exactly', () {
      final service = EmergencyAlarmService.instance;

      // RED: Critical life-threat heavy pulse
      expect(service.getVibrationPatternForPriority('RED'), [0, 800, 300, 800]);

      // ORANGE: Urgent double-pulse
      expect(service.getVibrationPatternForPriority('ORANGE'), [0, 500, 200, 500]);

      // YELLOW: Moderate attention pulse
      expect(service.getVibrationPatternForPriority('YELLOW'), [0, 300, 200, 300]);

      // GREEN: Single notification buzz
      expect(service.getVibrationPatternForPriority('GREEN'), [0, 200]);

      // Default fallback to single pulse
      expect(service.getVibrationPatternForPriority('UNKNOWN'), [0, 200]);
    });

    test('generates valid offline PCM WAV siren byte stream', () {
      final service = EmergencyAlarmService.instance;
      final wavBytes = service.generateSirenWavBytes(durationSeconds: 1.0, sampleRate: 8000);

      expect(wavBytes.isNotEmpty, isTrue);
      expect(wavBytes.length, greaterThan(44)); // 44 bytes header + PCM data

      // Validate RIFF header
      expect(String.fromCharCodes(wavBytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wavBytes.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wavBytes.sublist(12, 16)), 'fmt ');
      expect(String.fromCharCodes(wavBytes.sublist(36, 40)), 'data');
    });

    test('triggers alarm and manages active state', () async {
      final service = EmergencyAlarmService.instance;
      expect(service.isAlarmActive, isFalse);

      final alert = {
        'id': 'SOS_TEST_99',
        'user_id': 'PATIENT_101',
        'patient_name': 'Ramesh Kumar',
        'sender_phone': '+919876543210',
        'emergency_type': 'Snake Bite',
        'priority': 'RED',
        'latitude': 17.38504,
        'longitude': 78.48667,
        'map_url': 'maps.google.com/?q=17.38504,78.48667',
      };

      await service.triggerIncomingEmergencyAlarm(alert);

      expect(service.isAlarmActive, isTrue);
      expect(service.activeEmergencyAlertNotifier.value?['patient_name'], 'Ramesh Kumar');

      // Test silencing
      await service.silenceAlarm();
      expect(service.isAlarmActive, isTrue); // still active until acknowledged

      // Test acknowledgment
      await service.acknowledgeAlarm();
      expect(service.isAlarmActive, isFalse);
      expect(service.activeEmergencyAlertNotifier.value, isNull);
    });
  });

  group('EmergencySirenOverlay Widget Tests', () {
    testWidgets('renders child without overlay when no alarm is active', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencySirenOverlay(
            child: Scaffold(
              body: Center(child: Text('Main Application Screen')),
            ),
          ),
        ),
      );

      expect(find.text('Main Application Screen'), findsOneWidget);
      expect(find.textContaining('INCOMING'), findsNothing);
    });

    testWidgets('renders flashing visual siren modal with patient telemetry on active alarm', (tester) async {
      final alert = {
        'id': 'SOS_TEST_01',
        'user_id': 'PATIENT_901',
        'patient_name': 'Lakshmi Devi',
        'sender_phone': '+919988776655',
        'emergency_type': 'Severe Bleeding',
        'priority': 'RED',
        'latitude': 16.50620,
        'longitude': 80.64800,
        'map_url': 'maps.google.com/?q=16.50620,80.64800',
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: EmergencySirenOverlay(
            child: Scaffold(
              body: Center(child: Text('Dashboard Content')),
            ),
          ),
        ),
      );

      // Trigger alarm
      await EmergencyAlarmService.instance.triggerIncomingEmergencyAlarm(alert);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify modal content
      expect(find.textContaining('INCOMING RED SOS ALERT'), findsOneWidget);
      expect(find.text('Lakshmi Devi'), findsOneWidget);
      expect(find.text('Severe Bleeding'), findsOneWidget);
      expect(find.textContaining('Sender: +919988776655'), findsOneWidget);
      expect(find.textContaining('Lat: 16.50620, Lng: 80.64800'), findsOneWidget);
      expect(find.text('maps.google.com/?q=16.50620,80.64800'), findsOneWidget);

      // Verify action buttons
      expect(find.text('Mute Siren'), findsOneWidget);
      expect(find.text('Acknowledge & Triage'), findsOneWidget);

      // Tap Mute Siren
      await tester.tap(find.text('Mute Siren'));
      await tester.pump();

      // Tap Acknowledge & Triage
      await tester.tap(find.text('Acknowledge & Triage'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(EmergencyAlarmService.instance.isAlarmActive, isFalse);
    });
  });
}
