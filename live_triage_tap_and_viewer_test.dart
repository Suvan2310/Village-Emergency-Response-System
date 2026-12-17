import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';

class MockUrlLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  String? launchedUrl;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrl = url;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel sqfliteChannel = MethodChannel('com.tekartik.sqflite');
  const MethodChannel smsChannel = MethodChannel('com.smart_rural.emergency/sms');

  setUp(() async {
    await DBHelper.instance.clearTriageQueue();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      smsChannel,
      (MethodCall methodCall) async {
        return true;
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
        if (methodCall.method == 'insert' ||
            methodCall.method == 'execute' ||
            methodCall.method == 'update' ||
            methodCall.method == 'delete') {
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(smsChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(sqfliteChannel, null);
  });

  group('Live Triage Queue Card Tap & Document Viewer Tests', () {
    testWidgets('tapping anywhere on Live Triage Queue card opens patient detail sheet', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_TAP_01',
        'user_id': 'Rajesh Kumar',
        'patient_name': 'Rajesh Kumar',
        'sender_phone': '+919876543210',
        'emergency_type': 'Severe Bleeding',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'status': 'Pending',
        'received_at': '2026-09-22T06:00:00.000Z',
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

      expect(find.text('Rajesh Kumar'), findsOneWidget);
      expect(find.text('TAP FOR HISTORY & REPORTS →'), findsOneWidget);

      // Tap on the card body/border
      await tester.tap(find.text('Emergency: Severe Bleeding'));
      await tester.pumpAndSettle();

      // Detail sheet should be open
      expect(find.text('Case ID: ALERT_TAP_01 • Received: 2026-09-22T06:00'), findsOneWidget);
      expect(find.text('DISPATCH RESPONSE & SEND SMS ACK'), findsOneWidget);

      // Close sheet
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    });

    testWidgets('tapping specifically on the "TAP FOR HISTORY & REPORTS →" banner opens detail sheet', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_TAP_BANNER',
        'user_id': 'Sita Devi',
        'patient_name': 'Sita Devi',
        'sender_phone': '+919876501234',
        'emergency_type': 'Fracture',
        'priority': 'ORANGE',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'status': 'Pending',
        'received_at': '2026-09-22T06:10:00.000Z',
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

      final bannerFinder = find.text('TAP FOR HISTORY & REPORTS →');
      expect(bannerFinder, findsOneWidget);

      await tester.tap(bannerFinder);
      await tester.pumpAndSettle();

      // Verify detail sheet is displayed
      expect(find.text('Case ID: ALERT_TAP_BANNER • Received: 2026-09-22T06:10'), findsOneWidget);
      expect(find.text('Sita Devi'), findsWidgets);

      // Close sheet
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    });

    testWidgets('handles compressed cloud token (sb:...) and launches document viewer successfully', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const token = 'sb:Mahesh/vitals_ecg.txt';
      const normalizedUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Mahesh/vitals_ecg.txt';
      const recordText = 'Clinical Lab Report: Blood pressure 120/80, SpO2 99%.';

      StorageService.instance.seedMockDocument(
        normalizedUrl,
        utf8.encode(recordText),
        contentType: 'text/plain',
      );

      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_SB_TOKEN',
        'user_id': 'Mahesh',
        'patient_name': 'Mahesh',
        'sender_phone': '+919876599999',
        'emergency_type': 'Chest Pain',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'cloud_report_url': token,
        'status': 'Pending',
        'received_at': '2026-09-22T06:15:00.000Z',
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

      await tester.tap(find.text('Mahesh'));
      await tester.pumpAndSettle();

      // Cloud attached section should be displayed
      expect(find.text('Attached Medical Records (Cloud Linked)'), findsOneWidget);
      expect(find.text('STREAM & PREVIEW'), findsOneWidget);

      // Launch document viewer via STREAM & PREVIEW
      await tester.ensureVisible(find.text('STREAM & PREVIEW'));
      await tester.tap(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Remote Record: Mahesh'), findsOneWidget);
      expect(find.textContaining('Blood pressure 120/80'), findsOneWidget);

      // Close viewer
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Blood pressure 120/80'), findsNothing);
    });

    testWidgets('handles local patient records from SQLite and launches document viewer successfully', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      await db.saveUserProfile({
        'user_id': 'LOCAL_PATIENT_01',
        'name': 'Gopal Rao',
        'blood_group': 'B+',
        'allergies': 'Penicillin',
        'chronic_conditions': 'Hypertension',
        'current_medications': 'Amlodipine 5mg',
      });

      await db.saveReport({
        'id': 'REP_LOCAL_01',
        'user_id': 'LOCAL_PATIENT_01',
        'title': 'Previous Discharge Summary',
        'file_name': 'summary.txt',
        'file_path': '',
        'file_type': 'DOC',
        'notes': 'Discharged in stable condition with regular followup advice.',
        'content': 'Discharged in stable condition with regular followup advice.',
        'synced': 1,
      });

      await db.insertTriageAlert({
        'id': 'ALERT_LOCAL_01',
        'user_id': 'LOCAL_PATIENT_01',
        'patient_name': 'Gopal Rao',
        'sender_phone': '+919876543200',
        'emergency_type': 'Hypertensive Crisis',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'status': 'Pending',
        'received_at': '2026-09-22T06:20:00.000Z',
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

      await tester.tap(find.text('Gopal Rao'));
      await tester.pumpAndSettle();

      // Check profile loaded
      expect(find.text('Penicillin'), findsOneWidget);
      expect(find.text('Hypertension'), findsOneWidget);

      await tester.ensureVisible(find.text('Previous Discharge Summary'));
      expect(find.text('Previous Discharge Summary'), findsOneWidget);

      // Tap VIEW on local report
      await tester.ensureVisible(find.text('VIEW'));
      await tester.tap(find.text('VIEW'));
      await tester.pumpAndSettle();

      expect(find.text('Previous Discharge Summary'), findsWidgets);
      expect(find.text('Stored Document File:'), findsOneWidget);
      expect(find.textContaining('Discharged in stable condition'), findsWidgets);

      // Close dialog
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
    });

    test('sanitizeMapUrl strips trailing stray newlines, digits like \\n3, and handles bare coordinate pairs', () {
      // 1. Google Maps URL with trailing newline and stray digit '\n3'
      const urlWithNewlineAndDigit = 'https://maps.google.com/?q=16.50620,80.64800\n3';
      expect(
        SMSSOSService.sanitizeMapUrl(urlWithNewlineAndDigit),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 2. Google Maps URL with whitespace, \r\n, and trailing digit
      const urlWithWhitespaceAndNewline = 'https://maps.google.com/?q=16.50620,80.64800 \r\n 3';
      expect(
        SMSSOSService.sanitizeMapUrl(urlWithWhitespaceAndNewline),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 3. Bare coordinate string with trailing newline and stray digit
      const bareCoordsWithStray = '16.50620,80.64800\n3';
      expect(
        SMSSOSService.sanitizeMapUrl(bareCoordsWithStray),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 4. Duplicate malformed protocols with trailing stray newline
      const malformedProtocol = 'https://https//maps.google.com/?q=16.50620,80.64800\n3';
      expect(
        SMSSOSService.sanitizeMapUrl(malformedProtocol),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 5. Fallback with lat and lng when empty
      expect(
        SMSSOSService.sanitizeMapUrl('', lat: 16.5062, lng: 80.6480),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );
    });

    testWidgets('OPEN MAPS button launches sanitized URI even with malformed coordinates and trailing \\n3', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final mockLauncher = MockUrlLauncher();
      final originalLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = mockLauncher;
      addTearDown(() {
        UrlLauncherPlatform.instance = originalLauncher;
      });

      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_MAP_CLEAN_01',
        'user_id': 'Kavita Rao',
        'patient_name': 'Kavita Rao',
        'sender_phone': '040-23305967; 040-23305968',
        'emergency_type': 'Severe Bleeding',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'map_url': 'https://maps.google.com/?q=16.50620,80.64800\n3',
        'status': 'Pending',
        'received_at': '2026-09-22T06:30:00.000Z',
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

      // Tap on card to open detail sheet
      await tester.tap(find.text('Kavita Rao'));
      await tester.pumpAndSettle();

      expect(find.text('OPEN MAPS'), findsOneWidget);

      // Tap OPEN MAPS
      await tester.tap(find.text('OPEN MAPS'));
      await tester.pumpAndSettle();

      // Ensure launched URL was sanitized and does not contain \n or 3
      expect(mockLauncher.launchedUrl, isNotNull);
      expect(mockLauncher.launchedUrl, equals('https://maps.google.com/?q=16.50620,80.64800'));
      expect(mockLauncher.launchedUrl, isNot(contains('\n')));

      // Close sheet
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    });

    testWidgets('handles report with cloud_url NONE gracefully without failing silently and opens local preview', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      await db.saveUserProfile({
        'user_id': 'NONE_REPORT_PATIENT',
        'name': 'Anil Sharma',
        'blood_group': 'O+',
      });

      await db.saveReport({
        'id': 'REP_NONE_01',
        'user_id': 'NONE_REPORT_PATIENT',
        'title': 'Emergency Doctor Clinical Note',
        'file_name': 'note.txt',
        'file_path': '',
        'file_type': 'DOC',
        'cloud_url': 'NONE',
        'notes': 'Patient arrived conscious, administered saline drip.',
        'content': 'Patient arrived conscious, administered saline drip.',
        'synced': 1,
      });

      await db.insertTriageAlert({
        'id': 'ALERT_NONE_01',
        'user_id': 'NONE_REPORT_PATIENT',
        'patient_name': 'Anil Sharma',
        'sender_phone': '+919876543111',
        'emergency_type': 'Dehydration',
        'priority': 'YELLOW',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'cloud_report_url': 'NONE',
        'status': 'Pending',
        'received_at': '2026-09-22T06:35:00.000Z',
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

      await tester.tap(find.text('Anil Sharma'));
      await tester.pumpAndSettle();

      // Tap on the report item in the list
      await tester.ensureVisible(find.text('Emergency Doctor Clinical Note'));
      await tester.tap(find.text('Emergency Doctor Clinical Note'));
      await tester.pumpAndSettle();

      // Expect local document details dialog to open successfully
      expect(find.text('Emergency Doctor Clinical Note'), findsWidgets);
      expect(find.text('Stored Document File:'), findsOneWidget);
      expect(find.textContaining('administered saline drip'), findsWidgets);

      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
    });

    testWidgets('Triage module opens when SOS is sent with uploaded files AND saved records in patient login', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;

      // 1. Patient saved their profile in patient login
      await db.saveUserProfile({
        'user_id': 'PATIENT_WITH_RECORDS',
        'name': 'Lakshmi Narayana',
        'blood_group': 'B+',
        'allergies': 'Penicillin',
        'chronic_conditions': 'Type 2 Diabetes',
        'current_medications': 'Metformin 500mg',
      });

      // 2. Patient saved medical reports in patient login
      await db.saveReport({
        'id': 'LOCAL_REP_01',
        'user_id': 'PATIENT_WITH_RECORDS',
        'title': 'Hospital Blood Test Panel',
        'file_name': 'blood_test.pdf',
        'file_path': '/storage/emulated/0/Download/blood_test.pdf',
        'file_type': 'PDF',
        'notes': 'HbA1c 6.8%',
        'synced': 1,
      });
      await db.saveReport({
        'id': 'LOCAL_REP_02',
        'user_id': 'PATIENT_WITH_RECORDS',
        'title': 'Prior ECG Cardiogram',
        'file_name': 'ecg_cardio.jpg',
        'file_path': '/storage/emulated/0/Download/ecg_cardio.jpg',
        'file_type': 'IMG',
        'notes': 'Normal sinus rhythm',
        'synced': 1,
      });

      // 3. SOS payload sent with uploaded cloud file token
      const rawPayload = 'Lakshmi Narayana;16.50620,80.64800;Snake Bite;sb:PATIENT_WITH_RECORDS/emergency_report.pdf;RED;https://maps.google.com/?q=16.50620,80.64800';

      // Seed mock document in StorageService
      const normalizedCloudUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/PATIENT_WITH_RECORDS/emergency_report.pdf';
      StorageService.instance.seedMockDocument(
        normalizedCloudUrl,
        utf8.encode('Emergency clinical summary: Snake bite antivenom administered.'),
        contentType: 'text/plain',
      );

      // Insert incoming SOS triage alert into triage queue (as would arrive from SMS or local dispatch)
      await db.insertTriageAlert({
        'id': 'ALERT_WITH_FILES',
        'user_id': 'PATIENT_WITH_RECORDS',
        'patient_name': 'Lakshmi Narayana',
        'sender_phone': '+919988776655',
        'emergency_type': 'Snake Bite',
        'priority': 'RED',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'map_url': 'https://maps.google.com/?q=16.50620,80.64800',
        'cloud_report_url': 'sb:PATIENT_WITH_RECORDS/emergency_report.pdf',
        'raw_payload': rawPayload,
        'status': 'Pending',
        'received_at': '2026-09-30T14:00:00.000Z',
      });

      // 4. Open Hospital Responder Portal
      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-01',
            responderName: 'Dr. Ramesh Kumar',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lakshmi Narayana'), findsOneWidget);
      expect(find.text('Emergency: Snake Bite'), findsOneWidget);

      // 5. Tap on the patient card to open the triage module
      await tester.tap(find.text('Lakshmi Narayana'));
      await tester.pumpAndSettle();

      // 6. Verify triage bottom sheet opened successfully without crashing
      expect(find.text('Case ID: ALERT_WITH_FILES • Received: 2026-09-30T14:00'), findsOneWidget);
      expect(find.text('DISPATCH RESPONSE & SEND SMS ACK'), findsOneWidget);
      expect(find.text('Attached Medical Records (Cloud Linked)'), findsOneWidget);
      expect(find.text('CLOUD ATTACHED'), findsOneWidget);
      expect(find.text('Remote Medical Record Attached'), findsOneWidget);
      expect(find.text('STREAM & PREVIEW'), findsOneWidget);

      // Verify the locally saved reports are also listed
      expect(find.text('Hospital Blood Test Panel'), findsOneWidget);
      expect(find.text('Prior ECG Cardiogram'), findsOneWidget);

      // Close sheet cleanly
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    });
  });
}
