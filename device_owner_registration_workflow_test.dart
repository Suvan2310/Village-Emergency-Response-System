import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/core/theme/app_theme.dart';
import 'package:smart_rural_emergency/features/auth/registration_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('com.smart_rural.emergency/sms');
  const MethodChannel sqfliteChannel = MethodChannel('com.tekartik.sqflite');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DBHelper.instance.clearDeviceOwner();
    await DBHelper.instance.clearTriageQueue();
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
    try {
      Supabase.instance.client.auth.stopAutoRefresh();
    } catch (_) {}
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(sqfliteChannel, null);
  });

  testWidgets('Device Owner Registration workflow initializes auth, persists profile, links storage folder path', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const RegistrationScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify registration screen fields are present
    expect(find.byType(TextFormField), findsWidgets);
    expect(find.text('COMPLETE REGISTRATION'), findsOneWidget);

    // Enter Full Name and Phone Number
    final textFields = find.byType(TextFormField);
    // 1st field: Full Name
    await tester.enterText(textFields.at(0), 'Suresh Goud');
    // 2nd field: Phone Number
    await tester.enterText(textFields.at(1), '9848012345');
    await tester.pumpAndSettle();

    // Tap COMPLETE REGISTRATION
    final registerButton = find.text('COMPLETE REGISTRATION');
    await tester.ensureVisible(registerButton);
    await tester.pumpAndSettle();
    await tester.tap(registerButton);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Verify device owner is persisted locally with unique_id and storage_folder_path
    final owner = await DBHelper.instance.getDeviceOwner();
    expect(owner, isNotNull);
    expect(owner!['name'], equals('Suresh Goud'));
    expect(owner['phone'], equals('+919848012345'));
    expect(owner['unique_id'], isNotNull);
    final String uniqueId = owner['unique_id'];
    expect(uniqueId.isNotEmpty, isTrue);

    // 2. Verify storage folder path is properly linked to unique identifier
    final String expectedFolder = 'patients/$uniqueId';
    expect(owner['storage_folder_path'], equals(expectedFolder));

    // 3. Verify user profile was persisted locally with storage folder path
    final profile = await DBHelper.instance.getUserProfile(uniqueId);
    expect(profile, isNotNull);
    expect(profile!['name'], equals('Suresh Goud'));
    expect(profile['storage_folder_path'], equals(expectedFolder));

    // 4. Verify SharedPreferences has persisted the device owner's profile and storage folder path
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('device_owner_unique_id'), equals(uniqueId));
    expect(prefs.getString('device_owner_storage_folder_path'), equals(expectedFolder));
    expect(prefs.getString('device_owner_name'), equals('Suresh Goud'));
    expect(prefs.getString('device_owner_phone'), equals('+919848012345'));

    // 5. Verify subsequent medical report upload uses the linked storage folder path
    String? uploadedPath;
    StorageService.customUploadRunner = (bucket, path, fileOrBytes, options) async {
      uploadedPath = path;
      return 'medical_reports/$path';
    };

    final publicUrl = await StorageService.instance.uploadMedicalReport(
      userId: uniqueId,
      fileName: 'blood_test_results.pdf',
      bytes: [1, 2, 3, 4],
    );

    expect(publicUrl, isNotEmpty);
    expect(uploadedPath, isNotNull);
    expect(uploadedPath!.startsWith('patients/$uniqueId/'), isTrue);
    expect(uploadedPath, contains('blood_test_results.pdf'));
  });
}
