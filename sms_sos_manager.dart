import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' as io;
import 'package:firebase_auth/firebase_auth.dart';
import '../database/db_helper.dart';
import 'sms_sos_service.dart';

class SmsSosManager {
  static final SmsSosManager instance = SmsSosManager._internal();
  SmsSosManager._internal();

  static const MethodChannel _smsChannel = MethodChannel('com.smart_rural.emergency/sms');
  static const int maxGsmSmsLength = 160;

  // Hardcoded emergency services fallback numbers if no custom contacts are configured
  final List<String> primaryEmergencyNumbers = ['+919999988888', '+918888877777'];

  bool get _isAndroid => !kIsWeb && io.Platform.isAndroid;

  /// Direct static helper to dispatch SMS payload to a specific number
  static Future<bool> sendSosSms(String phone, String smsBody) async {
    return await instance.sendSmsToNumber(phone, smsBody);
  }

  /// Checks if SMS permission is granted on the Android platform.
  Future<bool> checkSmsPermission() async {
    if (!_isAndroid) return true; // Mock true on other platforms / simulator
    try {
      final bool hasPermission = await _smsChannel.invokeMethod('checkSmsPermission');
      return hasPermission;
    } catch (e) {
      print("SmsSosManager: Error checking SMS permission: $e");
      return false;
    }
  }

  /// Triggers a native SMS permission dialog at runtime.
  Future<bool> requestSmsPermission() async {
    if (!_isAndroid) return true;
    try {
      final bool granted = await _smsChannel.invokeMethod('requestSmsPermission');
      return granted;
    } catch (e) {
      print("SmsSosManager: Error requesting SMS permission: $e");
      return false;
    }
  }

  /// Sends custom SMS directly using Android native background SmsManager
  /// Returns true if successfully delivered to carrier radio
  Future<bool> sendSmsToNumber(String phone, String message) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) return false;

    print("SmsSosManager: Transmitting direct cellular packet (${message.length} chars) to: $cleanPhone");

    if (!_isAndroid) {
      print("SmsSosManager: Non-Android device or Web platform. Simulating direct cellular dispatch success.");
      return true;
    }

    try {
      final bool result = await _smsChannel.invokeMethod('sendSMS', {
        'phone': cleanPhone,
        'message': message,
      });
      return result;
    } catch (e) {
      print("SmsSosManager: Failed programmatic carrier transmission to $cleanPhone: $e");
      return false;
    }
  }

  /// Compiles the exact emergency telemetry payload with an embedded direct Google Maps link
  /// adhering strictly to the 160-character carrier SMS limit constraint.
  /// Format: USER_ID;LAT,LNG;INTENT;PRIORITY;https://maps.google.com/?q=LAT,LNG
  /// Example: "Ramesh;16.50620,80.64800;Snake Bite;RED;https://maps.google.com/?q=16.50620,80.64800"
  String compileCellularPayload({
    required String userId,
    required double latitude,
    required double longitude,
    required String emergencyType,
    required String severity,
    String? cloudReportUrl,
  }) {
    // 1. Format coordinates to 5 decimal places (~1.1 meter accuracy, optimal for SMS byte efficiency)
    final latStr = latitude.toStringAsFixed(5);
    final lngStr = longitude.toStringAsFixed(5);
    final mapUrl = SMSSOSService.formatMapUrl(latitude, longitude);

    // 2. Sanitize and clean delimiters from tokens
    final cleanType = emergencyType.replaceAll(';', ' ').trim();
    final cleanSeverity = severity.replaceAll(';', ' ').trim().toUpperCase();
    String cleanUser = userId.replaceAll(';', ' ').trim();
    if (cleanUser.isEmpty) cleanUser = 'USER';

    String reportSuffix = '';
    if (cloudReportUrl != null && cloudReportUrl.trim().isNotEmpty) {
      final rawClean = cloudReportUrl.replaceAll(';', '').trim();
      reportSuffix = ';$rawClean';

      // If including the raw URL exceeds 160 chars, compress it to compact token
      final testFixed = ';$latStr,$lngStr;$cleanType;$cleanSeverity;$mapUrl$reportSuffix';
      if (cleanUser.length + testFixed.length > maxGsmSmsLength) {
        final compressed = SMSSOSService.compressCloudUrl(rawClean);
        reportSuffix = ';$compressed';
      }
    }

    // Fixed segment: ";lat,lng;type;severity;mapUrl[;cloudReportUrl]"
    final fixedPart = ';$latStr,$lngStr;$cleanType;$cleanSeverity;$mapUrl$reportSuffix';

    // 3. Ensure total payload strictly adheres to the 160-character carrier limit
    final maxUserLength = maxGsmSmsLength - fixedPart.length;

    if (maxUserLength > 0 && cleanUser.length > maxUserLength) {
      cleanUser = cleanUser.substring(0, maxUserLength).trim();
    }

    String payload = '$cleanUser$fixedPart';

    // Safety guard to guarantee strict constraint
    if (payload.length > maxGsmSmsLength) {
      payload = payload.substring(0, maxGsmSmsLength);
    }

    return payload;
  }

  /// Dispatches emergency payload directly via carrier cellular network, bypassing internet completely.
  /// Formats the payload to fit 160 characters: USER_ID;LAT,LNG;INTENT;PRIORITY;MAP_URL
  Future<bool> sendSosCellular({
    required String emergencyType,
    required String severity,
    required double latitude,
    required double longitude,
  }) async {
    print("SmsSosManager: Beginning cellular direct SOS dispatch...");

    // 1. Fetch registered device owner or authenticated user
    final owner = await DBHelper.instance.getDeviceOwner();
    final currentUser = FirebaseAuth.instance.currentUser;
    final userId = owner?['name'] ?? currentUser?.uid ?? 'guest_user';

    // 2. Compile the exact 160-character compressed payload format with map link
    final payload = compileCellularPayload(
      userId: userId.toString(),
      latitude: latitude,
      longitude: longitude,
      emergencyType: emergencyType,
      severity: severity,
    );

    print("SmsSosManager: Compiled cellular payload (length=${payload.length}): $payload");

    // 3. Save locally in SQLite as record
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final localSOS = {
      'id': id,
      'patientId': owner?['id']?.toString() ?? '1',
      'patientName': owner?['name'] ?? 'Direct Cellular Dispatch',
      'type': emergencyType,
      'severity': severity,
      'latitude': latitude,
      'longitude': longitude,
      'village': owner?['location'] ?? 'Village',
      'timestamp': DateTime.now().toLocal().toString().substring(0, 19),
      'smsSent': 1,
      'apiSynced': 0,
      'notes': 'Dispatched via zero-data carrier SMS channel: $payload'
    };
    await DBHelper.instance.saveEmergency(localSOS);

    // 4. Fetch custom saved contacts from SQLite
    final ownerId = owner?['id'] is int ? owner!['id'] as int : 1;
    final savedContacts = await DBHelper.instance.getContactsForOwner(ownerId);

    final targetNumbers = savedContacts.isNotEmpty
        ? savedContacts.map((c) => c['contact_phone'].toString()).toList()
        : primaryEmergencyNumbers;

    bool overallSuccess = false;
    for (var phone in targetNumbers) {
      final bool sent = await sendSmsToNumber(phone, payload);
      if (sent) overallSuccess = true;
    }

    return overallSuccess;
  }
}
