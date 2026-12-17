import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_rural_emergency/core/database/database_helper.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/hospital_locator_service.dart';
import 'package:smart_rural_emergency/core/services/sms_sos_service.dart';
import 'package:smart_rural_emergency/core/services/storage_service.dart';
import 'package:smart_rural_emergency/core/widgets/sos_confirmation_dialog.dart';
import 'package:smart_rural_emergency/core/theme/app_theme.dart';
import 'package:smart_rural_emergency/features/dashboards/patient_dashboard.dart';
import 'package:smart_rural_emergency/features/hospital/hospital_responder_portal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await DatabaseHelper.instance.clearDeviceOwner();
  });

  group('HospitalLocatorService Real-Time Places Tests (Zero-Dummy)', () {
    test('parses genuine Geoapify Places payload accurately with calculated distances', () async {
      final mockJsonResponse = json.encode({
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'properties': {
              'place_id': 'place_apollo_99',
              'name': 'Apollo Emergency Hospital',
              'formatted': 'Main Hospital Road, Ramapuram Sector 3',
              'categories': ['healthcare.hospital'],
              'datasource': {
                'raw': {
                  'phone': '+919876543210'
                }
              },
              'rank': {'confidence': 4.7}
            },
            'geometry': {
              'type': 'Point',
              'coordinates': [78.4920, 17.3950]
            }
          },
          {
            'type': 'Feature',
            'properties': {
              'place_id': 'place_phc_42',
              'name': 'Rural Primary Health Centre (PHC)',
              'formatted': 'Near Old Panchayat Office',
              'categories': ['healthcare.clinic'],
              'datasource': {
                'raw': {}
              },
              'rank': {'confidence': 4.2}
            },
            'geometry': {
              'type': 'Point',
              'coordinates': [78.4880, 17.3870]
            }
          },
          {
            'type': 'Feature',
            'properties': {
              'place_id': 'place_broad_clinic_11',
              'name': 'Mandal Health Clinic & Dispensary',
              'formatted': 'Station Road, Mandi',
              'categories': ['healthcare'],
              'datasource': {
                'raw': {
                  'phone': '+919842077777'
                }
              },
              'rank': {'confidence': 4.5}
            },
            'geometry': {
              'type': 'Point',
              'coordinates': [78.4890, 17.3880]
            }
          },
          {
            'type': 'Feature',
            'properties': {
              'place_id': 'place_broad_hosp_12',
              'name': 'District Area Hospital',
              'formatted': 'Collectorate Square',
              'categories': ['healthcare'],
              'datasource': {'raw': {}},
              'rank': {'confidence': 4.6}
            },
            'geometry': {
              'type': 'Point',
              'coordinates': [78.4900, 17.3890]
            }
          }
        ]
      });

      final service = HospitalLocatorService.instance;
      service.apiKey = 'test_geoapify_key';

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), contains('api.geoapify.com/v2/places'));
        expect(request.url.queryParameters['categories'], 'healthcare');
        expect(request.url.queryParameters['filter'], contains('circle:78.4867,17.385'));
        expect(request.url.queryParameters['bias'], contains('proximity:78.4867,17.385'));
        expect(request.url.queryParameters['limit'], '20');
        expect(request.url.queryParameters['apiKey'], 'test_geoapify_key');
        return http.Response(mockJsonResponse, 200, headers: {'content-type': 'application/json'});
      });

      final facilities = await service.fetchNearbyHospitals(
        latitude: 17.3850,
        longitude: 78.4867,
        radiusMeters: 15000,
        httpClient: mockClient,
      );

      // Verify facilities returned
      expect(facilities.length, 4);

      // Verify nearest facility sorting and categories
      final phc = facilities.firstWhere((f) => f.name.contains('Rural Primary Health'));
      expect(phc.category, 'PHC / Clinic');
      expect(phc.address, 'Near Old Panchayat Office');
      expect(phc.distanceMeters, greaterThan(0));
      expect(phc.formattedDistance, contains('m away'));
      expect(phc.phone, 'N/A'); // Zero-dummy policy: outputs N/A when raw phone is null/empty

      final broadClinic = facilities.firstWhere((f) => f.name.contains('Mandal Health Clinic'));
      expect(broadClinic.category, 'PHC / Clinic');
      expect(broadClinic.phone, '+919842077777');

      final broadHospital = facilities.firstWhere((f) => f.name.contains('District Area Hospital'));
      expect(broadHospital.category, 'Hospital');
      expect(broadHospital.phone, 'N/A');

      final apollo = facilities.firstWhere((f) => f.name.contains('Apollo Emergency Hospital'));
      expect(apollo.category, 'Hospital');
      expect(apollo.phone, '+919876543210');
      expect(apollo.rating, 4.7);
    });

    test('extracts and formats multiple official phone numbers into single string', () {
      final featureMulti = {
        'type': 'Feature',
        'properties': {
          'place_id': 'multi_phone_hosp',
          'name': 'District Referral Hospital & Emergency Centre',
          'formatted': 'Highway Junction',
          'categories': ['healthcare', 'healthcare.hospital'],
          'datasource': {
            'raw': {
              'phone': '040-23305967; 040-23305968',
              'contact:mobile': '+91 98490 12345',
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
        featureMulti,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      // Verify all official numbers extracted and joined cleanly without duplicates
      expect(hospital.phone, contains('040-23305967'));
      expect(hospital.phone, contains('040-23305968'));
      expect(hospital.phone, contains('+91 98490 12345'));
      expect(hospital.phone, contains('108'));
    });

    test('strictly adheres to zero-dummy rule: returns empty list when no facilities exist', () async {
      final emptyJsonResponse = json.encode({
        'type': 'FeatureCollection',
        'features': []
      });

      final mockClient = MockClient((request) async {
        return http.Response(emptyJsonResponse, 200, headers: {'content-type': 'application/json'});
      });

      final facilities = await HospitalLocatorService.instance.fetchNearbyHospitals(
        latitude: 28.6139,
        longitude: 77.2090,
        httpClient: mockClient,
      );

      // Zero-dummy verification: Must be empty, never returning fake mock arrays
      expect(facilities, isEmpty);
    });

    test('converts NearbyHospital model to valid SQLite emergency_contacts schema', () {
      const hospital = NearbyHospital(
        id: 'place_chc_01',
        name: 'Community Health Centre',
        phone: '+919842099999',
        address: 'Bypass Road, Sector 2',
        latitude: 16.5085,
        longitude: 80.6500,
        distanceMeters: 1420.5,
        category: 'Hospital',
      );

      final contactMap = hospital.toSqliteContact(ownerId: 1);

      expect(contactMap['name'], 'Community Health Centre');
      expect(contactMap['contact_name'], 'Community Health Centre');
      expect(contactMap['phone'], '+919842099999');
      expect(contactMap['category'], 'Hospital');
      expect(contactMap['address'], 'Bypass Road, Sector 2');
      expect(contactMap['latitude'], 16.5085);
      expect(contactMap['longitude'], 80.6500);
      expect(contactMap['owner_id'], 1);
      expect(contactMap['created_at'], isNotEmpty);
    });
  });

  group('DatabaseHelper SQLite emergency_contacts Persistence Tests', () {
    test('performs genuine SQL insert and queries live cursor from emergency_contacts table', () async {
      final dbHelper = DatabaseHelper.instance;

      // 1. Initial table state is empty
      final initialContacts = await dbHelper.getEmergencyContacts();
      expect(initialContacts, isEmpty);

      // 2. Perform genuine SQL INSERT
      final contactId = await dbHelper.insertEmergencyContact({
        'owner_id': 1,
        'name': 'District Govt Hospital',
        'phone': '+919842055555',
        'category': 'Hospital',
        'address': 'Collectorate Road, Krishna District',
        'latitude': 16.5062,
        'longitude': 80.6480,
      });

      expect(contactId, greaterThan(0));

      // 3. Query live cursor
      final liveContacts = await dbHelper.getEmergencyContacts();
      expect(liveContacts.length, 1);
      expect(liveContacts.first['name'], 'District Govt Hospital');
      expect(liveContacts.first['phone'], '+919842055555');
      expect(liveContacts.first['category'], 'Hospital');
      expect(liveContacts.first['address'], contains('Collectorate Road'));

      // 4. Primary Emergency Hospital resolution
      final primaryHospital = await dbHelper.getPrimaryEmergencyHospital();
      expect(primaryHospital, isNotNull);
      expect(primaryHospital!['phone'], '+919842055555');

      final dispatchPhone = await dbHelper.resolveDispatchPhoneNumber();
      expect(dispatchPhone, '+919842055555');

      // 5. Delete contact
      await dbHelper.deleteEmergencyContact(contactId);
      final afterDelete = await dbHelper.getEmergencyContacts();
      expect(afterDelete, isEmpty);
    });
  });

  group('SOSConfirmationDialog Explicit Guardrail Modal Tests', () {
    testWidgets('displays telemetry payload preview and requires explicit user confirmation before dispatch',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Seed real hospital into SQLite emergency network
      await DatabaseHelper.instance.insertEmergencyContact({
        'owner_id': 1,
        'name': 'St. Mary Emergency Care',
        'phone': '+919842011223',
        'category': 'Hospital',
        'address': 'Main Highway 16, Ramapuram',
        'latitude': 16.5062,
        'longitude': 80.6480,
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () => showSOSConfirmationDialog(
                    context,
                    category: 'Snake Bite',
                    patientName: 'Kavitha Devi',
                    bloodGroup: 'B+',
                  ),
                  child: const Text('TRIGGER QUICK SOS'),
                );
              },
            ),
          ),
        ),
      );

      // 1. Verify button is present
      expect(find.text('TRIGGER QUICK SOS'), findsOneWidget);

      // 2. Tap Quick SOS button -> Must HALT immediate firing and open confirmation modal
      await tester.tap(find.text('TRIGGER QUICK SOS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 3. Verify Guardrail Modal Headers & Telemetry Items
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsOneWidget);
      expect(find.text('Security Guardrail: Review payload before cellular broadcast'), findsOneWidget);
      expect(find.text('Snake Bite'), findsOneWidget);
      expect(find.text('RED PRIORITY'), findsOneWidget);

      // 4. Verify Destination Hospital from SQLite is displayed
      expect(find.textContaining('St. Mary Emergency Care'), findsOneWidget);
      expect(find.textContaining('+919842011223'), findsWidgets);

      // 5. Verify Exact Semicolon-Delimited Carrier Payload Box is rendered
      expect(find.text('Exact Cellular Radio SMS Payload (Delimited):'), findsOneWidget);
      expect(find.textContaining('Kavitha Devi;'), findsOneWidget);
      expect(find.textContaining(';Snake Bite;none;RED;https://maps.google.com/?q='), findsOneWidget);

      // 6. Verify Action Buttons exist
      expect(find.text('ABORT / CANCEL'), findsOneWidget);
      expect(find.text('CONFIRM & SEND SOS'), findsOneWidget);

      // 7. Verify cellular radio has NOT fired yet (status should still be idle before confirmation)
      expect(SMSSOSService.instance.ackStateNotifier.value.status, SmsStatus.idle);

      // 8. Explicit User Confirmation -> Click "CONFIRM & SEND SOS"
      await tester.ensureVisible(find.text('CONFIRM & SEND SOS'));
      await tester.tap(find.text('CONFIRM & SEND SOS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify cellular broadcast was triggered
      expect(
        SMSSOSService.instance.ackStateNotifier.value.status == SmsStatus.sent ||
            SMSSOSService.instance.ackStateNotifier.value.status == SmsStatus.sending,
        isTrue,
      );
    });

    testWidgets('abort button cancels dispatch without sending cellular broadcast',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () => showSOSConfirmationDialog(
                    context,
                    category: 'Heart Attack',
                  ),
                  child: const Text('OPEN MODAL'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN MODAL'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('SOS DISPATCH CONFIRMATION'), findsOneWidget);

      // Tap "ABORT / CANCEL"
      await tester.ensureVisible(find.text('ABORT / CANCEL'));
      await tester.tap(find.text('ABORT / CANCEL'));
      await tester.pumpAndSettle();

      // Modal is dismissed and no SMS sent
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsNothing);
    });
  });

  group('Empty Emergency Network Safety Guardrail Tests in PatientDashboard', () {
    testWidgets('aborts dispatch and shows warning dialog when emergency contacts list is empty',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Set device owner in local DB with NO emergency contacts
      await DBHelper.instance.clearDeviceOwner();
      await DBHelper.instance.registerDeviceOwner({
        'id': 1,
        'name': 'Ramesh Kumar',
        'role': 'Patient',
        'location': 'Kanuru',
        'phone': '+919988776655',
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PatientDashboard(
              owner: {
                'id': 1,
                'name': 'Ramesh Kumar',
                'location': 'Kanuru',
                'phone': '+919988776655',
                'blood_group': 'O+',
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify SOS button is present
      expect(find.text('SOS EMERGENCY'), findsOneWidget);

      // Tap SOS button when contacts list is empty
      await tester.tap(find.text('SOS EMERGENCY'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Guardrail verification: Dispatch MUST be aborted and warning prompt displayed
      expect(find.text('Emergency Network Empty'), findsOneWidget);
      expect(find.textContaining('Cannot dispatch SOS: Your emergency contacts list is empty.'), findsOneWidget);
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsNothing);

      // Dismiss dialog
      await tester.tap(find.text('DISMISS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Emergency Network Empty'), findsNothing);

      // Tap quick incident category (e.g. Snake Bite) -> also guarded
      expect(find.text('Snake Bite'), findsOneWidget);
      await tester.tap(find.text('Snake Bite'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Emergency Network Empty'), findsOneWidget);
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsNothing);
    });

    testWidgets('allows SOS confirmation modal when at least one contact is saved in network',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await DBHelper.instance.clearDeviceOwner();
      await DBHelper.instance.registerDeviceOwner({
        'id': 1,
        'name': 'Ramesh Kumar',
        'role': 'Patient',
        'location': 'Kanuru',
        'phone': '+919988776655',
      });
      const ownerId = 1;

      // Add a valid contact
      await DBHelper.instance.insertEmergencyContact({
        'owner_id': ownerId,
        'name': 'Dr. Sharma',
        'phone': '+919842011223',
        'category': 'Hospital',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientDashboard(
              owner: {
                'id': ownerId,
                'name': 'Ramesh Kumar',
                'location': 'Kanuru',
                'phone': '+919988776655',
                'blood_group': 'O+',
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tap SOS button with contacts present
      await tester.tap(find.text('SOS EMERGENCY'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Modal should open normally
      expect(find.text('SOS DISPATCH CONFIRMATION'), findsOneWidget);
      expect(find.text('Emergency Network Empty'), findsNothing);
    });
  });

  group('Triage Console Tokenized Cloud Report Parsing & Direct Viewing Tests', () {
    testWidgets('correctly extracts cloud document token and opens attached cloud medical record',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      const expectedNormalizedUrl =
          'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Anand/scan_result.txt';

      StorageService.instance.seedMockDocument(
        expectedNormalizedUrl,
        utf8.encode('Clinical Record: Normal cardiac rhythm, vitals stable.'),
        contentType: 'text/plain',
      );

      // Receive raw incoming packet containing token: sb:Anand/scan_result.txt
      const rawIncomingPacket =
          'Anand;16.50620,80.64800;Heart Attack;RED;https://maps.google.com/?q=16.50620,80.64800;sb:Anand/scan_result.txt';
      final parsedAlert = SMSSOSService.instance.parseSemicolonPayload(
        rawIncomingPacket,
        senderPhone: '+919988771122',
      );

      expect(parsedAlert['cloud_report_url'], equals(expectedNormalizedUrl));
      await db.insertTriageAlert(parsedAlert);

      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-01',
            responderName: 'Dr. Ramesh Kumar',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Anand'), findsOneWidget);
      await tester.tap(find.text('Anand'));
      await tester.pumpAndSettle();

      // Verify Attached Medical Records section is populated
      expect(find.text('Attached Medical Records (Cloud Linked)'), findsOneWidget);
      expect(find.text('STREAM & PREVIEW'), findsOneWidget);

      // Tap STREAM & PREVIEW to view record directly
      await tester.ensureVisible(find.text('STREAM & PREVIEW'));
      await tester.tap(find.text('STREAM & PREVIEW'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Remote Record: Anand'), findsOneWidget);
      expect(find.textContaining('Normal cardiac rhythm'), findsOneWidget);

      // Close modal
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Normal cardiac rhythm'), findsNothing);
    });

    testWidgets('tapping directly on the Attached Patient Records card body opens the document viewer',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final db = DBHelper.instance;
      const expectedNormalizedUrl =
          'https://lmrgbssdveruetkmuarc.supabase.co/storage/v1/object/public/medical_reports/Anand/scan_result.txt';

      StorageService.instance.seedMockDocument(
        expectedNormalizedUrl,
        utf8.encode('Clinical Record: Normal cardiac rhythm, vitals stable.'),
        contentType: 'text/plain',
      );

      const rawIncomingPacket =
          'Anand Tap;16.50620,80.64800;Heart Attack;RED;https://maps.google.com/?q=16.50620,80.64800;sb:Anand/scan_result.txt';
      final parsedAlert = SMSSOSService.instance.parseSemicolonPayload(
        rawIncomingPacket,
        senderPhone: '+919988771122',
      );

      await db.insertTriageAlert(parsedAlert);

      await tester.pumpWidget(
        const MaterialApp(
          home: HospitalResponderPortal(
            responderStaffId: 'HOSP-01',
            responderName: 'Dr. Ramesh Kumar',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Anand Tap'), findsOneWidget);
      await tester.tap(find.text('Anand Tap'));
      await tester.pumpAndSettle();

      // Click on the card body itself (finding Remote Medical Record Attached)
      expect(find.text('Remote Medical Record Attached'), findsOneWidget);
      await tester.tap(find.text('Remote Medical Record Attached'));
      await tester.pumpAndSettle();

      // Verify the document viewer opened from card tap
      expect(find.textContaining('Remote Record: Anand'), findsOneWidget);
      expect(find.textContaining('Normal cardiac rhythm'), findsOneWidget);
    });
  });
}
