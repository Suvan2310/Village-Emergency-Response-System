import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../database/db_helper.dart';
import 'gps_service.dart';
import 'sms_sos_manager.dart';
import 'sms_sos_service.dart';
import 'storage_service.dart';

class SosDispatchResult {
  final bool success;
  final int totalContacts;
  final int dispatchedCount;
  final String formattedSms;
  final String ownerName;
  final String location;
  final double latitude;
  final double longitude;

  SosDispatchResult({
    required this.success,
    required this.totalContacts,
    required this.dispatchedCount,
    required this.formattedSms,
    required this.ownerName,
    required this.location,
    required this.latitude,
    required this.longitude,
  });
}

class SosService {
  static final SosService instance = SosService._internal();
  SosService._internal();

  /// Formats raw semicolon-delimited emergency packet strictly:
  /// $userId;$lat,$lng;$emergencyType;$priority;https://maps.google.com/?q=$lat,$lng;$cloudReportUrl
  String formatEmergencySms({
    required String ownerName,
    required String emergencyType,
    required double latitude,
    required double longitude,
    String priority = 'RED',
    String? location,
    String? cloudReportUrl,
    String? fallbackToken,
    String? localCachePath,
  }) {
    final String lat = latitude.toStringAsFixed(5);
    final String lng = longitude.toStringAsFixed(5);
    final String userId = ownerName.replaceAll(';', ' ').trim().isEmpty
        ? 'Patient'
        : ownerName.replaceAll(';', ' ').trim();
    final String cleanEmergencyType = emergencyType.replaceAll(';', ' ').trim();
    final String cleanPriority = priority.replaceAll(';', ' ').trim().toUpperCase();
    final String mapUrl = SMSSOSService.formatMapUrl(latitude, longitude);

    final effectiveFallback = (fallbackToken != null && fallbackToken.trim().isNotEmpty)
        ? fallbackToken.trim()
        : ((localCachePath != null && localCachePath.trim().isNotEmpty)
            ? (localCachePath.trim().startsWith('local:') ? localCachePath.trim() : 'local:${localCachePath.trim()}')
            : null);

    if (cloudReportUrl != null && cloudReportUrl.trim().isNotEmpty && cloudReportUrl.toUpperCase() != 'NONE') {
      final cleanUrl = cloudReportUrl.replaceAll(';', '').trim();
      if (cleanUrl.startsWith('local:') || cleanUrl.startsWith('cache:')) {
        return '$userId;$lat,$lng;$cleanEmergencyType;$cleanPriority;$mapUrl;$cleanUrl';
      } else if (StorageService.isMalformedUrl(cleanUrl)) {
        final fallback = effectiveFallback ?? SMSSOSService.deriveLocalFallbackToken(cleanUrl);
        if (fallback != null && fallback.isNotEmpty) {
          return '$userId;$lat,$lng;$cleanEmergencyType;$cleanPriority;$mapUrl;$fallback';
        }
      } else {
        return '$userId;$lat,$lng;$cleanEmergencyType;$cleanPriority;$mapUrl;$cleanUrl';
      }
    } else if (effectiveFallback != null) {
      return '$userId;$lat,$lng;$cleanEmergencyType;$cleanPriority;$mapUrl;$effectiveFallback';
    }

    return '$userId;$lat,$lng;$cleanEmergencyType;$cleanPriority;$mapUrl';
  }

  /// Executes dynamic emergency SOS SMS dispatch:
  /// 1. Fetch the device_owner details (Name, Location, Phone)
  /// 2. Fetch GPS coordinates using gps_service.dart
  /// 3. Fetch all numbers from saved_contacts
  /// 4. Format raw semicolon-delimited SMS: $userId;$lat,$lng;$emergencyType;$priority;https://maps.google.com/?q=$lat,$lng
  /// 5. Loop through saved_contacts and execute SmsSosManager.sendSosSms(phone, smsBody) for every number
  /// 6. Show a SnackBar confirming how many messages were successfully dispatched
  Future<SosDispatchResult> dispatchEmergencySOS({
    required String emergencyType,
    BuildContext? context,
  }) async {
    print("SosService: Initiating dynamic emergency SOS for '$emergencyType'...");

    // 1. Fetch the device_owner details (Name, Location, Phone)
    final owner = await DBHelper.instance.getDeviceOwner();
    final String ownerName = owner?['name']?.toString().trim().isNotEmpty == true
        ? owner!['name'].toString().trim()
        : 'Resident';
    final String ownerLocation = owner?['location']?.toString().trim().isNotEmpty == true
        ? owner!['location'].toString().trim()
        : 'Kanuru';
    final int ownerId = owner?['id'] is int
        ? owner!['id'] as int
        : (int.tryParse(owner?['id']?.toString() ?? '1') ?? 1);

    // 2. Fetch GPS coordinates using gps_service.dart
    final Position? pos = await GPSService.instance.getCurrentLocation();
    final double latitude = pos?.latitude ?? 16.5062;
    final double longitude = pos?.longitude ?? 80.6480;
    final String latStr = latitude.toStringAsFixed(5);
    final String lngStr = longitude.toStringAsFixed(5);

    // Compute standardized priority
    final String priority = (emergencyType.toLowerCase().contains('snake') ||
            emergencyType.toLowerCase().contains('heart') ||
            emergencyType.toLowerCase().contains('stroke') ||
            emergencyType.toLowerCase().contains('accident') ||
            emergencyType.toLowerCase().contains('unconscious'))
        ? 'RED'
        : ((emergencyType.toLowerCase().contains('pregnancy') ||
                emergencyType.toLowerCase().contains('breath') ||
                emergencyType.toLowerCase().contains('bleed') ||
                emergencyType.toLowerCase().contains('burn'))
            ? 'ORANGE'
            : 'YELLOW');

    // 3. Fetch all numbers from saved_contacts for the registered owner
    final List<Map<String, dynamic>> savedContacts =
        await DBHelper.instance.getContactsForOwner(ownerId);

    // 4. Resolve latest patient cloud medical report attachment URL
    final String? cloudReportUrl = await StorageService.instance.getLatestPatientReportUrl(ownerName);

    // 5. Format the exact raw semicolon-delimited SMS payload:
    // Format: $userId;$lat,$lng;$emergencyType;$priority;https://maps.google.com/?q=$lat,$lng;$cloudReportUrl
    final String smsBody = formatEmergencySms(
      ownerName: ownerName,
      location: ownerLocation,
      emergencyType: emergencyType,
      latitude: latitude,
      longitude: longitude,
      priority: priority,
      cloudReportUrl: cloudReportUrl,
    );

    print("SosService: Formatted semicolon SOS packet (length=${smsBody.length}): \"$smsBody\"");

    // Record emergency log locally into SQLite
    try {
      final id = 'sos_${DateTime.now().millisecondsSinceEpoch}';
      await DBHelper.instance.saveEmergency({
        'id': id,
        'patientId': '$ownerId',
        'patientName': ownerName,
        'type': emergencyType,
        'severity': priority,
        'latitude': latitude,
        'longitude': longitude,
        'village': ownerLocation,
        'timestamp': DateTime.now().toLocal().toString().substring(0, 19),
        'smsSent': savedContacts.isNotEmpty ? 1 : 0,
        'apiSynced': 0,
        'notes': smsBody,
      });
    } catch (e) {
      print("SosService: Error saving emergency history to local DB: $e");
    }

    // If no saved contacts exist, alert user
    if (savedContacts.isEmpty) {
      print("SosService: No saved contacts found for owner ID: $ownerId");

      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No emergency contacts configured! Please add contacts in Manage Network. [e/suvan23 | Group 48]',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.orange[900],
            duration: const Duration(seconds: 4),
          ),
        );
      }

      return SosDispatchResult(
        success: false,
        totalContacts: 0,
        dispatchedCount: 0,
        formattedSms: smsBody,
        ownerName: ownerName,
        location: ownerLocation,
        latitude: latitude,
        longitude: longitude,
      );
    }

    // 5. Loop through the saved_contacts list and execute SmsSosManager.sendSosSms(phone, smsBody)
    int dispatchedCount = 0;
    for (final contact in savedContacts) {
      final String phone = contact['contact_phone']?.toString().trim() ?? '';
      if (phone.isNotEmpty) {
        final bool sent = await SmsSosManager.sendSosSms(phone, smsBody);
        if (sent) {
          dispatchedCount++;
        }
      }
    }

    // 6. Show a SnackBar confirming how many messages were successfully dispatched
    if (context != null && context.mounted) {
      final bool allSent = dispatchedCount == savedContacts.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          backgroundColor: dispatchedCount > 0 ? const Color(0xFFD32F2F) : Colors.orange[800],
          duration: const Duration(seconds: 4),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    allSent ? Icons.check_circle : Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'SOS Broadcasted: $dispatchedCount/${savedContacts.length} Sent',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Incident: $emergencyType • Location: $ownerLocation ($latStr, $lngStr)',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              const SizedBox(height: 2),
              const Text(
                'Affiliation: Group 48 • Tag: e/suvan23',
                style: TextStyle(fontSize: 10, color: Colors.white60, fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
      );
    }

    return SosDispatchResult(
      success: dispatchedCount > 0,
      totalContacts: savedContacts.length,
      dispatchedCount: dispatchedCount,
      formattedSms: smsBody,
      ownerName: ownerName,
      location: ownerLocation,
      latitude: latitude,
      longitude: longitude,
    );
  }
}
