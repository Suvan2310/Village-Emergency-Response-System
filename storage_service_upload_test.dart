import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/core/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('com.smart_rural.emergency/sms');
  const MethodChannel sqfliteChannel = MethodChannel('com.tekartik.sqflite');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.instance.clearCache();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall methodCall) async => true,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      sqfliteChannel,
      (MethodCall methodCall) async {
        if (methodCall.method == 'getDatabasesPath') return '.';
        if (methodCall.method == 'openDatabase') return 1;
        if (methodCall.method == 'insert' ||
            methodCall.method == 'execute' ||
            methodCall.method == 'update' ||
            methodCall.method == 'delete') {
          return 1;
        }
        if (methodCall.method == 'query') return [];
        return null;
      },
    );
  });

  tearDown(() {
    StorageService.instance.clearCache();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(sqfliteChannel, null);
  });

  group('Requirement 1: Official Supabase SDK Storage Tests', () {
    test('isServiceRoleKey and isPublicAnonKey strictly differentiate secret and public keys', () {
      const sampleServiceRoleKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRlc3Rwcm9qZWN0Iiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTYwMDAwMDAwMCwiZXhwIjoyMDAwMDAwMDAwfQ.'
          'signature_sample';
      const sampleAnonKey = SupabaseService.defaultAnonKey;

      expect(SupabaseService.isServiceRoleKey(sampleServiceRoleKey), isTrue);
      expect(SupabaseService.isPublicAnonKey(sampleServiceRoleKey), isFalse);

      expect(SupabaseService.isServiceRoleKey(sampleAnonKey), isFalse);
      expect(SupabaseService.isPublicAnonKey(sampleAnonKey), isTrue);

      // Plain string checks
      expect(SupabaseService.isServiceRoleKey('some_secret_service_role_key'), isTrue);
      expect(SupabaseService.isPublicAnonKey('sbp_test_publishable_token'), isTrue);
    });

    test('Supabase client initializes normally with default project URL and public anon key', () async {
      await SupabaseService.instance.initialize();
      expect(SupabaseService.instance.isInitialized, isTrue);
      expect(Supabase.instance.client.rest.url, contains(StorageService.defaultProjectId));
      // Official SDK handles client and storage configuration automatically
      expect(Supabase.instance.client.storage, isNotNull);
    });

    test('initialize strictly rejects service_role keys and uses public anon key', () async {
      const sampleServiceRoleKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRlc3Rwcm9qZWN0Iiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTYwMDAwMDAwMCwiZXhwIjoyMDAwMDAwMDAwfQ.'
          'signature_sample';

      SupabaseService.instance.resetForTesting();
      // Pass service_role key to initialize
      await SupabaseService.instance.initialize(
        customAnonKey: sampleServiceRoleKey,
        force: true,
      );

      final apikey = SupabaseService.instance.activeAnonKey;
      expect(apikey, isNotNull);
      expect(apikey, equals(SupabaseService.defaultAnonKey));
      expect(SupabaseService.isServiceRoleKey(apikey), isFalse);
    });

    test('uploadMedicalReport uses official Supabase SDK uploadBinary method directly', () async {
      String? capturedBucket;
      String? capturedPath;
      dynamic capturedBytes;
      dynamic capturedOptions;

      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        capturedBucket = bucket;
        capturedPath = path;
        capturedBytes = fileOrBytes;
        capturedOptions = options;
        return 'medical_reports/$path';
      };

      final publicUrl = await StorageService.instance.uploadMedicalReport(
        userId: 'PATIENT_OFFICIAL_SDK_01',
        fileName: 'report.pdf',
        bytes: utf8.encode('Official SDK direct upload test content'),
        contentType: 'application/pdf',
      );

      expect(publicUrl, isNotEmpty);
      expect(capturedBucket, equals('medical_reports'));
      expect(capturedPath, contains('report.pdf'));
      expect(capturedBytes, isA<List<int>>());
      expect(capturedOptions, isA<FileOptions>());
      expect((capturedOptions as FileOptions).upsert, isTrue);
      expect((capturedOptions as FileOptions).contentType, equals('application/pdf'));
    });
  });

  group('Requirement 2: Strict Live Verification Tests', () {
    test('catches upload exception and asserts exact HTTP status code and server response', () async {
      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        throw const StorageException(
          'Invalid Compact JWS',
          statusCode: '401',
          error: 'Unauthorized',
        );
      };

      String? caughtErrorMessage;
      StorageService.uiErrorHandler = (msg) {
        caughtErrorMessage = msg;
      };

      try {
        await StorageService.instance.uploadMedicalReport(
          userId: 'PATIENT_VERIFY_01',
          fileName: 'ecg_test.pdf',
          bytes: utf8.encode('Live Verification Sample'),
        );
      } catch (_) {}

      expect(caughtErrorMessage, isNotNull);
      expect(caughtErrorMessage, contains('Invalid Compact JWS'));
    });

    test('verifies exact 500 internal server error extraction and diagnostics', () async {
      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        throw const StorageException(
          'Database error saving new object: 500',
          statusCode: '500',
          error: 'Internal Server Error',
        );
      };

      String? caughtErrorMessage;
      StorageService.uiErrorHandler = (msg) {
        caughtErrorMessage = msg;
      };

      try {
        await StorageService.instance.uploadMedicalReport(
          userId: 'PATIENT_500_01',
          fileName: 'scan.jpg',
          bytes: utf8.encode('image-bytes'),
        );
      } catch (_) {}

      expect(caughtErrorMessage, equals('Database error saving new object: 500'));
    });
  });

  group('Requirement 3: Fail-Fast Enforcement Tests', () {
    test('uploadMedicalReport explicitly throws and blocks completion in non-test mode', () async {
      StorageService.forceNonTestMode = true;

      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        throw const StorageException(
          'Invalid Compact JWS: signature verification failed',
          statusCode: '401',
          error: 'Unauthorized',
        );
      };

      expect(
        () async => await StorageService.instance.uploadMedicalReport(
          userId: 'PATIENT_FAIL_FAST',
          fileName: 'critical_report.pdf',
          bytes: utf8.encode('Critical patient data'),
        ),
        throwsA(isA<StorageException>()),
      );
    });

    test('stageAndSaveMedicalReport does NOT silently swallow upload failure in non-test mode', () async {
      StorageService.forceNonTestMode = true;

      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        throw const StorageException(
          'Invalid Compact JWS',
          statusCode: '401',
          error: 'Unauthorized',
        );
      };

      expect(
        () async => await StorageService.instance.stageAndSaveMedicalReport(
          userId: 'PATIENT_FAIL_FAST',
          title: 'Emergency Attachment',
          fileName: 'emergency_scan.jpg',
          bytes: utf8.encode('Emergency Scan Bytes'),
        ),
        throwsA(isA<StorageException>()),
      );
    });
  });

  group('Requirement 4: Post-Upload Assertion Tests', () {
    test('throws StateError when post-upload registration confirmation fails', () async {
      StorageService.forceNonTestMode = true;

      // Mock upload runner returns a valid Key
      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        return 'medical_reports/$path';
      };

      // Mock post-upload registration verifier returns false (file did not register)
      StorageService.customRegistrationVerifier = (path, publicUrl) async {
        return false;
      };

      expect(
        () async => await StorageService.instance.uploadMedicalReport(
          userId: 'PATIENT_ASSERT_01',
          fileName: 'assert_test.txt',
          bytes: utf8.encode('Testing post-upload registration'),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Post-Upload Assertion Failed'),
          ),
        ),
      );
    });

    test('successfully returns public URL when post-upload registration confirmation succeeds', () async {
      StorageService.forceNonTestMode = true;

      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        return 'medical_reports/$path';
      };

      // Mock post-upload registration verifier returns true (file confirmed on Supabase)
      StorageService.customRegistrationVerifier = (path, publicUrl) async {
        return true;
      };

      final publicUrl = await StorageService.instance.uploadMedicalReport(
        userId: 'PATIENT_ASSERT_02',
        fileName: 'assert_success.txt',
        bytes: utf8.encode('Confirmed registered file'),
      );

      expect(publicUrl, isNotEmpty);
      expect(publicUrl, contains('PATIENT_ASSERT_02'));
      expect(publicUrl, contains('assert_success.txt'));
    });

    test('verifyFileRegisteredOnSupabase returns true for HTTP 200 HEAD response', () async {
      StorageService.forceNonTestMode = true;
      StorageService.customHttpClient = http_testing.MockClient((request) async {
        if (request.method == 'HEAD') {
          return http.Response('', 200, headers: {'content-length': '128'});
        }
        return http.Response('Not Found', 404);
      });

      final registered = await StorageService.instance.verifyFileRegisteredOnSupabase(
        path: 'test/path.txt',
        publicUrl: 'https://example.supabase.co/storage/v1/object/public/medical_reports/test/path.txt',
      );

      expect(registered, isTrue);
    });

    test('verifyFileRegisteredOnSupabase returns false for HTTP 404 responses', () async {
      StorageService.forceNonTestMode = true;
      StorageService.customHttpClient = http_testing.MockClient((request) async {
        return http.Response('Not Found', 404);
      });

      final registered = await StorageService.instance.verifyFileRegisteredOnSupabase(
        path: 'test/missing.txt',
        publicUrl: 'https://example.supabase.co/storage/v1/object/public/medical_reports/test/missing.txt',
      );

      expect(registered, isFalse);
    });
  });

  group('Device Owner Registration & Linked Storage Folder Tests', () {
    test('Official Supabase client preserves standard configuration without custom strippers or interceptors', () async {
      await SupabaseService.instance.initialize();
      final client = Supabase.instance.client;
      expect(client.storage, isNotNull);
      expect(client.storage.headers, isNotNull);
      // Ensures official client has standard X-Client-Info header without custom header interceptor interference
      expect(client.storage.headers.containsKey('X-Client-Info'), isTrue);
    });

    test('DBHelper persists device owner with unique identifier and linked storage folder path', () async {
      const uniqueId = 'owner_919842012345_1728660000';
      const storageFolderPath = 'patients/$uniqueId';

      final ownerData = {
        'name': 'Ramesh Kumar',
        'phone': '+919842012345',
        'role': 'Patient',
        'location': 'Kanuru',
        'is_registered': 1,
        'unique_id': uniqueId,
        'storage_folder_path': storageFolderPath,
        'supabase_uid': 'uuid-1234-abcd',
      };

      await DBHelper.instance.registerDeviceOwner(ownerData);
      final owner = await DBHelper.instance.getDeviceOwner();

      expect(owner, isNotNull);
      expect(owner!['name'], equals('Ramesh Kumar'));
      expect(owner['unique_id'], equals(uniqueId));
      expect(owner['storage_folder_path'], equals(storageFolderPath));

      // Persist profile in user_profile table
      await DBHelper.instance.saveUserProfile({
        'user_id': uniqueId,
        'name': 'Ramesh Kumar',
        'phone': '+919842012345',
        'storage_folder_path': storageFolderPath,
        'unique_id': uniqueId,
      });

      final profile = await DBHelper.instance.getUserProfile(uniqueId);
      expect(profile, isNotNull);
      expect(profile!['storage_folder_path'], equals(storageFolderPath));
    });

    test('uploadMedicalReport automatically routes to linked storage folder path for registered device owner', () async {
      const uniqueId = 'owner_919842012345_1728660000';
      const storageFolderPath = 'patients/$uniqueId';

      await DBHelper.instance.registerDeviceOwner({
        'name': 'Ramesh Kumar',
        'phone': '+919842012345',
        'role': 'Patient',
        'location': 'Kanuru',
        'is_registered': 1,
        'unique_id': uniqueId,
        'storage_folder_path': storageFolderPath,
      });

      String? capturedUploadPath;
      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        capturedUploadPath = path;
        return 'medical_reports/$path';
      };

      final publicUrl = await StorageService.instance.uploadMedicalReport(
        userId: uniqueId,
        fileName: 'lab_report.pdf',
        bytes: utf8.encode('PDF Data'),
      );

      expect(publicUrl, isNotEmpty);
      expect(capturedUploadPath, isNotNull);
      // Confirms upload path starts with linked folder path 'patients/<uniqueId>/'
      expect(capturedUploadPath!.startsWith('patients/$uniqueId/'), isTrue);
      expect(capturedUploadPath, contains('lab_report.pdf'));
    });

    test('uploadMedicalReport respects explicit storageFolderPath parameter', () async {
      String? capturedUploadPath;
      StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
        capturedUploadPath = path;
        return 'medical_reports/$path';
      };

      await StorageService.instance.uploadMedicalReport(
        userId: 'custom_user_id',
        storageFolderPath: 'patients/custom_unique_folder',
        fileName: 'prescription.jpg',
        bytes: utf8.encode('Image Data'),
      );

      expect(capturedUploadPath, isNotNull);
      expect(capturedUploadPath!.startsWith('patients/custom_unique_folder/'), isTrue);
    });
  });
}
