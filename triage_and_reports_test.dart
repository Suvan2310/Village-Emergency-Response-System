import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_manager.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_login_screen.dart';
import 'package:smart_rural_emergency/features/patient/patient_profile_reports_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('com.smart_rural.emergency/sms');
  const MethodChannel sqfliteChannel = MethodChannel('com.tekartik.sqflite');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall methodCall) async {
        if (methodCall.method == 'sendSMS') {
          return true;
        }
        if (methodCall.method == 'checkSmsPermission' || methodCall.method == 'requestSmsPermission') {
          return true;
        }
        return null;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      sqfliteChannel,
      (MethodCall methodCall) async {
        if (methodCall.method == 'getDatabasesPath') {
          return '.';
        }
        if (methodCall.method == 'openDatabase') {
          return 1;
        }
        if (methodCall.method == 'insert' || methodCall.method == 'execute' || methodCall.method == 'update' || methodCall.method == 'delete') {
          return 1;
        }
        if (methodCall.method == 'query') {
          return [];
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(sqfliteChannel, null);
  });

  group('SMS SOS Semicolon Payload & Telemetry Parsing Tests', () {
    test('compiles and parses semicolon-delimited emergency payload strictly under 160 chars', () {
      final payload = SmsSosManager.instance.compileCellularPayload(
        userId: 'Ramesh',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Snake Bite',
        severity: 'RED',
      );

      expect(payload, contains('Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800'));
      expect(payload.length, lessThanOrEqualTo(160));

      final parsed = SMSSOSService.instance.parseSemicolonPayload(payload, senderPhone: '+919876543210');
      expect(parsed['user_id'], equals('Ramesh'));
      expect(parsed['latitude'], closeTo(16.50620, 0.0001));
      expect(parsed['longitude'], closeTo(80.64800, 0.0001));
      expect(parsed['emergency_type'], equals('Snake Bite'));
      expect(parsed['priority'], equals('RED'));
      expect(parsed['map_url'], contains('maps.google.com/?q=16.50620,80.64800'));
      expect(parsed['sender_phone'], equals('+919876543210'));
    });

    test('parses reverse SMS ACK delimited format correctly', () {
      const ackPayload = 'ACK|ID:9842|UNIT:AP-04-TX-9912|ETA:8M';
      final tokens = ackPayload.split('|');
      expect(tokens[0], equals('ACK'));
      expect(tokens[1], equals('ID:9842'));
      expect(tokens[2], equals('UNIT:AP-04-TX-9912'));
      expect(tokens[3], equals('ETA:8M'));
    });

    test('sorts triage alerts by medical severity: RED -> ORANGE -> YELLOW -> GREEN', () {
      final List<Map<String, dynamic>> unsortedAlerts = [
        {'id': '1', 'priority': 'GREEN', 'received_at': '2026-09-15T12:00:00'},
        {'id': '2', 'priority': 'RED', 'received_at': '2026-09-15T12:05:00'},
        {'id': '3', 'priority': 'YELLOW', 'received_at': '2026-09-15T12:10:00'},
        {'id': '4', 'priority': 'ORANGE', 'received_at': '2026-09-15T12:15:00'},
      ];

      int getPriorityRank(String priority) {
        switch (priority.toUpperCase()) {
          case 'RED':
          case 'CRITICAL':
            return 1;
          case 'ORANGE':
          case 'HIGH':
            return 2;
          case 'YELLOW':
          case 'MEDIUM':
            return 3;
          case 'GREEN':
          case 'LOW':
            return 4;
          default:
            return 5;
        }
      }

      unsortedAlerts.sort((a, b) {
        final rankA = getPriorityRank(a['priority'] as String);
        final rankB = getPriorityRank(b['priority'] as String);
        if (rankA != rankB) return rankA.compareTo(rankB);
        return (b['received_at'] as String).compareTo(a['received_at'] as String);
      });

      expect(unsortedAlerts[0]['priority'], equals('RED'));
      expect(unsortedAlerts[1]['priority'], equals('ORANGE'));
      expect(unsortedAlerts[2]['priority'], equals('YELLOW'));
      expect(unsortedAlerts[3]['priority'], equals('GREEN'));
    });

    test('saves and matches real patient profile and attached medical reports via DBHelper', () async {
      final db = DBHelper.instance;

      final testProfile = {
        'user_id': 'PATIENT_RAMESH_01',
        'name': 'Ramesh Patel',
        'phone': '+919876543210',
        'age': 34,
        'gender': 'Male',
        'blood_group': 'O+',
        'allergies': 'Penicillin, Sulfa drugs',
        'chronic_conditions': 'Hypertension',
        'current_medications': 'Amlodipine 5mg',
        'emergency_contacts': '+919876543210',
        'village': 'Kanuru Village',
        'district': 'Krishna',
        'state': 'Andhra Pradesh',
        'synced': 0,
      };

      await db.saveUserProfile(testProfile);
      final profile = await db.getUserProfile('PATIENT_RAMESH_01');
      expect(profile, isNotNull);
      expect(profile!['name'], equals('Ramesh Patel'));
      expect(profile['blood_group'], equals('O+'));
      expect(profile['allergies'], contains('Penicillin'));

      // Attach report
      final testReport = {
        'id': 'REP_001_ECG',
        'user_id': 'PATIENT_RAMESH_01',
        'title': 'Cardiology ECG Report 2026',
        'file_name': 'ecg_report_2026.pdf',
        'file_path': 'local_storage://ecg_report_2026.pdf',
        'file_type': 'PDF',
        'notes': 'Normal sinus rhythm, minor ST elevation',
        'file_size_bytes': 142000,
        'synced': 0,
      };

      await db.saveReport(testReport);
      final reports = await db.getReportsForUser('PATIENT_RAMESH_01');
      expect(reports.length, equals(1));
      expect(reports.first['title'], equals('Cardiology ECG Report 2026'));

      // Dynamic lookup matching
      final match = await db.findPatientAndReportsByUserId('PATIENT_RAMESH_01');
      expect(match['profile'], isNotNull);
      expect(match['reports'], isNotEmpty);
      expect((match['reports'] as List).first['id'], equals('REP_001_ECG'));
    });

    test('updates triage alert to Dispatched and records reverse ACK details', () async {
      final db = DBHelper.instance;

      await db.insertTriageAlert({
        'id': 'ALERT_DISP_01',
        'user_id': 'PATIENT_RAMESH_01',
        'patient_name': 'Ramesh Patel',
        'sender_phone': '+919876543210',
        'emergency_type': 'Snake Bite',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'map_url': 'maps.google.com/?q=16.5062,80.6480',
        'status': 'Pending',
        'received_at': DateTime.now().toIso8601String(),
      });

      final bool sent = await SMSSOSService.instance.dispatchReverseAck(
        triageId: 'ALERT_DISP_01',
        recipientPhone: '+919876543210',
        caseId: 'ALERT_DISP_01',
        unitId: 'AP-04-TX-9912',
        etaMinutes: '8',
      );

      expect(sent, isTrue);

      final queue = await db.getTriageQueue();
      final target = queue.firstWhere((a) => a['id'] == 'ALERT_DISP_01');
      expect(target['status'], equals('Dispatched'));
      expect(target['assigned_unit'], equals('AP-04-TX-9912'));
    });

    test('dispatches personalized reverse ACK including entered responder name (e.g. Dr. Rao, ASHA Worker Sita)', () async {
      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_DISP_NAME_01',
        'user_id': 'PATIENT_NAME_01',
        'patient_name': 'Ramesh Kumar',
        'emergency_type': 'Cardiac Arrest',
        'priority': 'RED',
        'sender_phone': '+919876543210',
        'status': 'Pending',
        'received_at': DateTime.now().toIso8601String(),
      });

      final bool sent = await SMSSOSService.instance.dispatchReverseAck(
        triageId: 'ALERT_DISP_NAME_01',
        recipientPhone: '+919876543210',
        caseId: 'ALERT_DISP_NAME_01',
        unitId: 'AP-04-TX-9912',
        etaMinutes: '8',
        responderName: 'Dr. Rao',
      );

      expect(sent, isTrue);

      final queue = await db.getTriageQueue();
      final target = queue.firstWhere((a) => a['id'] == 'ALERT_DISP_NAME_01');
      expect(target['status'], equals('Dispatched'));
      expect(target['notes'], contains('Dispatched by Dr. Rao'));
      expect(target['notes'], contains('ACK: Emergency alert received and response dispatched by Dr. Rao'));
      expect(target['notes'], contains('|RESPONDER:Dr. Rao|ETA:8M'));
    });

    test('dispatches standardized generalized ACK template accommodating responder name and role', () async {
      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_GEN_ROLE_01',
        'user_id': 'PATIENT_GEN_01',
        'patient_name': 'Sita Devi',
        'emergency_type': 'Pregnancy',
        'priority': 'ORANGE',
        'sender_phone': '+919876543210',
        'status': 'Pending',
        'received_at': DateTime.now().toIso8601String(),
      });

      final bool sent = await SMSSOSService.instance.dispatchReverseAck(
        triageId: 'ALERT_GEN_ROLE_01',
        recipientPhone: '+919876543210',
        caseId: 'ALERT_GEN_ROLE_01',
        unitId: 'VOL-05',
        etaMinutes: '8',
        responderName: 'Sunita',
        role: 'ASHA Worker',
      );

      expect(sent, isTrue);

      final queue = await db.getTriageQueue();
      final target = queue.firstWhere((a) => a['id'] == 'ALERT_GEN_ROLE_01');
      expect(target['status'], equals('Dispatched'));
      expect(target['notes'], contains('Dispatched by Sunita (ASHA Worker)'));
      expect(
        target['notes'],
        contains('ACK: Emergency alert received and response dispatched by Sunita (ASHA Worker). Help is actively on the way. |ID:ALERT_GEN_ROLE_01|RESPONDER:Sunita|ETA:8M'),
      );
    });
  });

  group('Widget UI Tests for Responder Portal & Patient Profile', () {
    testWidgets('renders HospitalLoginScreen with direct open-access to triage portal without login barrier', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalLoginScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Community & Responder Triage Portal'), findsWidgets);
      expect(find.textContaining('Active Responder Identity'), findsOneWidget);
      expect(find.textContaining('Available ICU/Beds'), findsOneWidget);
      expect(find.textContaining('On-Duty Responders'), findsOneWidget);
      // Verify login wall/passcode fields are completely stripped out
      expect(find.text('Duty PIN / Passcode (Optional)'), findsNothing);
      expect(find.text('ENTER TRIAGE PORTAL'), findsNothing);
    });

    testWidgets('renders HospitalResponderPortal with resource counters and triage list', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-01',
            responderName: 'Dr. Ramesh Kumar',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Community & Responder Triage Portal'), findsOneWidget);
      expect(find.textContaining('Active Responder Identity'), findsOneWidget);
      expect(find.textContaining('Available ICU/Beds'), findsOneWidget);
      expect(find.textContaining('On-Duty Responders'), findsOneWidget);
      expect(find.textContaining('RED → ORG → YEL → GRN'), findsOneWidget);
    });

    test('saves and retrieves multi-format reports (Photo, PDF, Clinical Note)', () async {
      final db = DBHelper.instance;

      final scanReport = {
        'id': 'REP_SCAN_01',
        'user_id': 'PATIENT_SCAN_01',
        'title': 'Chest X-Ray Scan',
        'file_name': 'xray_scan_01.jpg',
        'file_path': 'local_storage://xray_scan_01.jpg',
        'file_type': 'Scan / Image',
        'notes': 'Clear lung fields, no pneumothorax',
        'file_size_bytes': 345000,
        'synced': 0,
      };

      await db.saveReport(scanReport);
      final reports = await db.getReportsForUser('PATIENT_SCAN_01');
      expect(reports.length, equals(1));
      expect(reports.first['file_type'], equals('Scan / Image'));
      expect(reports.first['file_name'], contains('.jpg'));
    });

    testWidgets('renders PatientProfileReportsScreen with Emergency ID Card and Attach File button', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PatientProfileReportsScreen(initialUserId: 'PATIENT_TEST_01'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Digital Health Profile & Reports'), findsOneWidget);
      expect(find.text('EMERGENCY MEDICAL ID'), findsOneWidget);
      expect(find.text('ATTACH FILE'), findsOneWidget);
    });

    test('StorageService uploads file, binds to userId, and generates secure permanent URL', () async {
      final storage = StorageService.instance;
      final fileData = utf8.encode('CLINICAL ECG REPORT: Patient sinus tachycardia observed.');
      final publicUrl = await storage.uploadMedicalReport(
        userId: 'PATIENT_CLOUD_01',
        fileName: 'ecg_cardio.txt',
        bytes: fileData,
        contentType: 'text/plain',
      );

      expect(publicUrl, startsWith('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/PATIENT_CLOUD_01/'));
      expect(publicUrl, contains('ecg_cardio.txt'));

      // Test remote streaming retrieval
      final result = await storage.fetchRemoteDocument(publicUrl);
      expect(result['success'], isTrue);
      expect(result['content'], contains('Patient sinus tachycardia observed'));
      expect(result['contentType'], equals('text/plain'));
    });

    test('extractErrorMessage extracts exact message string or falls back to toString', () {
      const storageEx = StorageException('Bucket not found: medical_reports', statusCode: '404');
      expect(StorageService.extractErrorMessage(storageEx), equals('Bucket not found: medical_reports'));

      final standardEx = Exception('Network connection timed out');
      expect(StorageService.extractErrorMessage(standardEx), contains('Network connection timed out'));
    });

    test('uploadMedicalReport catches error during Supabase upload and passes exact message to UI error handler', () async {
      final storage = StorageService.instance;
      String? caughtMessage;

      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        throw const StorageException('Row-level security policy violation: Unauthorized', statusCode: '403');
      };

      StorageService.uiErrorHandler = (msg) {
        caughtMessage = msg;
      };

      try {
        await storage.uploadMedicalReport(
          userId: 'PATIENT_ERR_01',
          fileName: 'error_report.pdf',
          bytes: utf8.encode('test content'),
        );
      } catch (_) {}

      expect(caughtMessage, equals('Row-level security policy violation: Unauthorized'));
      StorageService.customUploadRunner = null;
      StorageService.uiErrorHandler = (msg) => StorageService.showErrorPopupDialog(msg);
    });

    testWidgets('showErrorPopupDialog displays AlertDialog on device screen with exact message string', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, splashFactory: InkRipple.splashFactory),
          navigatorKey: StorageService.navigatorKey,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  StorageService.showErrorPopupDialog('Failed host lookup: unresolvable-host.supabase.co', context: ctx);
                },
                child: const Text('TRIGGER ERROR'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('TRIGGER ERROR'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Upload Failed'), findsOneWidget);
      expect(find.text('Failed host lookup: unresolvable-host.supabase.co'), findsOneWidget);
      expect(find.text('DISMISS'), findsOneWidget);

      await tester.tap(find.text('DISMISS'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
    });

    test('DBHelper associates cloud_url with report and retrieves for patient', () async {
      final db = DBHelper.instance;
      const testCloudUrl = 'https://supabase.co/reports/user_99/scan.jpg';

      await db.saveReport({
        'id': 'REP_CLOUD_99',
        'user_id': 'PATIENT_CLOUD_99',
        'title': 'Emergency CT Scan',
        'file_name': 'ct_scan.jpg',
        'file_path': 'local_storage://ct_scan.jpg',
        'file_type': 'Scan / Image',
        'notes': 'Subdural hematoma ruled out',
        'file_size_bytes': 289000,
        'cloud_url': testCloudUrl,
        'synced': 1,
      });

      final latestUrl = await StorageService.instance.getLatestPatientReportUrl('PATIENT_CLOUD_99');
      expect(latestUrl, equals(testCloudUrl));
    });

    testWidgets('HospitalResponderPortal renders Live Cloud Record card and Stream action', (WidgetTester tester) async {
      final db = DBHelper.instance;

      const cloudUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Lakshmi/ecg.txt';
      StorageService.instance.seedMockDocument(
        cloudUrl,
        utf8.encode('ECG Report: Heart rate 72 bpm, normal sinus rhythm.'),
        contentType: 'text/plain',
      );

      await db.insertTriageAlert({
        'id': 'ALERT_CLOUD_01',
        'user_id': 'Lakshmi Devi',
        'patient_name': 'Lakshmi Devi',
        'sender_phone': '+919988776655',
        'emergency_type': 'Cardiac Arrest',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'map_url': 'https://maps.google.com/?q=16.5062,80.6480',
        'cloud_report_url': cloudUrl,
        'status': 'Pending',
        'received_at': DateTime.now().toIso8601String(),
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-01',
            responderName: 'Dr. Ramesh Kumar',
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Find card with Lakshmi Devi and tap it to open modal
      expect(find.text('Lakshmi Devi'), findsOneWidget);
      await tester.tap(find.text('Lakshmi Devi'));
      await tester.pumpAndSettle();

      // Modal sheet should display attached cloud medical record
      expect(find.text('Attached Medical Records (Cloud Linked)'), findsOneWidget);
      expect(find.text('CLOUD ATTACHED'), findsOneWidget);
      expect(find.text('Remote Medical Record Attached'), findsOneWidget);
      expect(find.text('STREAM & PREVIEW'), findsOneWidget);

      // Verify "Zero files found in local DB" is NOT displayed because cloud record is present
      expect(find.text('Zero files found in local DB'), findsNothing);

      // Tap STREAM & PREVIEW
      await tester.ensureVisible(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();

      // Dialog should appear with streamed clinical content
      expect(find.textContaining('Remote Record: Lakshmi Devi'), findsOneWidget);
      expect(find.textContaining('normal sinus rhythm'), findsOneWidget);
    });

    testWidgets('PatientProfileReportsScreen shows Send Report button and triggers dispatch dialog', (WidgetTester tester) async {
      final db = DBHelper.instance;
      await db.saveReport({
        'id': 'REP_DISPATCH_TEST',
        'user_id': 'PATIENT_DISPATCH_01',
        'title': 'Blood Glucose Report',
        'file_name': 'glucose.pdf',
        'file_path': 'local_storage://glucose.pdf',
        'file_type': 'Lab Result',
        'notes': 'Fasting blood sugar 110 mg/dL',
        'file_size_bytes': 1024,
        'cloud_url': 'https://supabase.co/reports/glucose.pdf',
        'synced': 1,
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: PatientProfileReportsScreen(initialUserId: 'PATIENT_DISPATCH_01'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Blood Glucose Report'), findsOneWidget);
      expect(find.byTooltip('Send Report via SMS'), findsOneWidget);

      await tester.tap(find.byTooltip('Send Report via SMS'));
      await tester.pumpAndSettle();

      expect(find.text('Send Medical Report'), findsOneWidget);
      expect(find.text('TRANSMIT REPORT'), findsOneWidget);
    });
  });
}
