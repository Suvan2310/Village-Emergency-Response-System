import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';

class MockDnsFailureClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw const io.SocketException(
      "Failed host lookup: 'lmrgbssdveruetkmuarc.supabase.co'",
      osError: io.OSError("No address associated with hostname", 7),
    );
  }
}

class MockHandshakeFailureClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw const io.HandshakeException("TLS handshake failed: Handshake error in client");
  }
}

class MockTimeoutFailureClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw TimeoutException("Connection timed out after 8 seconds");
  }
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel sqfliteChannel = MethodChannel('com.tekartik.sqflite');
  const MethodChannel smsChannel = MethodChannel('com.smart_rural.emergency/sms');

  final List<Map<String, dynamic>> mockTriageDb = [];

  setUp(() async {
    mockTriageDb.clear();
    StorageService.instance.clearCache();
    StorageService.setProjectUrl(StorageService.defaultSupabaseUrl, persist: false);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      smsChannel,
      (MethodCall methodCall) async => true,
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
        if (methodCall.method == 'insert') {
          final args = methodCall.arguments as Map<dynamic, dynamic>?;
          if (args != null && args['values'] != null) {
            mockTriageDb.add(Map<String, dynamic>.from(args['values'] as Map));
          }
          return 1;
        }
        if (methodCall.method == 'query') {
          final table = (methodCall.arguments as Map?)?['table']?.toString();
          if (table == 'triage_queue') {
            return List<Map<String, dynamic>>.from(mockTriageDb);
          }
          return [];
        }
        return 1;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(smsChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(sqfliteChannel, null);
  });

  group('Supabase Storage URL Sanitization & DNS Fallback Tests', () {
    test('sanitizeBaseUrl strips trailing slashes, ensures https, and strips storage paths', () {
      expect(
        StorageService.sanitizeBaseUrl('https://myproject.supabase.co/'),
        equals('https://myproject.supabase.co'),
      );
      expect(
        StorageService.sanitizeBaseUrl('myproject.supabase.co'),
        equals('https://myproject.supabase.co'),
      );
      expect(
        StorageService.sanitizeBaseUrl('https://myproject.supabase.co/storage/v1/object/public'),
        equals('https://myproject.supabase.co'),
      );
    });

    test('storage link builder dynamically constructs public URL with real project ID lmrgbssdveruetkmuarc', () {
      expect(StorageService.defaultProjectId, equals('lmrgbssdveruetkmuarc'));
      expect(StorageService.supabaseProjectUrl, equals('https://lmrgbssdveruetkmuarc.supabase.co'));
      final builtUrl = StorageService.getPublicUrlForPath('patient_99/ecg.pdf');
      expect(
        builtUrl,
        equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_99/ecg.pdf'),
      );
    });

    test('sanitizeStorageUrl cleans malformed schemes, removes trailing whitespace/newlines and stray digits', () {
      const rawUrlWithStrayDigit = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/ecg.jpg\n 3';
      final sanitized = StorageService.sanitizeStorageUrl(rawUrlWithStrayDigit);
      expect(sanitized, equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/ecg.jpg'));

      const rawUrlWithDuplicateSlashes = 'https://lmrgbssdveruetkmuarc.supabase.co//storage/v1//object/public/medical_reports//Ganesh//ecg.jpg';
      final cleanedSlashes = StorageService.sanitizeStorageUrl(rawUrlWithDuplicateSlashes);
      expect(cleanedSlashes, equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/ecg.jpg'));

      const rawToken = 'sb:Ganesh/xray.png\r\n';
      final sanitizedToken = StorageService.sanitizeStorageUrl(rawToken);
      expect(sanitizedToken, equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/xray.png'));

      // Clean duplicate 'medical_reports/public/public/' path structure
      const duplicatePublicUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/public/public/Ganesh/ecg.jpg';
      final cleanedDuplicate = StorageService.sanitizeStorageUrl(duplicatePublicUrl);
      expect(cleanedDuplicate, equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/ecg.jpg'));

      // Clean redundant 'medical_reports/public/' path structure
      const singleRedundantPublicUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/public/Ganesh/ecg.jpg';
      final cleanedSingle = StorageService.sanitizeStorageUrl(singleRedundantPublicUrl);
      expect(cleanedSingle, equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/ecg.jpg'));

      // getPublicUrlForPath strips redundant leading public/
      expect(
        StorageService.getPublicUrlForPath('public/patient_99/ecg.pdf'),
        equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_99/ecg.pdf'),
      );
    });

    test('isMalformedUrl detects invalid or empty storage URLs', () {
      expect(StorageService.isMalformedUrl(''), isTrue);
      expect(StorageService.isMalformedUrl('   '), isTrue);
      expect(StorageService.isMalformedUrl('not-a-valid-url'), isTrue);
      expect(StorageService.isMalformedUrl('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient/ecg.pdf'), isFalse);
    });

    test('validateSupabaseUrl validates 20-character project reference length for .supabase.co domains', () {
      // Valid 20-character project ID
      expect(StorageService.validateSupabaseUrl('https://lmrgbssdveruetkmuarc.supabase.co'), isTrue);
      expect(StorageService.validateSupabaseUrl('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test.pdf'), isTrue);

      // Invalid project ID lengths (<20 or >20 characters)
      expect(StorageService.validateSupabaseUrl('https://shortproj.supabase.co'), isFalse);
      expect(StorageService.validateSupabaseUrl('https://toolongprojectidreference123456.supabase.co'), isFalse);
      expect(StorageService.validateSupabaseUrl('https://.supabase.co'), isFalse);

      // Non-supabase custom domains pass general validation
      expect(StorageService.validateSupabaseUrl('https://custom-cdn.example.org/records/file.pdf'), isTrue);
    });

    test('fetchRemoteDocument returns graceful error payload on DNS lookup failure when no cache exists', () async {
      final mockClient = MockDnsFailureClient();
      StorageService.customHttpClient = mockClient;
      addTearDown(() => StorageService.customHttpClient = null);

      const unreachableUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_x/test.pdf';

      final result = await StorageService.instance.fetchRemoteDocument(unreachableUrl);

      expect(result['success'], isFalse);
      expect(result['isDnsError'], isTrue);
      expect(
        result['error'],
        equals('Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration'),
      );
      expect(
        result['content'],
        equals('Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration'),
      );
    });

    test('fetchRemoteDocument automatically falls back to local cached asset when DNS lookup fails', () async {
      final mockClient = MockDnsFailureClient();
      StorageService.customHttpClient = mockClient;
      addTearDown(() => StorageService.customHttpClient = null);

      const unreachableUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/1790765093923_IMG.jpg';

      // Seed mock document in in-memory cache with filename match
      StorageService.instance.seedMockDocument(
        'local_cache_key_with_1790765093923_IMG.jpg',
        utf8.encode('FALLBACK_DOCUMENT_IMAGE_BYTES'),
        contentType: 'image/jpeg',
      );

      final result = await StorageService.instance.fetchRemoteDocument(unreachableUrl);

      expect(result['success'], isTrue);
      expect(result['isFallback'], isTrue);
      expect(result['fallbackSource'], contains('In-Memory Cache'));
      expect(result['isImage'], isTrue);
    });

    testWidgets('Hospital triage modal renders graceful inline error card with retry button on DNS failure', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Insert triage alert pointing to an unreachable DNS host
      const unreachableCloudUrl = 'https://nonexistent-host-8888.supabase.co/storage/v1/object/public/medical_reports/Ganesh/record.jpg';

      final db = DBHelper.instance;
      await db.insertTriageAlert({
        'id': 'ALERT_DNS_TEST_01',
        'user_id': 'Ganesh',
        'patient_name': 'Ganesh',
        'sender_phone': '+919988776655',
        'emergency_type': 'General Emergency',
        'priority': 'YELLOW',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'cloud_report_url': unreachableCloudUrl,
        'status': 'Pending',
        'received_at': '2026-09-30T16:15:00.000Z',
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

      // Open detail sheet
      await tester.tap(find.text('Ganesh'));
      await tester.pumpAndSettle();

      // Tap STREAM & PREVIEW
      await tester.ensureVisible(find.text('STREAM & PREVIEW'));
      await tester.tap(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();

      // Verify graceful inline error card is displayed instead of unhandled socket exception
      expect(
        find.text('Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration'),
        findsOneWidget,
      );
      expect(find.text('RETRY'), findsOneWidget);
      expect(find.text('EXTERNAL'), findsOneWidget);
      expect(find.text('CONFIG URL'), findsOneWidget);

      // Verify EXTERNAL button is interactive
      await tester.tap(find.text('EXTERNAL'));
      await tester.pump();

      // Verify retry button can be tapped cleanly
      await tester.tap(find.text('RETRY'));
      await tester.pump();
      expect(
        find.text('Streaming remote medical document...'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();

      // Verify graceful error card is back
      expect(
        find.text('Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration'),
        findsOneWidget,
      );

      // Close modal
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
      expect(find.text('Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration'), findsNothing);
    });

    test('validateSupabaseEndpoint returns structured PreflightValidationResult with host and diagnostics', () {
      final validRes = StorageService.validateSupabaseEndpoint('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient/ecg.pdf');
      expect(validRes.isValid, isTrue);
      expect(validRes.host, equals('lmrgbssdveruetkmuarc.supabase.co'));

      final invalidShortRes = StorageService.validateSupabaseEndpoint('https://shortid.supabase.co/storage/v1/object/public/medical_reports/patient/ecg.pdf');
      expect(invalidShortRes.isValid, isFalse);
      expect(invalidShortRes.projectRef, equals('shortid'));
      expect(invalidShortRes.errorMessage, contains('must be exactly 20 characters'));

      final invalidSchemeRes = StorageService.validateSupabaseEndpoint('ftp://lmrgbssdveruetkmuarc.supabase.co/file.pdf');
      expect(invalidSchemeRes.isValid, isFalse);
      expect(invalidSchemeRes.errorMessage, contains('Invalid URI scheme'));

      final emptyRes = StorageService.validateSupabaseEndpoint('');
      expect(emptyRes.isValid, isFalse);
      expect(emptyRes.errorMessage, contains('Empty Supabase endpoint'));
    });

    test('fetchRemoteDocument shields against HandshakeException and returns graceful payload', () async {
      final mockClient = MockHandshakeFailureClient();
      StorageService.customHttpClient = mockClient;
      addTearDown(() => StorageService.customHttpClient = null);

      const unreachableUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_tls/report.pdf';

      final result = await StorageService.instance.fetchRemoteDocument(unreachableUrl);

      expect(result['success'], isFalse);
      expect(result['isDnsError'], isTrue);
      expect(result['isHandshakeError'], isTrue);
      expect(result['error'], contains('Cloud Storage Unreachable'));
    });

    test('fetchRemoteDocument shields against TimeoutException and returns graceful payload', () async {
      final mockClient = MockTimeoutFailureClient();
      StorageService.customHttpClient = mockClient;
      addTearDown(() => StorageService.customHttpClient = null);

      const timeoutUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_slow/report.pdf';

      final result = await StorageService.instance.fetchRemoteDocument(timeoutUrl);

      expect(result['success'], isFalse);
      expect(result['isDnsError'], isTrue);
      expect(result['isTimeout'], isTrue);
      expect(result['error'], contains('Cloud Storage Unreachable'));
    });

    test('fetchRemoteDocument seamlessly falls back to local SQLite medical report notes on DNS failure', () async {
      final mockClient = MockDnsFailureClient();
      StorageService.customHttpClient = mockClient;
      addTearDown(() => StorageService.customHttpClient = null);

      const reportUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/clinical_summary.txt';

      // Seed local report in SQLite DBHelper memStore
      await DBHelper.instance.saveReport({
        'id': 'REPORT_OFFLINE_01',
        'user_id': 'user_99',
        'title': 'Emergency Clinical Summary',
        'file_name': 'clinical_summary.txt',
        'file_path': '',
        'file_type': 'text/plain',
        'notes': 'Patient allergic to Penicillin. Administered Epinephrine at 14:00.',
        'cloud_url': reportUrl,
      });

      final result = await StorageService.instance.fetchRemoteDocument(reportUrl);

      expect(result['success'], isTrue);
      expect(result['isFallback'], isTrue);
      expect(result['fallbackSource'], contains('Local Offline Medical Notes'));
      expect(result['content'], contains('Patient allergic to Penicillin'));
    });

    test('verifyStorageEndpointResolvable returns explicit NXDOMAIN diagnostic reason on DNS failure', () async {
      // Mock custom DNS resolver to simulate NXDOMAIN
      StorageService.customDnsResolver = (host) async => throw const io.SocketException(
        "Failed host lookup: 'lmrgbssdveruetkmuarc.supabase.co'",
        osError: io.OSError("No address associated with hostname", 7),
      );
      addTearDown(() => StorageService.customDnsResolver = null);

      final result = await StorageService.verifyStorageEndpointResolvable(
        'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test/record.pdf',
      );

      expect(result.isValid, isFalse);
      expect(result.isNxDomain, isTrue);
      expect(result.isDnsFailure, isTrue);
      expect(result.errorMessage, equals('Invalid Supabase Project Ref / Domain NXDOMAIN'));
    });

    test('verifyPreFlightUpload throws PreflightValidationException on unresolvable DNS endpoint', () async {
      StorageService.customDnsResolver = (host) async => throw const io.SocketException(
        "Failed host lookup: 'lmrgbssdveruetkmuarc.supabase.co'",
        osError: io.OSError("No address associated with hostname", 7),
      );
      addTearDown(() => StorageService.customDnsResolver = null);

      expect(
        () async => await SMSSOSService.instance.verifyPreFlightUpload(
          cloudReportUrl: 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test/doc.pdf',
        ),
        throwsA(isA<PreflightValidationException>().having(
          (e) => e.message,
          'message',
          contains('Invalid Supabase Project Ref / Domain NXDOMAIN'),
        )),
      );
    });

    test('triggerSmsSosPipeline does NOT halt cellular dispatch on DNS NXDOMAIN; falls back and sends SOS', () async {
      StorageService.customDnsResolver = (host) async => throw const io.SocketException(
        "Failed host lookup: 'lmrgbssdveruetkmuarc.supabase.co'",
        osError: io.OSError("No address associated with hostname", 7),
      );
      addTearDown(() => StorageService.customDnsResolver = null);

      final result = await SMSSOSService.instance.triggerSmsSosPipeline(
        name: 'Ramesh',
        lat: 16.5062,
        lon: 80.6480,
        category: 'Cardiac Arrest',
        bloodGroup: 'O+',
        recipientPhone: '+919988776655',
        cloudReportUrl: 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test/record.pdf',
      );

      // Emergency dispatch must succeed without being blocked by cloud storage resolution issues
      expect(result, isTrue);
      expect(SMSSOSService.instance.ackStateNotifier.value.status, equals(SmsStatus.sent));
      expect(SMSSOSService.instance.lastUploadStatus, contains('Offline Fallback'));
      // Pre-Flight Gate strictly rejects local: tokens, transmitting 'none' for peer safety
      expect(SMSSOSService.instance.ackStateNotifier.value.rawAckPayload, contains(';none;'));
    });

    test('compileSmsPayload strictly rejects local: tokens and safely transmits none for cellular SMS safety', () {
      // 1. Missing or local fallback token is strictly rejected and replaced with 'none'
      final payload1 = SMSSOSService.instance.compileSmsPayload(
        name: 'Suresh',
        lat: 16.5062,
        lon: 80.6480,
        category: 'Fracture',
        bloodGroup: 'B+',
        msgId: 'MSG_101',
        priority: 'AMBER',
        cloudReportUrl: '',
        fallbackToken: 'local:Suresh/report_01.pdf',
      );
      expect(payload1, contains(';none;'));

      // 2. Valid Supabase URL compiles compressed sb: token
      final payload2 = SMSSOSService.instance.compileSmsPayload(
        name: 'Suresh',
        lat: 16.5062,
        lon: 80.6480,
        category: 'Fracture',
        bloodGroup: 'B+',
        msgId: 'MSG_102',
        priority: 'AMBER',
        cloudReportUrl: 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Suresh/ecg.pdf',
      );
      expect(payload2, contains(';sb:Suresh/ecg.pdf;'));

      // 3. Local token passed directly in cloudReportUrl is also strictly rejected and compiled as 'none'
      final payload3 = SMSSOSService.instance.compileSmsPayload(
        name: 'Suresh',
        lat: 16.5062,
        lon: 80.6480,
        category: 'Fracture',
        bloodGroup: 'B+',
        msgId: 'MSG_103',
        priority: 'AMBER',
        cloudReportUrl: 'local:Suresh/report_01.pdf',
      );
      expect(payload3, contains(';none;'));

      // 4. Parsing incoming semicolon payload from peer device still handles legacy local tokens gracefully
      const legacyPayload = 'Suresh;16.50620,80.64800;Fracture;local:Suresh/report_01.pdf;AMBER;https://maps.google.com/?q=16.50620,80.64800';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(legacyPayload);
      expect(parsed, isNotNull);
      expect(parsed['local_cache_path'], equals('Suresh/report_01.pdf'));
      expect(parsed['cloud_report_url'], equals('local:Suresh/report_01.pdf'));
    });
  });
}
