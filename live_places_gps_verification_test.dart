import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_rural_emergency/core/services/hospital_locator_service.dart';
import 'package:smart_rural_emergency/core/services/gps_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Live GPS & Geoapify Places Integration Verification', () {
    test('verifies live GPS coordinates are injected into Geoapify query parameters', () async {
      const testLat = 16.5062;
      const testLng = 80.6480;
      final previousKey = HospitalLocatorService.instance.apiKey;
      HospitalLocatorService.instance.apiKey = 'test_geoapify_key';

      String? capturedUrl;

      // Test URL construction and coordinate propagation
      final facilities = await HospitalLocatorService.instance.fetchNearbyHospitals(
        latitude: testLat,
        longitude: testLng,
        radiusMeters: 15000,
        httpClient: _MockLiveHttp((request) async {
          capturedUrl = request.url.toString();
          return http.Response(
            json.encode({
              'type': 'FeatureCollection',
              'features': [
                {
                  'type': 'Feature',
                  'properties': {
                    'place_id': 'real_phc_101',
                    'name': 'Ramapuram Community Health Centre',
                    'formatted': 'Main Road, Ramapuram',
                    'categories': ['healthcare', 'healthcare.clinic_or_praxis'],
                    'lat': 16.5085,
                    'lon': 80.6500,
                    'datasource': {
                      'raw': {'phone': '+918662456789'}
                    }
                  },
                  'geometry': {
                    'type': 'Point',
                    'coordinates': [80.6500, 16.5085]
                  }
                }
              ]
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      // Verify that exact GPS coordinates were injected into Geoapify query
      expect(capturedUrl, isNotNull);
      expect(capturedUrl, contains('categories=healthcare'));
      expect(capturedUrl, contains('filter=circle:80.648,16.5062,15000'));
      expect(capturedUrl, contains('bias=proximity:80.648,16.5062'));
      expect(capturedUrl, contains('limit=20'));
      expect(capturedUrl, contains('apiKey=test_geoapify_key'));
      HospitalLocatorService.instance.apiKey = previousKey;

      // Verify facilities returned and parsed
      expect(facilities.length, 1);
      final f = facilities.first;
      expect(f.name, 'Ramapuram Community Health Centre');
      expect(f.category, 'PHC / Clinic');
      expect(f.latitude, 16.5085);
      expect(f.longitude, 80.6500);
      expect(f.distanceMeters, greaterThan(0));
    });

    test('verifies live end-to-end Geoapify Places HTTP network query with real API key', () async {
      HttpOverrides.global = null; // Enable live outbound HTTP in Flutter test
      final realClient = http.Client();
      try {
        final facilities = await HospitalLocatorService.instance.fetchNearbyHospitals(
          latitude: 17.3850,
          longitude: 78.4867,
          radiusMeters: 10000,
          httpClient: realClient,
        );

        // Real live network check: Verify real-world medical facilities are returned
        expect(facilities, isNotEmpty);
        expect(facilities.length, greaterThanOrEqualTo(1));
        print('✅ [Live GPS Places Check] Successfully queried ${facilities.length} real medical facilities:');
        for (var i = 0; i < facilities.length.clamp(0, 3); i++) {
          final h = facilities[i];
          print('   ${i + 1}. [${h.category}] ${h.name} (${h.formattedDistance}) - Phone: ${h.phone}');
        }
      } finally {
        realClient.close();
      }
    }, skip: HospitalLocatorService.defaultApiKey.isEmpty && const String.fromEnvironment('GEOAPIFY_API_KEY').isEmpty
        ? 'Requires --dart-define=GEOAPIFY_API_KEY=... for live network call'
        : false);

    test('verifies GPSService offline landmark calculation from GPS coordinates', () {
      final landmark = GPSService.instance.getOfflineNearestLandmark(16.5062, 80.6480);
      expect(landmark, contains('Govt Primary School, Ramapuram'));
      expect(landmark, contains('0m away'));
    });
  });
}

class _MockLiveHttp extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest request) _handler;
  _MockLiveHttp(this._handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _handler(request);
    return http.StreamedResponse(
      Stream.fromIterable([response.bodyBytes]),
      response.statusCode,
      headers: response.headers,
    );
  }
}
