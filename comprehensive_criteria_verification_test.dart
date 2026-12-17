import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/database/database_helper.dart';
import 'package:smart_rural_emergency/core/services/hospital_locator_service.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_manager.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/features/dashboards/patient_dashboard.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CRITERION 1: Malformed Map URL & Protocol Sanitization Verification', () {
    test('formatMapUrl outputs canonical https://maps.google.com without duplicate schemas', () {
      final url1 = SMSSOSService.formatMapUrl(17.3850, 78.4867);
      expect(url1, equals('https://maps.google.com/?q=17.38500,78.48670'));
      expect(url1.startsWith('https://maps.google.com/?q='), isTrue);
      expect(url1.contains('https://https//'), isFalse);
      expect(url1.contains('https://https://'), isFalse);

      final url2 = SMSSOSService.formatMapUrl(-33.8688, 151.2093);
      expect(url2, equals('https://maps.google.com/?q=-33.86880,151.20930'));
    });

    test('sanitizeMapUrl strips duplicate protocols: https://https//, https://https://, and https//', () {
      const malformed1 = 'https://https//maps.google.com/?q=17.3850,78.4867';
      expect(SMSSOSService.sanitizeMapUrl(malformed1), equals('https://maps.google.com/?q=17.3850,78.4867'));

      const malformed2 = 'https://https://maps.google.com/?q=17.3850,78.4867';
      expect(SMSSOSService.sanitizeMapUrl(malformed2), equals('https://maps.google.com/?q=17.3850,78.4867'));

      const malformed3 = 'https//maps.google.com/?q=17.3850,78.4867';
      expect(SMSSOSService.sanitizeMapUrl(malformed3), equals('https://maps.google.com/?q=17.3850,78.4867'));

      const malformed4 = 'http//maps.google.com/?q=17.3850,78.4867';
      expect(SMSSOSService.sanitizeMapUrl(malformed4), equals('https://maps.google.com/?q=17.3850,78.4867'));

      const noProtocol = 'maps.google.com/?q=17.3850,78.4867';
      expect(SMSSOSService.sanitizeMapUrl(noProtocol), equals('https://maps.google.com/?q=17.3850,78.4867'));

      // Empty rawUrl fallback to lat/lng
      expect(
        SMSSOSService.sanitizeMapUrl('', lat: 16.5062, lng: 80.6480),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );
    });
  });

  group('CRITERION 2: Strict 160-Character GSM Limit & Tokenized Cloud Record Parsing', () {
    const fullSupabaseUrl =
        'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Anand_Kumar/ecg_2026_cardiac_analysis.pdf';

    test('compressCloudUrl compresses Supabase URL prefix and normalizeCloudUrl restores it', () {
      final token = SMSSOSService.compressCloudUrl(fullSupabaseUrl);
      expect(token, equals('sb:Anand_Kumar/ecg_2026_cardiac_analysis.pdf'));
      expect(token.length, lessThan(fullSupabaseUrl.length));

      final restored = SMSSOSService.normalizeCloudUrl(token);
      expect(restored, equals(fullSupabaseUrl));
    });

    test('SmsSosManager.compileCellularPayload guarantees payload.length <= 160 chars under extreme inputs', () {
      final smsManager = SmsSosManager.instance;

      // 1. Standard payload without cloud URL
      final payload1 = smsManager.compileCellularPayload(
        userId: 'Ramesh Kumar',
        latitude: 17.385044,
        longitude: 78.486755,
        emergencyType: 'Snake Bite',
        severity: 'RED',
      );
      expect(payload1.length, lessThanOrEqualTo(160));
      expect(payload1, contains('https://maps.google.com/?q='));

      // 2. Payload with long attached cloud document URL
      final payload2 = smsManager.compileCellularPayload(
        userId: 'Ramesh Kumar',
        latitude: 17.385044,
        longitude: 78.486755,
        emergencyType: 'Heart Attack',
        severity: 'RED',
        cloudReportUrl: fullSupabaseUrl,
      );
      expect(payload2.length, lessThanOrEqualTo(160));
      expect(payload2, contains('sb:'));

      // 3. Payload with excessively long user name (e.g. 75 chars)
      final payload3 = smsManager.compileCellularPayload(
        userId: 'Sri Venkata Satyanarayana Rama Chandra Murthy Rao Bahadur of Kanuru Village',
        latitude: 17.385044,
        longitude: 78.486755,
        emergencyType: 'Severe Bleeding',
        severity: 'RED',
        cloudReportUrl: fullSupabaseUrl,
      );
      expect(payload3.length, lessThanOrEqualTo(160));
    });

    test('SMSSOSService.compileSmsPayload guarantees payload.length <= 160 chars', () {
      final payload = SMSSOSService.instance.compileSmsPayload(
        name: 'Very Long Patient Name With Extended Titles And Honorifics In Andhra Pradesh',
        lat: 16.506201,
        lon: 80.648002,
        category: 'Heart Attack',
        bloodGroup: 'B+',
        msgId: '9842',
        cloudReportUrl: fullSupabaseUrl,
      );
      expect(payload.length, lessThanOrEqualTo(160));
      expect(payload, contains('https://maps.google.com/?q='));
    });

    test('SMSSOSService parses tokenized cloud report and restores normalized Supabase URL', () {
      const rawPacket =
          'Ramesh;16.5062,80.6480;Heart Attack;RED;https://maps.google.com/?q=16.5062,80.6480;sb:Ramesh/scan.pdf';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(rawPacket);

      expect(parsed['patient_name'], equals('Ramesh'));
      expect(parsed['emergency_type'], equals('Heart Attack'));
      expect(parsed['priority'], equals('RED'));
      expect(parsed['map_url'], equals('https://maps.google.com/?q=16.5062,80.6480'));
      expect(
        parsed['cloud_report_url'],
        equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ramesh/scan.pdf'),
      );
    });
  });

  group('CRITERION 3: SOS Guardrail for Empty Emergency Network Verification', () {
    testWidgets('aborts dispatch and displays Emergency Network Empty warning dialog when contacts are empty',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await DBHelper.instance.clearDeviceOwner();
      await DBHelper.instance.registerDeviceOwner({
        'id': 1,
        'name': 'Test Citizen',
        'role': 'Patient',
        'location': 'Mandi',
        'phone': '+919988776655',
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PatientDashboard(
              owner: {
                'id': 1,
                'name': 'Test Citizen',
                'location': 'Mandi',
                'phone': '+919988776655',
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Main SOS Button Guardrail
      expect(find.text('SOS EMERGENCY'), findsOneWidget);
      await tester.tap(find.text('SOS EMERGENCY'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Emergency Network Empty'), findsOneWidget);
      expect(find.textContaining('Cannot dispatch SOS: Your emergency contacts list is empty.'), findsOneWidget);
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsNothing);

      // Dismiss dialog
      await tester.tap(find.text('DISMISS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Emergency Network Empty'), findsNothing);

      // 2. Quick Incident Tile Guardrail
      expect(find.text('Snake Bite'), findsOneWidget);
      await tester.tap(find.text('Snake Bite'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Emergency Network Empty'), findsOneWidget);
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsNothing);

      await tester.tap(find.text('DISMISS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('allows dispatch confirmation dialog when at least one contact exists',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await DBHelper.instance.clearDeviceOwner();
      await DBHelper.instance.registerDeviceOwner({
        'id': 1,
        'name': 'Test Citizen',
        'role': 'Patient',
        'location': 'Mandi',
        'phone': '+919988776655',
      });
      await DBHelper.instance.insertEmergencyContact({
        'owner_id': 1,
        'name': 'Dr. Reddy',
        'phone': '+919842099887',
        'category': 'Hospital',
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PatientDashboard(
              owner: {
                'id': 1,
                'name': 'Test Citizen',
                'location': 'Mandi',
                'phone': '+919988776655',
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('SOS EMERGENCY'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('SOS DISPATCH CONFIRMATION'), findsOneWidget);
      expect(find.text('Emergency Network Empty'), findsNothing);
    });
  });

  group('CRITERION 4: Triage Console Attached Medical Record Extraction & Viewing Verification', () {
    testWidgets('triage receiver displays attached cloud document and opens direct viewer',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const remoteUrl =
          'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Kavitha/prescription.txt';
      const remoteContent = 'Rx: Atropine 0.5mg IV stat for organophosphate poisoning.';

      StorageService.instance.seedMockDocument(
        remoteUrl,
        utf8.encode(remoteContent),
        contentType: 'text/plain',
      );

      // Semicolon packet with compressed sb: token
      const incomingSms =
          'Kavitha;17.3850,78.4867;Snake Bite;RED;https://maps.google.com/?q=17.3850,78.4867;sb:Kavitha/prescription.txt';

      final alert = SMSSOSService.instance.parseSemicolonPayload(incomingSms, senderPhone: '+919842011223');
      expect(alert['cloud_report_url'], equals(remoteUrl));

      await DBHelper.instance.insertTriageAlert(alert);

      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-02',
            responderName: 'Dr. Suresh',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Kavitha'), findsOneWidget);
      await tester.tap(find.text('Kavitha'));
      await tester.pumpAndSettle();

      // Verify Attached Medical Records section is populated
      expect(find.text('Attached Medical Records (Cloud Linked)'), findsOneWidget);
      expect(find.text('STREAM & PREVIEW'), findsOneWidget);

      // Open direct viewer
      await tester.ensureVisible(find.text('STREAM & PREVIEW'));
      await tester.tap(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Remote Record: Kavitha'), findsOneWidget);
      expect(find.textContaining('Rx: Atropine 0.5mg IV stat'), findsOneWidget);

      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();

      // Tap on the card body directly to verify full-card click binding
      expect(find.text('Remote Medical Record Attached'), findsOneWidget);
      await tester.tap(find.text('Remote Medical Record Attached'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Remote Record: Kavitha'), findsOneWidget);
      expect(find.textContaining('Rx: Atropine 0.5mg IV stat'), findsOneWidget);
    });
  });

  group('CRITERION 5: Zero-Dummy Phone Purge & Multi-Number Extraction Verification', () {
    test('enforces zero-dummy policy: outputs N/A when official phone is absent', () {
      final emptyPhoneFeature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'zero_dummy_phc',
          'name': 'Tribal Primary Health Subcentre',
          'categories': ['healthcare', 'healthcare.clinic'],
          'datasource': {'raw': {}}
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        emptyPhoneFeature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      // Verify zero-dummy policy: MUST NOT contain placeholder numbers like +919842012345
      expect(hospital.phone, equals('N/A'));
      expect(hospital.phone.contains('+919842012345'), isFalse);

      final fromMapHospital = NearbyHospital.fromMap({
        'name': 'Rural Dispensary',
      });
      expect(fromMapHospital.phone, equals('N/A'));
    });

    test('extracts and formats multiple official contact properties into clean combined string', () {
      final multiContactFeature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'multi_contact_101',
          'name': 'General Hospital & Emergency Wing',
          'categories': ['healthcare', 'healthcare.hospital'],
          'datasource': {
            'raw': {
              'phone': '040-23305967, 040-23305968',
              'contact:phone': '+91 98490 12345',
              'emergency:phone': '108',
            }
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        multiContactFeature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, contains('040-23305967'));
      expect(hospital.phone, contains('040-23305968'));
      expect(hospital.phone, contains('+91 98490 12345'));
      expect(hospital.phone, contains('108'));
    });
  });
}
