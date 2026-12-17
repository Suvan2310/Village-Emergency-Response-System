import 'package:flutter/foundation.dart';
import '../database/db_helper.dart';
import 'storage_service.dart';
import 'sms_sos_service.dart';

/// Patient SOS Service & Dynamic Delimited Cellular SMS Packet Builder.
/// Compiles 6-token cellular telemetry packets including Google Maps location
/// and dynamic cloud-linked medical report attachments:
/// "$userId;$lat,$lng;$emergencyType;$priority;https://maps.google.com/?q=$lat,$lng;$cloudReportUrl"
class PatientSosService {
  static final PatientSosService instance = PatientSosService._internal();
  PatientSosService._internal();

  /// Formats the raw semicolon-delimited emergency telemetry payload with cloud report URL:
  /// "$userId;$lat,$lng;$emergencyType;$priority;https://maps.google.com/?q=$lat,$lng;$cloudReportUrl"
  ///
  /// If [cloudReportUrl] is null, empty, or unattached, passes "NONE" gracefully.
  String formatEmergencyPacket({
    required String userId,
    required double latitude,
    required double longitude,
    required String emergencyType,
    String priority = 'RED',
    String? cloudReportUrl,
    bool enforceGsmLimit = false,
    String? fallbackToken,
    String? localCachePath,
  }) {
    final latStr = latitude.toStringAsFixed(5);
    final lngStr = longitude.toStringAsFixed(5);

    var cleanUserId = userId.replaceAll(';', ' ').trim().isEmpty
        ? 'Patient'
        : userId.replaceAll(';', ' ').trim();
    final cleanEmergencyType = emergencyType.replaceAll(';', ' ').trim();
    final cleanPriority = priority.replaceAll(';', ' ').trim().toUpperCase();
    final mapUrl = SMSSOSService.formatMapUrl(latitude, longitude);

    final effectiveFallback = (fallbackToken != null && fallbackToken.trim().isNotEmpty)
        ? fallbackToken.trim()
        : ((localCachePath != null && localCachePath.trim().isNotEmpty)
            ? (localCachePath.trim().startsWith('local:') ? localCachePath.trim() : 'local:${localCachePath.trim()}')
            : null);

    var cleanReportUrl = 'NONE';
    if (cloudReportUrl != null && cloudReportUrl.trim().isNotEmpty && cloudReportUrl.toUpperCase() != 'NONE') {
      final raw = cloudReportUrl.replaceAll(';', '').trim();
      if (raw.startsWith('local:') || raw.startsWith('cache:')) {
        cleanReportUrl = raw;
      } else if (StorageService.isMalformedUrl(raw)) {
        cleanReportUrl = effectiveFallback ?? SMSSOSService.deriveLocalFallbackToken(raw) ?? 'NONE';
      } else {
        cleanReportUrl = raw;
      }
    } else if (effectiveFallback != null) {
      cleanReportUrl = effectiveFallback;
    }

    if (enforceGsmLimit && cleanReportUrl != 'NONE') {
      final testPayload = '$cleanUserId;$latStr,$lngStr;$cleanEmergencyType;$cleanPriority;$mapUrl;$cleanReportUrl';
      if (testPayload.length > SMSSOSService.maxGsmSmsLength) {
        cleanReportUrl = SMSSOSService.compressCloudUrl(cleanReportUrl);
      }
      final fixedPart = ';$latStr,$lngStr;$cleanEmergencyType;$cleanPriority;$mapUrl;$cleanReportUrl';
      final maxUserLen = SMSSOSService.maxGsmSmsLength - fixedPart.length;
      if (maxUserLen > 0 && cleanUserId.length > maxUserLen) {
        cleanUserId = cleanUserId.substring(0, maxUserLen).trim();
      }
    }

    var packet = '$cleanUserId;$latStr,$lngStr;$cleanEmergencyType;$cleanPriority;$mapUrl;$cleanReportUrl';
    if (enforceGsmLimit && packet.length > SMSSOSService.maxGsmSmsLength) {
      packet = packet.substring(0, SMSSOSService.maxGsmSmsLength);
    }

    return packet;
  }

  /// Automatically resolves the active patient's latest uploaded cloud report URL
  /// from local/cloud storage and compiles the 6-token emergency packet.
  Future<String> buildDynamicPacketForPatient({
    required String userId,
    required double latitude,
    required double longitude,
    required String emergencyType,
    String priority = 'RED',
    String? explicitCloudUrl,
  }) async {
    String resolvedUrl = explicitCloudUrl?.trim() ?? '';

    if (resolvedUrl.isEmpty) {
      final latestUrl = await StorageService.instance.getLatestPatientReportUrl(userId);
      if (latestUrl != null && latestUrl.isNotEmpty) {
        resolvedUrl = latestUrl;
      }
    }

    return formatEmergencyPacket(
      userId: userId,
      latitude: latitude,
      longitude: longitude,
      emergencyType: emergencyType,
      priority: priority,
      cloudReportUrl: resolvedUrl.isNotEmpty ? resolvedUrl : 'NONE',
    );
  }

  /// Dispatches the emergency telemetry packet with attached cloud report URL
  /// across cellular radio channels to rural hospital consoles and responders.
  Future<bool> dispatchEmergencySOS({
    required String userId,
    required double latitude,
    required double longitude,
    required String emergencyType,
    String priority = 'RED',
    String? explicitCloudUrl,
    String? recipientPhone,
  }) async {
    debugPrint('🚨 [PatientSosService] Preparing emergency dispatch for $userId ($emergencyType)...');

    final payload = await buildDynamicPacketForPatient(
      userId: userId,
      latitude: latitude,
      longitude: longitude,
      emergencyType: emergencyType,
      priority: priority,
      explicitCloudUrl: explicitCloudUrl,
    );

    debugPrint('📡 [PatientSosService] Compiled 6-token payload: "$payload"');

    // Persist emergency log locally in SQLite
    try {
      final emergencyId = 'sos_${DateTime.now().millisecondsSinceEpoch}';
      final alertRecord = {
        'id': emergencyId,
        'patientId': userId,
        'patientName': userId,
        'type': emergencyType,
        'severity': priority,
        'latitude': latitude,
        'longitude': longitude,
        'village': 'Local Village',
        'timestamp': DateTime.now().toIso8601String(),
        'smsSent': 1,
        'apiSynced': 0,
        'notes': 'Cloud Report URL: ${explicitCloudUrl ?? 'AUTO-LINKED'}',
      };
      await DBHelper.instance.saveEmergency(alertRecord);
    } catch (e) {
      debugPrint('⚠️ [PatientSosService] Failed to record emergency locally: $e');
    }

    if (recipientPhone != null && recipientPhone.trim().isNotEmpty) {
      return await SMSSOSService.instance.sendEmergencySms(payload, recipientPhone);
    } else {
      return await SMSSOSService.instance.sendEmergencySos(
        compiledPayload: payload,
        patientUserId: userId,
      );
    }
  }
}
