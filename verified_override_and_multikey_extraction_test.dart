import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/services/hospital_locator_service.dart';

void main() {
  setUp(() {
    NearbyHospital.resetVerifiedPhoneOverrides();
  });

  tearDown(() {
    NearbyHospital.resetVerifiedPhoneOverrides();
  });

  group('Verified Regional Override Map Tests', () {
    test('exact facility name match in _verifiedPhoneOverrides prioritizes verified government number', () {
      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'phc_exact_01',
          'name': 'Primary Health Centre',
          'categories': ['healthcare.clinic'],
          'datasource': {
            'raw': {}
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      // Verified number for Primary Health Centre
      expect(hospital.phone, equals('104, 0866-2410978'));
    });

    test('keyword match in _verifiedPhoneOverrides prioritizes verified number', () {
      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'hub_keyword_02',
          'name': 'Krishna Regional Health Hub',
          'categories': ['healthcare.hospital'],
          'datasource': {
            'raw': {}
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      // Verified number for Regional Health Hub
      expect(hospital.phone, equals('104, 108'));
    });

    test('custom dynamic override added via setVerifiedPhoneOverride is prioritized', () {
      HospitalLocatorService.setVerifiedPhoneOverride('Kankipadu Mandal Clinic', '+91 866 2419999');

      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'custom_clinic_03',
          'name': 'Kankipadu Mandal Clinic',
          'categories': ['healthcare.clinic'],
          'datasource': {
            'raw': {
              'phone': '040-000000'
            }
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, equals('+91 866 2419999'));
    });

    test('fromMap applies verified regional override', () {
      final hospital = NearbyHospital.fromMap({
        'name': 'District Health Hub',
      });

      expect(hospital.phone, equals('0866-2571234, 108'));
    });

    test('fromGooglePlaces applies verified regional override', () {
      final hospital = NearbyHospital.fromGooglePlaces(
        {
          'name': 'Government General Hospital',
          'formatted_address': 'Hospital Road',
        },
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, equals('0866-2573456, 108'));
    });
  });

  group('Comprehensive Multi-Key Property Extraction Tests', () {
    test('extracts from properties["phone"], properties["contact:phone"], properties["mobile"], properties["emergency:phone"]', () {
      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'multi_prop_01',
          'name': 'City Trauma Hospital',
          'phone': '040-23301111',
          'contact:phone': '+91 98490 22222',
          'mobile': '+91 98490 33333',
          'emergency:phone': '108',
          'categories': ['healthcare.hospital'],
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, contains('040-23301111'));
      expect(hospital.phone, contains('+91 98490 22222'));
      expect(hospital.phone, contains('+91 98490 33333'));
      expect(hospital.phone, contains('108'));
    });

    test('extracts from nested contact object with toll_free and emergency numbers', () {
      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'nested_contact_02',
          'name': 'Medicare Specialty Center',
          'contact': {
            'phone': '040-27771234',
            'mobile': '+91 99001 88888',
            'emergency:phone': '112',
            'toll_free': '1800-425-1111',
          },
          'categories': ['healthcare.hospital'],
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, contains('040-27771234'));
      expect(hospital.phone, contains('+91 99001 88888'));
      expect(hospital.phone, contains('112'));
      expect(hospital.phone, contains('1800-425-1111'));
    });

    test('deduplicates equivalent phone numbers across raw tags and contact objects', () {
      final feature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'dedup_03',
          'name': 'Sanjeevani Clinic',
          'phone': '+91 98420 11111',
          'contact': {
            'phone': '+919842011111', // same digits
          },
          'datasource': {
            'raw': {
              'phone': '040-99887766; 040-99887766', // duplicate in same string
            }
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        feature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      // Only one instance of the mobile number
      final mobileMatches = RegExp(r'98420\s*11111').allMatches(hospital.phone);
      expect(mobileMatches.length, equals(1));

      // Only one instance of landline
      final landlineMatches = RegExp(r'040-99887766').allMatches(hospital.phone);
      expect(landlineMatches.length, equals(1));
    });

    test('strictly falls back to N/A when no valid numbers are found, upholding zero-dummy policy', () {
      final emptyFeature = {
        'type': 'Feature',
        'properties': {
          'place_id': 'empty_04',
          'name': 'Unknown Rural Outpost',
          'phone': 'N/A',
          'contact': {
            'phone': 'NULL',
            'mobile': 'None',
          },
          'datasource': {
            'raw': {
              'phone': ' - ',
            }
          }
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [78.4867, 17.3850]
        }
      };

      final hospital = NearbyHospital.fromGeoapify(
        emptyFeature,
        userLat: 17.3850,
        userLng: 78.4867,
      );

      expect(hospital.phone, equals('N/A'));
    });
  });
}
