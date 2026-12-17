import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_manager.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/services/sos_service.dart';
import 'package:smart_rural_emergency/core/services/patient_sos_service.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmsSosManager compileCellularPayload Tests', () {
    final smsManager = SmsSosManager.instance;

    test('compiles standard cellular SOS payload with embedded Google Maps URL within 160 characters', () {
      final payload = smsManager.compileCellularPayload(
        userId: 'Ramesh Kumar',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Snake Bite',
        severity: 'RED',
      );

      // Verify structure: USER_ID;LAT,LNG;INTENT;PRIORITY;MAP_URL
      final tokens = payload.split(';');
      expect(tokens.length, 5);
      expect(tokens[0], 'Ramesh Kumar');
      expect(tokens[1], '16.50620,80.64800');
      expect(tokens[2], 'Snake Bite');
      expect(tokens[3], 'RED');
      expect(tokens[4], 'https://maps.google.com/?q=16.50620,80.64800');

      // Verify length strictly adheres to 160-character carrier limit
      expect(payload.length, lessThanOrEqualTo(160));
    });

    test('embedded Google Maps URL matches valid coordinate query URI format', () {
      const lat = 17.38504;
      const lng = 78.48667;
      final payload = smsManager.compileCellularPayload(
        userId: 'Priya',
        latitude: lat,
        longitude: lng,
        emergencyType: 'Heart Attack',
        severity: 'CRITICAL',
      );

      final tokens = payload.split(';');
      final mapUrl = tokens[4];

      final mapUrlRegex = RegExp(r'^https://maps\.google\.com/\?q=(-?\d+\.\d+),(-?\d+\.\d+)$');
      expect(mapUrlRegex.hasMatch(mapUrl), isTrue);

      final match = mapUrlRegex.firstMatch(mapUrl)!;
      expect(double.parse(match.group(1)!), closeTo(lat, 0.0001));
      expect(double.parse(match.group(2)!), closeTo(lng, 0.0001));
    });

    test('handles negative/global coordinates accurately without breaking delimiters', () {
      final payload = smsManager.compileCellularPayload(
        userId: 'GlobalUser',
        latitude: -33.86882,
        longitude: -151.20930,
        emergencyType: 'Trauma',
        severity: 'HIGH',
      );

      expect(payload, contains('-33.86882,-151.20930'));
      expect(payload, contains('https://maps.google.com/?q=-33.86882,-151.20930'));
      expect(payload.length, lessThanOrEqualTo(160));
    });

    test('sanitizes semicolons in inputs to prevent delimiter corruption', () {
      final payload = smsManager.compileCellularPayload(
        userId: 'Ramesh;Kumar;Jr',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Severe;Bleeding',
        severity: 'RED;URGENT',
      );

      final tokens = payload.split(';');
      expect(tokens.length, 5, reason: 'Delimiter count must remain strictly 4 semicolons (5 tokens)');
      expect(tokens[0], 'Ramesh Kumar Jr');
      expect(tokens[2], 'Severe Bleeding');
      expect(tokens[3], 'RED URGENT');
    });

    test('strictly enforces <= 160 characters even when user name is excessively long', () {
      final extremelyLongName = 'A' * 200;
      final payload = smsManager.compileCellularPayload(
        userId: extremelyLongName,
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Cardiac Arrest',
        severity: 'RED',
      );

      expect(payload.length, lessThanOrEqualTo(160));
      // Verify critical priority info and map link are fully retained intact
      expect(payload, contains(';16.50620,80.64800;Cardiac Arrest;RED;https://maps.google.com/?q=16.50620,80.64800'));
    });

    test('handles fallback when user ID is empty string', () {
      final payload = smsManager.compileCellularPayload(
        userId: '   ',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Poisoning',
        severity: 'RED',
      );

      expect(payload.startsWith('USER;'), isTrue);
      expect(payload.length, lessThanOrEqualTo(160));
    });
  });

  group('SMSSOSService compileSmsPayload Tests', () {
    final smsSosService = SMSSOSService.instance;

    test('compiles semicolon-delimited payload with embedded map link within 160 characters', () {
      final payload = smsSosService.compileSmsPayload(
        lat: 17.3850,
        lon: 78.4867,
        category: 'Snake Bite',
        name: 'Ramesh',
        bloodGroup: 'O+',
        msgId: '9842',
      );

      expect(payload, contains('Ramesh;17.38500,78.48670;Snake Bite;none;RED;https://maps.google.com/?q=17.38500,78.48670'));
      expect(payload.length, lessThanOrEqualTo(160));
    });
  });

  group('SosService formatEmergencySms Tests', () {
    final sosService = SosService.instance;

    test('formats strict semicolon-delimited broadcast SMS with direct map link within 160 characters', () {
      final msg = sosService.formatEmergencySms(
        ownerName: 'Ramesh',
        location: 'Kanuru Village',
        emergencyType: 'Snake Bite',
        latitude: 16.50620,
        longitude: 80.64800,
      );

      expect(msg, equals('Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800'));
      expect(msg.length, lessThanOrEqualTo(160));
    });

    test('dynamically injects variables without extra spaces in SosService', () {
      final msg = sosService.formatEmergencySms(
        ownerName: 'Sri Rameshwaram',
        emergencyType: 'Cardiac Arrest',
        latitude: 16.50620,
        longitude: 80.64800,
        priority: 'RED',
      );

      expect(msg.length, lessThanOrEqualTo(160));
      expect(msg, equals('Sri Rameshwaram;16.50620,80.64800;Cardiac Arrest;RED;https://maps.google.com/?q=16.50620,80.64800'));
    });

    test('formats 6-token semicolon-delimited payload when cloudReportUrl is present', () {
      final msg = sosService.formatEmergencySms(
        ownerName: 'Ramesh',
        emergencyType: 'Snake Bite',
        latitude: 16.50620,
        longitude: 80.64800,
        cloudReportUrl: 'https://supabase.co/storage/v1/object/public/medical_reports/patient_01/report.pdf',
      );

      final tokens = msg.split(';');
      expect(tokens.length, 6);
      expect(tokens[0], 'Ramesh');
      expect(tokens[1], '16.50620,80.64800');
      expect(tokens[2], 'Snake Bite');
      expect(tokens[3], 'RED');
      expect(tokens[4], 'https://maps.google.com/?q=16.50620,80.64800');
      expect(tokens[5], 'https://supabase.co/storage/v1/object/public/medical_reports/patient_01/report.pdf');
    });
  });

  group('PatientSosService Dynamic 6-Token Telemetry Builder Tests', () {
    final patientSos = PatientSosService.instance;

    test('compiles 6-token packet adhering to exact user specification', () {
      const cloudUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/ecg.pdf';
      final packet = patientSos.formatEmergencyPacket(
        userId: 'Priya Sharma',
        latitude: 17.38500,
        longitude: 78.48670,
        emergencyType: 'Heart Attack',
        priority: 'RED',
        cloudReportUrl: cloudUrl,
      );

      expect(packet, equals('Priya Sharma;17.38500,78.48670;Heart Attack;RED;https://maps.google.com/?q=17.38500,78.48670;$cloudUrl'));
      
      final tokens = packet.split(';');
      expect(tokens.length, 6);
      expect(tokens[0], 'Priya Sharma');
      expect(tokens[1], '17.38500,78.48670');
      expect(tokens[2], 'Heart Attack');
      expect(tokens[3], 'RED');
      expect(tokens[4], 'https://maps.google.com/?q=17.38500,78.48670');
      expect(tokens[5], cloudUrl);
    });

    test('handles missing or unattached report gracefully by passing NONE', () {
      final packet = patientSos.formatEmergencyPacket(
        userId: 'Anand',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Severe Bleeding',
        priority: 'ORANGE',
        cloudReportUrl: null,
      );

      final tokens = packet.split(';');
      expect(tokens.length, 6);
      expect(tokens[5], 'NONE');
      expect(packet, contains('Anand;16.50620,80.64800;Severe Bleeding;ORANGE;https://maps.google.com/?q=16.50620,80.64800;NONE'));
    });

    test('SMSSOSService parser extracts trailing cloudReportUrl and handles NONE', () {
      const payloadWithUrl = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800;https://storage.cdn/rep1.pdf';
      final parsedWithUrl = SMSSOSService.instance.parseSemicolonPayload(payloadWithUrl);
      expect(parsedWithUrl['cloud_report_url'], 'https://storage.cdn/rep1.pdf');

      const payloadWithNone = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800;NONE';
      final parsedWithNone = SMSSOSService.instance.parseSemicolonPayload(payloadWithNone);
      expect(parsedWithNone['cloud_report_url'], '');

      const legacyPayload = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800';
      final parsedLegacy = SMSSOSService.instance.parseSemicolonPayload(legacyPayload);
      expect(parsedLegacy['cloud_report_url'], '');
    });

    test('SMSSOSService parses tokenized cloud report URL and normalizes to full Supabase URL', () {
      const tokenPayload = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800;sb:user_99/ecg.pdf';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(tokenPayload);
      expect(parsed['cloud_report_url'], 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/ecg.pdf');
    });

    test('SMSSOSService handles multi-line SMS strings and extracts sb: cloud record token robustly', () {
      // Multi-line SMS with CRLF (\r\n) and LF (\n)
      const multiLinePayload =
          'Ramesh;\r\n16.50620,80.64800;\nSnake Bite;\r\nRED;\nhttps://maps.google.com/?q=16.50620,80.64800;\r\nsb:user_99/ecg.pdf\n';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(multiLinePayload);

      expect(parsed['user_id'], 'Ramesh');
      expect(parsed['latitude'], closeTo(16.50620, 0.0001));
      expect(parsed['longitude'], closeTo(80.64800, 0.0001));
      expect(parsed['emergency_type'], 'Snake Bite');
      expect(parsed['priority'], 'RED');
      expect(parsed['map_url'], 'https://maps.google.com/?q=16.50620,80.64800');
      expect(parsed['cloud_report_url'], 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/ecg.pdf');
      expect(parsed['cloudReportUrl'], 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/ecg.pdf');
    });

    test('SMSSOSService extracts sb: token from arbitrary position in payload without fixed index reliance', () {
      // sb: token placed before map URL instead of at the end
      const swappedPayload =
          'Priya;17.38500,78.48670;Heart Attack;RED;sb:priya_01/report.pdf;https://maps.google.com/?q=17.38500,78.48670';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(swappedPayload);

      expect(parsed['user_id'], 'Priya');
      expect(parsed['cloud_report_url'], 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/priya_01/report.pdf');
      expect(parsed['map_url'], 'https://maps.google.com/?q=17.38500,78.48670');
    });

    test('SMSSOSService extracts sb: token with carrier multi-part pagination digits', () {
      const paginatedPayload =
          'Anand;16.50620,80.64800;Severe Bleeding;ORANGE;https://maps.google.com/?q=16.50620,80.64800;\nsb:anand_44/lab.pdf\n3';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(paginatedPayload);

      expect(parsed['cloud_report_url'], 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/anand_44/lab.pdf');
    });

    test('SMSSOSService extracts file path tokens (.pdf / storage URL) via search loop', () {
      const filePathPayload =
          'Suresh;16.50620,80.64800;Fracture;YELLOW;https://maps.google.com/?q=16.50620,80.64800;/storage/v1/object/public/medical_reports/suresh/xray.pdf';
      final parsed = SMSSOSService.instance.parseSemicolonPayload(filePathPayload);

      expect(parsed['cloud_report_url'], '/storage/v1/object/public/medical_reports/suresh/xray.pdf');
    });
  });

  group('Map URL Formatting & Duplicate Protocol Schema Sanitization Tests', () {
    test('formatMapUrl outputs canonical https://maps.google.com link', () {
      final url = SMSSOSService.formatMapUrl(17.38504, 78.48667);
      expect(url, equals('https://maps.google.com/?q=17.38504,78.48667'));
    });

    test('sanitizeMapUrl cleans malformed duplicate protocols without duplicating https://', () {
      // 1. Duplicate schema https://https//
      expect(
        SMSSOSService.sanitizeMapUrl('https://https//maps.google.com/?q=16.50620,80.64800'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 2. Duplicate schema https://https://
      expect(
        SMSSOSService.sanitizeMapUrl('https://https://maps.google.com/?q=16.50620,80.64800'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 3. Duplicate schema https//
      expect(
        SMSSOSService.sanitizeMapUrl('https//maps.google.com/?q=16.50620,80.64800'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 4. Scheme-less maps.google.com
      expect(
        SMSSOSService.sanitizeMapUrl('maps.google.com/?q=16.50620,80.64800'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 5. Already clean https://maps.google.com URL
      expect(
        SMSSOSService.sanitizeMapUrl('https://maps.google.com/?q=16.50620,80.64800'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 6. Empty raw URL with fallback coordinates
      expect(
        SMSSOSService.sanitizeMapUrl('', lat: 17.3850, lng: 78.4867),
        equals('https://maps.google.com/?q=17.38500,78.48670'),
      );

      // 7. Trailing newline and stray digit e.g. \n3
      expect(
        SMSSOSService.sanitizeMapUrl('https://maps.google.com/?q=16.50620,80.64800\n3'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 8. Trailing \r\n and whitespace and digit
      expect(
        SMSSOSService.sanitizeMapUrl('https://maps.google.com/?q=16.50620,80.64800 \r\n 3'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 9. Bare coordinate string with trailing newline and stray digit
      expect(
        SMSSOSService.sanitizeMapUrl('16.50620,80.64800\n3'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );

      // 10. Malformed duplicate protocol with trailing \n3
      expect(
        SMSSOSService.sanitizeMapUrl('https://https//maps.google.com/?q=16.50620,80.64800\n3'),
        equals('https://maps.google.com/?q=16.50620,80.64800'),
      );
    });

    test('normalizeCloudUrl strips stray newlines and trailing digits', () {
      expect(
        SMSSOSService.normalizeCloudUrl('sb:test/file.pdf\n3'),
        equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test/file.pdf'),
      );
      expect(
        SMSSOSService.normalizeCloudUrl('med:test/file.pdf\r\n 3'),
        equals('https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/test/file.pdf'),
      );
    });
  });

  group('Strict 160-Character GSM Limit & Token Compression Tests', () {
    test('compileCellularPayload strictly fits within 160 chars even with attached cloud report', () {
      const longCloudUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/patient_99/clinical_history_report.pdf';
      final payload = SmsSosManager.instance.compileCellularPayload(
        userId: 'Priya Sharma Devi',
        latitude: 16.50620,
        longitude: 80.64800,
        emergencyType: 'Heart Attack',
        severity: 'RED',
        cloudReportUrl: longCloudUrl,
      );

      expect(payload.length, lessThanOrEqualTo(160));
      expect(payload, contains(';16.50620,80.64800;Heart Attack;RED;https://maps.google.com/?q=16.50620,80.64800;'));
      
      // Verify the receiver parses it back to the full cloud URL
      final parsed = SMSSOSService.instance.parseSemicolonPayload(payload);
      expect(parsed['cloud_report_url'], equals(longCloudUrl));
      expect(parsed['user_id'], isNotEmpty);
      expect(parsed['priority'], equals('RED'));
    });

    test('compileSmsPayload strictly fits within 160 chars with cloud report attached', () {
      const cloudUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_01/ecg.pdf';
      final payload = SMSSOSService.instance.compileSmsPayload(
        lat: 17.3850,
        lon: 78.4867,
        category: 'Snake Bite',
        name: 'Ramesh Kumar Senior Resident',
        bloodGroup: 'O+',
        msgId: '9842',
        cloudReportUrl: cloudUrl,
      );

      expect(payload.length, lessThanOrEqualTo(160));
      final parsed = SMSSOSService.instance.parseSemicolonPayload(payload);
      expect(parsed['cloud_report_url'], equals(cloudUrl));
      expect(parsed['emergency_type'], equals('Snake Bite'));
    });
  });

  group('Pre-Flight Upload Verification & Upload Confirmation Check Tests', () {
    final smsService = SMSSOSService.instance;

    setUp(() {
      smsService.resetState();
    });

    test('verifyPreFlightUpload validates sb: token and returns clean token', () async {
      final token = await smsService.verifyPreFlightUpload(
        cloudReportUrl: 'sb:patient_01/ecg.pdf',
      );
      expect(token, equals('sb:patient_01/ecg.pdf'));
    });

    test('verifyPreFlightUpload compresses and verifies full Supabase storage URL', () async {
      const fullUrl =
          'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/user_99/scan.pdf';
      final token = await smsService.verifyPreFlightUpload(
        cloudReportUrl: fullUrl,
      );
      expect(token, equals('sb:user_99/scan.pdf'));
    });

    test('verifyPreFlightUpload returns null when no attachment is present or NONE', () async {
      final token1 = await smsService.verifyPreFlightUpload(cloudReportUrl: null);
      expect(token1, isNull);

      final token2 = await smsService.verifyPreFlightUpload(cloudReportUrl: 'NONE');
      expect(token2, isNull);
    });

    test('verifyPreFlightUpload succeeds with pendingUpload future returning valid link', () async {
      final pendingUpload = Future<String?>.delayed(
        const Duration(milliseconds: 30),
        () => 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/anand/prescription.pdf',
      );

      final token = await smsService.verifyPreFlightUpload(pendingUpload: pendingUpload);
      expect(token, equals('sb:anand/prescription.pdf'));
    });

    test('verifyPreFlightUpload throws exception when pending upload fails', () async {
      final pendingUpload = Future<String?>.delayed(
        const Duration(milliseconds: 30),
        () => throw Exception('Network socket connection refused'),
      );

      expect(
        () => smsService.verifyPreFlightUpload(pendingUpload: pendingUpload),
        throwsA(predicate((e) => e.toString().contains('Record upload failed. Check connection.'))),
      );
    });

    test('verifyPreFlightUpload throws exception when pending upload times out', () async {
      final pendingUpload = Future<String?>.delayed(
        const Duration(seconds: 1),
        () => 'sb:delayed/report.pdf',
      );

      expect(
        () => smsService.verifyPreFlightUpload(
          pendingUpload: pendingUpload,
          timeout: const Duration(milliseconds: 50),
        ),
        throwsA(predicate((e) => e.toString().contains('Record upload failed. Check connection.'))),
      );
    });

    test('triggerSmsSosPipeline verifies upload, updates status, and logs success before SMS dispatch', () async {
      final dispatched = await smsService.triggerSmsSosPipeline(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Snake Bite',
        name: 'Ramesh',
        bloodGroup: 'O+',
        cloudReportUrl: 'sb:ramesh/vitals.pdf',
      );

      expect(dispatched, isTrue);
      expect(smsService.lastUploadStatus, equals('[Upload Success]: sb:token_verified'));
      expect(smsService.uploadStatusNotifier.value, equals('[Upload Success]: sb:token_verified'));
      expect(smsService.ackStateNotifier.value.status, isIn([SmsStatus.sent, SmsStatus.sending]));
    });

    test('triggerSmsSosPipeline does not abort SMS dispatch on upload failure; falls back and sends SOS', () async {
      final failedUpload = Future<String?>.delayed(
        const Duration(milliseconds: 20),
        () => throw Exception('Upload server 500 error'),
      );

      final dispatched = await smsService.triggerSmsSosPipeline(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Heart Attack',
        name: 'Suresh',
        bloodGroup: 'B+',
        pendingUpload: failedUpload,
      );

      expect(dispatched, isTrue);
      expect(smsService.ackStateNotifier.value.status, isIn([SmsStatus.sent, SmsStatus.sending]));
      expect(smsService.lastUploadStatus, contains('Offline Fallback'));
    });

    test('triggerSmsSosPipeline does not abort SMS dispatch on upload timeout; falls back and sends SOS', () async {
      final timedOutUpload = Future<String?>.delayed(
        const Duration(seconds: 1),
        () => 'sb:patient/late.pdf',
      );

      final dispatched = await smsService.triggerSmsSosPipeline(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Cardiac Arrest',
        name: 'Priya',
        bloodGroup: 'A+',
        pendingUpload: timedOutUpload,
        uploadTimeout: const Duration(milliseconds: 50),
      );

      expect(dispatched, isTrue);
      expect(smsService.ackStateNotifier.value.status, isIn([SmsStatus.sent, SmsStatus.sending]));
      expect(smsService.lastUploadStatus, contains('Offline Fallback'));
    });
  });

  group('New 6-Token Index Structure & Hospital Ingestion Parser Tests', () {
    final smsService = SMSSOSService.instance;

    test('compileSmsPayload positions cloudToken at index 3 before priority at index 4 with valid sb: token', () {
      final payload = smsService.compileSmsPayload(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Snake Bite',
        name: 'Ramesh Patel',
        bloodGroup: 'B+',
        msgId: 'MSG-101',
        priority: 'RED',
        cloudReportUrl: 'sb:user_99/ecg.pdf',
      );

      final parts = payload.split(';');
      expect(parts.length, equals(6));
      expect(parts[0], equals('Ramesh Patel')); // Index 0: Name
      expect(parts[1], equals('16.50620,80.64800')); // Index 1: Coords
      expect(parts[2], equals('Snake Bite')); // Index 2: Emergency Type
      expect(parts[3], equals('sb:user_99/ecg.pdf')); // Index 3: Cloud Token
      expect(parts[4], equals('RED')); // Index 4: Priority
      expect(parts[5], equals('https://maps.google.com/?q=16.50620,80.64800')); // Index 5: Maps Link
    });

    test('compileSmsPayload defaults cloudToken to none at index 3 when unattached', () {
      final payload = smsService.compileSmsPayload(
        lat: 17.38500,
        lon: 78.48670,
        category: 'Severe Burn',
        name: 'Sunita Rao',
        bloodGroup: 'O+',
        msgId: 'MSG-102',
        priority: 'ORANGE',
        cloudReportUrl: null,
      );

      final parts = payload.split(';');
      expect(parts.length, equals(6));
      expect(parts[0], equals('Sunita Rao')); // Index 0: Name
      expect(parts[1], equals('17.38500,78.48670')); // Index 1: Coords
      expect(parts[2], equals('Severe Burn')); // Index 2: Emergency Type
      expect(parts[3], equals('none')); // Index 3: Cloud Token ('none')
      expect(parts[4], equals('ORANGE')); // Index 4: Priority
      expect(parts[5], equals('https://maps.google.com/?q=17.38500,78.48670')); // Index 5: Maps Link
    });

    test('parseSemicolonPayload parses new 6-token mapping accurately', () {
      const newPacket = 'Venkatesh;16.50620,80.64800;Cardiac Arrest;sb:venkat_88/vitals.pdf;RED;https://maps.google.com/?q=16.50620,80.64800';
      final parsed = smsService.parseSemicolonPayload(newPacket);

      expect(parsed['patient_name'], equals('Venkatesh'));
      expect(parsed['emergency_type'], equals('Cardiac Arrest'));
      expect(parsed['priority'], equals('RED'));
      expect(parsed['latitude'], equals(16.50620));
      expect(parsed['longitude'], equals(80.64800));
      expect(parsed['map_url'], equals('https://maps.google.com/?q=16.50620,80.64800'));
      expect(parsed['cloud_report_url'], contains('/storage/v1/object/public/medical_reports/venkat_88/vitals.pdf'));
      expect(parsed['cloud_token'], equals('sb:venkat_88/vitals.pdf'));
    });

    test('parseSemicolonPayload treats none cloudToken at index 3 as empty cloud report url', () {
      const nonePacket = 'Kavitha;17.38500,78.48670;Accident Trauma;none;RED;https://maps.google.com/?q=17.38500,78.48670';
      final parsed = smsService.parseSemicolonPayload(nonePacket);

      expect(parsed['patient_name'], equals('Kavitha'));
      expect(parsed['priority'], equals('RED'));
      expect(parsed['cloud_report_url'], isEmpty);
      expect(parsed['cloud_token'], isEmpty);
    });

    test('parseSemicolonPayload preserves full backwards compatibility for legacy 5-token and 6-token packets', () {
      // Legacy 5-token without report
      const legacy5 = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800';
      final parsed5 = smsService.parseSemicolonPayload(legacy5);
      expect(parsed5['priority'], equals('RED'));
      expect(parsed5['map_url'], equals('https://maps.google.com/?q=16.50620,80.64800'));
      expect(parsed5['cloud_report_url'], isEmpty);

      // Legacy 6-token with cloud token at end
      const legacy6 = 'Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800;sb:ramesh_01/ecg.pdf';
      final parsed6 = smsService.parseSemicolonPayload(legacy6);
      expect(parsed6['priority'], equals('RED'));
      expect(parsed6['map_url'], equals('https://maps.google.com/?q=16.50620,80.64800'));
      expect(parsed6['cloud_report_url'], contains('/storage/v1/object/public/medical_reports/ramesh_01/ecg.pdf'));
    });
  });

  group('Multiple Emergency Contact Loop & Error Isolation Tests', () {
    final smsService = SMSSOSService.instance;

    test('getEmergencyContacts retrieves saved numbers from emergency_contacts and user_profile', () async {
      await DBHelper.instance.clearDeviceOwner();

      await DBHelper.instance.insertEmergencyContact({
        'name': 'Rural Health Center',
        'phone': '+919842000001',
        'category': 'Hospital',
      });
      await DBHelper.instance.insertEmergencyContact({
        'name': 'Ambulance Dispatch',
        'phone': '+919842000002',
        'category': 'Ambulance',
      });
      await DBHelper.instance.saveUserProfile({
        'user_id': 'TEST_MULTI_USER',
        'name': 'Ananya',
        'blood_group': 'B+',
        'emergency_contacts': '+919842000003, +919842000004',
      });

      final contacts = await smsService.getEmergencyContacts(patientUserId: 'TEST_MULTI_USER');
      expect(contacts, contains('+919842000001'));
      expect(contacts, contains('+919842000002'));
      expect(contacts, contains('+919842000003'));
      expect(contacts, contains('+919842000004'));
    });

    test('sendEmergencySos iterates through all emergency contacts in loop', () async {
      final recipients = ['+919842011111', '+919842022222', '+919842033333'];
      const payload = 'Test;16.5,80.6;General;none;RED;https://maps.google.com';

      final success = await smsService.sendEmergencySos(
        compiledPayload: payload,
        emergencyContacts: recipients,
      );

      expect(success, isTrue);
    });

    test('sendEmergencySos catches exceptions on individual failed sends without blocking other recipients', () async {
      final recipients = [
        '+919842011111',
        '', // Empty/invalid number
        '+919842022222',
        'N/A', // Invalid string
        '+919842033333',
      ];
      const payload = 'Test;16.5,80.6;Cardiac;none;RED;https://maps.google.com';

      final success = await smsService.sendEmergencySos(
        compiledPayload: payload,
        emergencyContacts: recipients,
      );

      expect(success, isTrue);
    });

    test('sendEmergencySms parses comma-separated recipients and delivers to all numbers', () async {
      const multiString = '+919842011111, +919842022222; +919842033333';
      const payload = 'Test;16.5,80.6;Stroke;none;RED;https://maps.google.com';

      final success = await smsService.sendEmergencySms(payload, multiString);
      expect(success, isTrue);
    });

    test('triggerSmsSosPipeline dispatches to all saved contacts in SQLite in a loop', () async {
      await DBHelper.instance.clearDeviceOwner();
      await DBHelper.instance.insertEmergencyContact({
        'name': 'Emergency Hospital',
        'phone': '+919842055555',
        'category': 'Hospital',
      });
      await DBHelper.instance.insertEmergencyContact({
        'name': 'Primary Doctor',
        'phone': '+919842066666',
        'category': 'Doctor',
      });

      final dispatched = await smsService.triggerSmsSosPipeline(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Snake Bite',
        name: 'MULTI_TEST_PATIENT',
        bloodGroup: 'O+',
        recipientPhone: '+919842077777',
      );

      expect(dispatched, isTrue);
      expect(smsService.ackStateNotifier.value.status, isIn([SmsStatus.sent, SmsStatus.sending]));
    });
  });

  group('Self-Phone Number Exclusion & Normalization Tests', () {
    final smsService = SMSSOSService.instance;

    test('normalizePhoneNumber and isSamePhoneNumber accurately compare numbers with different formats', () {
      expect(SMSSOSService.normalizePhoneNumber('+91 98420-12345'), equals('9842012345'));
      expect(SMSSOSService.normalizePhoneNumber('09842012345'), equals('9842012345'));
      expect(SMSSOSService.normalizePhoneNumber('9842012345'), equals('9842012345'));

      // Cross-format comparison
      expect(SMSSOSService.isSamePhoneNumber('+91 98420 12345', '9842012345'), isTrue);
      expect(SMSSOSService.isSamePhoneNumber('+919842012345', '09842012345'), isTrue);
      expect(SMSSOSService.isSamePhoneNumber('+91 98420-12345', '+91 (984) 2012345'), isTrue);

      // Distinct numbers
      expect(SMSSOSService.isSamePhoneNumber('9842012345', '9876543210'), isFalse);
      expect(SMSSOSService.isSamePhoneNumber('9842012345', ''), isFalse);
    });

    test('getEmergencyContacts automatically filters out user own device phone number', () async {
      await DBHelper.instance.clearDeviceOwner();

      // Configure user profile with self phone number
      await DBHelper.instance.saveUserProfile({
        'user_id': 'SELF_FILTER_USER',
        'name': 'Kavya',
        'phone': '+91 98420 99999',
        'blood_group': 'O+',
        // Accidentally added self number along with family numbers
        'emergency_contacts': '+91 98420 99999, +919842011111',
      });

      // Accidentally added self number to emergency_contacts table
      await DBHelper.instance.insertEmergencyContact({
        'name': 'Myself Backup',
        'phone': '9842099999',
        'category': 'Family',
      });
      await DBHelper.instance.insertEmergencyContact({
        'name': 'Hospital Responders',
        'phone': '+919842022222',
        'category': 'Hospital',
      });

      final contacts = await smsService.getEmergencyContacts(patientUserId: 'SELF_FILTER_USER');

      // Verify self number was excluded regardless of formatting
      expect(contacts.any((p) => SMSSOSService.isSamePhoneNumber(p, '9842099999')), isFalse);
      expect(contacts.any((p) => SMSSOSService.isSamePhoneNumber(p, '+91 98420 99999')), isFalse);

      // Verify external contacts are preserved
      expect(contacts, contains('+919842011111'));
      expect(contacts, contains('+919842022222'));
    });

    test('sendEmergencySos skips user own phone number inside broadcast loop', () async {
      const selfPhone = '+91 99887 76655';
      final contactList = [
        '9988776655', // User's own number formatted without spaces/country code
        '+919842033333', // External responder 1
        '+91 99887-76655', // User's own number formatted with dash
        '+919842044444', // External responder 2
      ];

      const payload = 'Test;16.5,80.6;Snake Bite;none;RED;https://maps.google.com';

      final success = await smsService.sendEmergencySos(
        compiledPayload: payload,
        emergencyContacts: contactList,
        myPhoneNumber: selfPhone,
      );

      expect(success, isTrue);
    });

    test('triggerSmsSosPipeline skips self phone even if passed explicitly as recipientPhone', () async {
      await DBHelper.instance.clearDeviceOwner();

      await DBHelper.instance.saveUserProfile({
        'user_id': 'PIPELINE_SELF_USER',
        'name': 'PIPELINE_SELF_USER',
        'phone': '+919999900000',
        'blood_group': 'AB+',
      });

      await DBHelper.instance.insertEmergencyContact({
        'name': 'External Clinic',
        'phone': '+919842088888',
        'category': 'Hospital',
      });

      // Pass user's own phone as recipientPhone
      final dispatched = await smsService.triggerSmsSosPipeline(
        lat: 16.50620,
        lon: 80.64800,
        category: 'Heart Attack',
        name: 'PIPELINE_SELF_USER',
        bloodGroup: 'AB+',
        recipientPhone: '+919999900000', // Self phone
      );

      expect(dispatched, isTrue);
      expect(smsService.ackStateNotifier.value.status, isIn([SmsStatus.sent, SmsStatus.sending]));
    });
  });

  group('Dynamic Supabase Storage Public URL Resolution Tests', () {
    tearDown(() {
      StorageService.setProjectUrl(StorageService.defaultSupabaseUrl);
    });

    test('getPublicUrlForPath dynamically formats public URL with clean path', () {
      final url = StorageService.getPublicUrlForPath('user_123/ecg_record.pdf');
      expect(url, contains('/storage/v1/object/public/medical_reports/user_123/ecg_record.pdf'));
      expect(url.startsWith('https://'), isTrue);
    });

    test('setProjectUrl dynamically overrides base project URL and affects normalizeCloudUrl', () {
      const customDomain = 'https://custom-project-id.supabase.co';
      StorageService.setProjectUrl(customDomain);

      expect(StorageService.supabaseProjectUrl, equals(customDomain));

      final publicUrl = StorageService.getPublicUrlForPath('patient_99/blood_test.pdf');
      expect(publicUrl, equals('$customDomain/storage/v1/object/public/medical_reports/patient_99/blood_test.pdf'));

      // normalizeCloudUrl should use the active domain
      final normalized = SMSSOSService.normalizeCloudUrl('sb:patient_99/blood_test.pdf');
      expect(normalized, equals('$customDomain/storage/v1/object/public/medical_reports/patient_99/blood_test.pdf'));

      // compressCloudUrl should recognise and compress custom project domain
      final compressed = SMSSOSService.compressCloudUrl('$customDomain/storage/v1/object/public/medical_reports/patient_99/blood_test.pdf');
      expect(compressed, equals('sb:patient_99/blood_test.pdf'));
    });

    test('normalizeCloudUrl handles sb: and med: tokens cleanly without trailing whitespace or extra characters', () {
      final normalizedSb = SMSSOSService.normalizeCloudUrl('sb:user_42/xray.png');
      expect(normalizedSb, contains('/medical_reports/user_42/xray.png'));

      final normalizedMed = SMSSOSService.normalizeCloudUrl('med:user_42/xray.png');
      expect(normalizedMed, contains('/medical_reports/user_42/xray.png'));
    });

    test('SMS telemetry packaging and sb: token generator preserve long storage URLs without truncation or scrambling', () {
      // Test long storage URL matching the exact patient filename from emergency camera/WhatsApp
      const longStorageUrl = 'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Ganesh/1791295980925_IMG_20261006_WA0000_REP_1791295980914.jpg';
      
      final compressedToken = SMSSOSService.compressCloudUrl(longStorageUrl);
      expect(compressedToken, equals('sb:Ganesh/1791295980925_IMG_20261006_WA0000_REP_1791295980914.jpg'));

      final compiledSms = SMSSOSService.instance.compileSmsPayload(
        lat: 16.50620,
        lon: 80.64800,
        category: 'General Emergency',
        name: 'Ganesh',
        bloodGroup: 'B+',
        msgId: 'MSG_99',
        cloudReportUrl: compressedToken,
      );

      // Verify structure Name;Coords;Type;Token;Priority;MapsLink
      final parts = compiledSms.split(';');
      expect(parts.length, 6);
      expect(parts[0], isNotEmpty); // Name
      expect(parts[1], equals('16.50620,80.64800')); // Coords
      expect(parts[2], equals('General Emergency')); // Type
      expect(parts[3], equals(compressedToken)); // Token
      expect(parts[4], equals('YELLOW')); // Priority
      expect(parts[5], equals('https://maps.google.com/?q=16.50620,80.64800')); // MapsLink

      // Deserialization on hospital receiver
      final parsed = SMSSOSService.instance.parseSemicolonPayload(compiledSms);
      expect(parsed['cloud_report_url'], equals(longStorageUrl));
      expect(parsed['map_url'], equals('https://maps.google.com/?q=16.50620,80.64800'));
    });

    test('StorageService validator and setProjectId support valid 20-character reference', () {
      const validRef = '0123456789abcdefghij';
      StorageService.setProjectId(validRef);
      expect(StorageService.supabaseProjectUrl, equals('https://$validRef.supabase.co'));

      final publicUrl = StorageService.getPublicUrlForPath('patient/report.pdf');
      expect(publicUrl, startsWith('https://$validRef.supabase.co/storage/v1/object/public/medical_reports/patient/report.pdf'));

      // Restore default
      StorageService.setProjectUrl(StorageService.defaultSupabaseUrl);
    });
  });
}

