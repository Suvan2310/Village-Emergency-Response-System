import 'package:geolocator/geolocator.dart';

class GPSService {
  static final GPSService instance = GPSService._internal();
  GPSService._internal();

  double? _cachedLatitude;
  double? _cachedLongitude;

  double? get cachedLatitude => _cachedLatitude;
  double? get cachedLongitude => _cachedLongitude;

  Future<Position?> getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return null;
      }

      // Quick check to avoid long blocking in emergencies
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 5),
      );
      
      _cachedLatitude = position.latitude;
      _cachedLongitude = position.longitude;
      
      return position;
    } catch (e) {
      print('Error getting GPS location: $e');
      // Return last known location as fallback
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        _cachedLatitude = lastKnown.latitude;
        _cachedLongitude = lastKnown.longitude;
      }
      return lastKnown;
    }
  }

  // Local lookup for landmarks when offline based on nearest distance
  String getOfflineNearestLandmark(double lat, double lon) {
    // List of common seed landmarks in rural pilot villages
    final List<Map<String, dynamic>> landmarks = [
      {'name': 'Govt Primary School, Ramapuram', 'lat': 16.5062, 'lon': 80.6480},
      {'name': 'Panchayat Office, Ramapuram', 'lat': 16.5075, 'lon': 80.6492},
      {'name': 'Water Tank, Ramapuram', 'lat': 16.5090, 'lon': 80.6455},
      {'name': 'Hanuman Temple Crossroads, Ramapuram', 'lat': 16.5050, 'lon': 80.6465},
      {'name': 'Primary Health Centre, Ramapuram', 'lat': 16.5085, 'lon': 80.6500},
    ];

    double minDistance = double.infinity;
    String closest = 'Ramapuram Village Center';

    for (var lm in landmarks) {
      final dist = Geolocator.distanceBetween(lat, lon, lm['lat'] as double, lm['lon'] as double);
      if (dist < minDistance) {
        minDistance = dist;
        closest = '${lm['name']} (${dist.round()}m away)';
      }
    }

    return closest;
  }
}
