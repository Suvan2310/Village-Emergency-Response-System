import 'dart:convert';
import 'package:http/http.dart' as http;
import '../services/supabase_service.dart';
import 'db_helper.dart';

class SyncManager {
  static final SyncManager instance = SyncManager._internal();
  SyncManager._internal();

  // Target Backend API URL (can be customized by local settings)
  String apiBaseUrl = 'http://10.0.2.2:5000/api'; // Android Emulator local gateway

  bool _isSyncing = false;

  Future<void> syncOfflineData() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final db = DBHelper.instance;
      final unsynced = await db.getUnsyncedEmergencies();

      if (unsynced.isEmpty) {
        _isSyncing = false;
        return;
      }

      for (var item in unsynced) {
        final success = await _uploadSOS(item);
        if (success) {
          await db.markEmergencySynced(item['id']);
          print('Successfully synced emergency: ${item['id']}');
        }
      }
    } catch (e) {
      print('Sync failed with error: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<bool> _uploadSOS(Map<String, dynamic> item) async {
    bool supSuccess = false;
    try {
      if (SupabaseService.instance.isInitialized) {
        print("Supabase: Syncing case ${item['id']} to Supabase...");
        supSuccess = await SupabaseService.instance.logEmergencyTelemetry({
          'id': item['id'],
          'patientId': item['patientId'],
          'patientName': item['patientName'],
          'type': item['type'],
          'severity': item['severity'],
          'latitude': item['latitude'],
          'longitude': item['longitude'],
          'village': item['village'],
          'timestamp': item['timestamp'],
          'notes': item['notes'] ?? '',
          'source': 'offline_sync'
        });
      }
    } catch (e) {
      print('Supabase sync exception: $e');
    }

    try {
      final response = await http.post(
        Uri.parse('$apiBaseUrl/emergency/sos'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'id': item['id'],
          'patientId': item['patientId'],
          'patientName': item['patientName'],
          'type': item['type'],
          'severity': item['severity'],
          'latitude': item['latitude'],
          'longitude': item['longitude'],
          'village': item['village'],
          'timestamp': item['timestamp'],
          'notes': item['notes'] ?? '',
          'source': 'offline_sync'
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
    } catch (e) {
      print('Error uploading case to REST API backend: $e');
    }

    return supSuccess;
  }
}
