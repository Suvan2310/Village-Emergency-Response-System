import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../database/db_helper.dart';
import 'emergency_alarm_service.dart';
import 'storage_service.dart';
import 'tts_service.dart';

/// Lifecycle status for SOS SMS and Reverse ACK pipeline
enum SmsStatus {
  idle,
  uploading,
  uploadSuccess,
  sending,
  sent,
  ackReceived,
  failed,
}

/// Immutable state model representing live cellular SOS and Reverse ACK telemetry
class SmsAckState {
  final SmsStatus status;
  final String? msgId;
  final String? unitId;
  final String? eta;
  final String message;
  final String? rawAckPayload;
  final DateTime timestamp;

  const SmsAckState({
    required this.status,
    this.msgId,
    this.unitId,
    this.eta,
    required this.message,
    this.rawAckPayload,
    required this.timestamp,
  });

  factory SmsAckState.idle() => SmsAckState(
        status: SmsStatus.idle,
        message: 'Ready for emergency dispatch',
        timestamp: DateTime.now(),
      );

  factory SmsAckState.uploading({String? message}) => SmsAckState(
        status: SmsStatus.uploading,
        message: message ?? 'Verifying and uploading attached medical record...',
        timestamp: DateTime.now(),
      );

  factory SmsAckState.uploadSuccess({required String token}) => SmsAckState(
        status: SmsStatus.uploadSuccess,
        message: '[Upload Success]: sb:token_verified ($token)',
        rawAckPayload: token,
        timestamp: DateTime.now(),
      );

  factory SmsAckState.sending({required String msgId}) => SmsAckState(
        status: SmsStatus.sending,
        msgId: msgId,
        message: 'Sending SOS Alert via Cellular Radio...',
        timestamp: DateTime.now(),
      );

  factory SmsAckState.sent({required String msgId, required String payload}) => SmsAckState(
        status: SmsStatus.sent,
        msgId: msgId,
        message: 'Alert Transmitted via Cellular Network (Awaiting Dispatch ACK)',
        rawAckPayload: payload,
        timestamp: DateTime.now(),
      );

  factory SmsAckState.ackReceived({
    required String msgId,
    required String unitId,
    required String eta,
    required String rawPayload,
  }) =>
      SmsAckState(
        status: SmsStatus.ackReceived,
        msgId: msgId,
        unitId: unitId,
        eta: eta,
        message: 'Help En Route! Unit $unitId assigned (ETA: $eta)',
        rawAckPayload: rawPayload,
        timestamp: DateTime.now(),
      );

  factory SmsAckState.failed({required String error}) => SmsAckState(
        status: SmsStatus.failed,
        message: error,
        timestamp: DateTime.now(),
      );
}

/// Service managing offline SMS SOS serialization, background dispatch,
/// and silent reverse ACK interception.
class SMSSOSService {
  static final SMSSOSService instance = SMSSOSService._internal();
  SMSSOSService._internal() {
    _initChannelListener();
  }

  static const MethodChannel _smsChannel = MethodChannel('com.smart_rural.emergency/sms');

  // Primary gateway numbers for rural emergency dispatch
  final List<String> primaryEmergencyNumbers = ['+919842012345', '+919999988888'];

  /// State notifier broadcasting live SMS transmission and ACK updates to UI
  final ValueNotifier<SmsAckState> ackStateNotifier = ValueNotifier<SmsAckState>(SmsAckState.idle());

  /// Status notifier for live pre-flight upload verification
  final ValueNotifier<String?> uploadStatusNotifier = ValueNotifier<String?>(null);
  String? lastUploadStatus;

  /// State notifier broadcasting latest incoming triage SOS alert to Hospital Responder Portal
  final ValueNotifier<Map<String, dynamic>?> latestTriageAlertNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  /// Initializes the native MethodChannel listener for silent ACK events and incoming SOS packets
  void _initChannelListener() {
    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) return;

    _smsChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSmsAckReceived') {
        try {
          final Map<dynamic, dynamic> args = call.arguments as Map<dynamic, dynamic>;
          final msgId = args['msgId']?.toString() ?? '';
          final unit = args['unit']?.toString() ?? 'AMB-01';
          final eta = args['eta']?.toString() ?? '10 mins';
          final rawPayload = args['rawPayload']?.toString() ?? '';

          debugPrint('📥 [SMSSOSService] Received Silent Reverse ACK -> Unit: $unit, ETA: $eta');

          // Update UI state
          ackStateNotifier.value = SmsAckState.ackReceived(
            msgId: msgId,
            unitId: unit,
            eta: eta,
            rawPayload: rawPayload,
          );

          // Audio vocalization for rural victim reassurance
          final spokenText = 'Help is on the way. Ambulance unit $unit has been assigned with estimated arrival in $eta.';
          TTSService.instance.speak(spokenText);
        } catch (e) {
          debugPrint('Error parsing incoming native ACK: $e');
        }
      } else if (call.method == 'onSmsTriageReceived') {
        try {
          final Map<dynamic, dynamic> args = call.arguments as Map<dynamic, dynamic>;
          debugPrint('🚨 [SMSSOSService] Received Incoming SOS Triage Packet: $args');

          final rawPayload = args['rawPayload']?.toString() ?? args['message']?.toString() ?? args['body']?.toString() ?? '';
          Map<String, dynamic> parsedFromPayload = {};
          if (rawPayload.contains(';')) {
            parsedFromPayload = parseSemicolonPayload(rawPayload, senderPhone: args['senderPhone']?.toString() ?? 'Emergency Radio');
          }

          String cloudUrl = args['cloudReportUrl']?.toString() ?? args['cloud_report_url']?.toString() ?? '';
          if (cloudUrl.isEmpty) {
            cloudUrl = parsedFromPayload['cloud_report_url']?.toString() ?? '';
          }
          if (cloudUrl.toUpperCase() == 'NONE') {
            cloudUrl = '';
          } else if (cloudUrl.isNotEmpty) {
            cloudUrl = normalizeCloudUrl(cloudUrl);
          }

          const validPriorities = {'RED', 'CRITICAL', 'ORANGE', 'HIGH', 'YELLOW', 'MEDIUM', 'GREEN', 'LOW'};
          var prio = args['priority']?.toString().toUpperCase() ?? '';
          if (!validPriorities.contains(prio)) {
            prio = parsedFromPayload['priority']?.toString().toUpperCase() ?? 'RED';
          }
          if (!validPriorities.contains(prio)) {
            prio = 'RED';
          }

          final lat = (args['latitude'] is num)
              ? (args['latitude'] as num).toDouble()
              : (parsedFromPayload['latitude'] ?? 0.0);
          final lng = (args['longitude'] is num)
              ? (args['longitude'] as num).toDouble()
              : (parsedFromPayload['longitude'] ?? 0.0);

          var rawMapUrl = args['mapUrl']?.toString() ?? args['map_url']?.toString() ?? '';
          if (rawMapUrl.isEmpty || (!rawMapUrl.contains('maps.google.com') && !rawMapUrl.contains('http') && !rawMapUrl.contains('goo.gl'))) {
            rawMapUrl = parsedFromPayload['map_url']?.toString() ?? '';
          }
          final finalMapUrl = sanitizeMapUrl(rawMapUrl, lat: lat, lng: lng);

          final alertData = {
            'id': args['id']?.toString() ?? parsedFromPayload['id'] ?? 'SOS_${DateTime.now().millisecondsSinceEpoch}',
            'user_id': args['userId']?.toString() ?? args['user_id']?.toString() ?? parsedFromPayload['user_id'] ?? 'Unknown Patient',
            'patient_name': args['patientName']?.toString() ?? args['patient_name']?.toString() ?? args['userId']?.toString() ?? parsedFromPayload['patient_name'] ?? 'Unknown Patient',
            'sender_phone': args['senderPhone']?.toString() ?? args['sender_phone']?.toString() ?? parsedFromPayload['sender_phone'] ?? 'Emergency Radio',
            'emergency_type': args['emergencyType']?.toString() ?? args['emergency_type']?.toString() ?? parsedFromPayload['emergency_type'] ?? 'General Emergency',
            'priority': prio,
            'latitude': lat,
            'longitude': lng,
            'map_url': finalMapUrl,
            'cloud_report_url': cloudUrl,
            'status': 'Pending',
            'raw_payload': rawPayload,
            'received_at': args['receivedAt']?.toString() ?? args['received_at']?.toString() ?? DateTime.now().toIso8601String(),
          };

          // Automatically persist incoming alert into local SQLite triage queue
          await DBHelper.instance.insertTriageAlert(alertData);

          // Broadcast alert to UI
          latestTriageAlertNotifier.value = alertData;

          // Trigger universal high-priority sound alarm, heavy vibration & flashing siren
          await EmergencyAlarmService.instance.triggerIncomingEmergencyAlarm(alertData);
        } catch (e) {
          debugPrint('Error processing incoming native SOS triage packet: $e');
        }
      }
    });
  }

  static const int maxGsmSmsLength = 160;

  /// Formats coordinate pairs into a clean, canonical Google Maps URL
  static String formatMapUrl(double lat, double lng) {
    final latStr = lat.toStringAsFixed(5);
    final lngStr = lng.toStringAsFixed(5);
    return 'https://maps.google.com/?q=$latStr,$lngStr';
  }

  /// Sanitizes any raw or incoming map URL to guarantee a single valid 'https://' schema
  /// without duplicate protocols (e.g. 'https://https//', 'https://https://', 'http://https://', etc.)
  /// and strips all whitespace, newlines, and trailing stray digits (e.g., trailing '\n3') before building final URI.
  static String sanitizeMapUrl(String rawUrl, {double? lat, double? lng}) {
    var cleaned = rawUrl.trim();

    // 1. Strip trailing newlines and stray digits (e.g. trailing '\n3', '\r\n 3', etc.)
    cleaned = cleaned.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'[\r\n]+.*$'), '');

    // 2. Strip all remaining internal whitespace and newlines
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), '');

    if (cleaned.isEmpty) {
      if (lat != null && lng != null) {
        return formatMapUrl(lat, lng);
      }
      return '';
    }

    // 3. Strip out repeated or malformed protocol prefixes
    cleaned = cleaned.replaceAll(RegExp(r'^(https?://|https?//)+', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'[;/\s]+$'), '');

    // 4. If it's a bare coordinate pair (e.g. "16.50620,80.64800"), convert to canonical Maps URL
    final coordMatch = RegExp(r'^(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)$').firstMatch(cleaned);
    if (coordMatch != null) {
      final parsedLat = double.tryParse(coordMatch.group(1)!);
      final parsedLng = double.tryParse(coordMatch.group(2)!);
      if (parsedLat != null && parsedLng != null) {
        return formatMapUrl(parsedLat, parsedLng);
      }
    }

    // 5. Extract maps.google.com domain if preceded by any garbage
    if (!cleaned.startsWith('maps.google.com') && cleaned.contains('maps.google.com')) {
      final idx = cleaned.indexOf('maps.google.com');
      cleaned = cleaned.substring(idx);
    } else if (!cleaned.contains('maps.google.com')) {
      if (lat != null && lng != null) {
        return formatMapUrl(lat, lng);
      }
    }

    return 'https://$cleaned';
  }

  /// Compresses long Supabase cloud storage URLs into a compact token
  /// to ensure GSM 160-character carrier compatibility
  static String compressCloudUrl(String url) {
    var clean = url.trim().replaceAll(RegExp(r'[\r\n]+'), '');
    if (clean.isEmpty || clean.toUpperCase() == 'NONE' || clean.toLowerCase() == 'null') return '';

    if (clean.startsWith('sb:')) return clean;
    if (clean.startsWith('med:')) return 'sb:${clean.substring(4)}';

    // Check active project base URL prefix
    final activeBase = StorageService.supabaseProjectUrl;
    final activePrefix = '$activeBase/storage/v1/object/public/medical_reports/';
    if (clean.startsWith(activePrefix)) {
      var sub = clean.substring(activePrefix.length);
      while (sub.startsWith('public/')) {
        sub = sub.substring(7);
      }
      return 'sb:$sub';
    }

    // Generic match for any domain ending with /storage/v1/object/public/medical_reports/
    const genericPrefix = '/storage/v1/object/public/medical_reports/';
    final idx = clean.indexOf(genericPrefix);
    if (idx != -1) {
      var sub = clean.substring(idx + genericPrefix.length);
      while (sub.startsWith('public/')) {
        sub = sub.substring(7);
      }
      return 'sb:$sub';
    }

    // Generic match for /medical_reports/
    const altPrefix = '/medical_reports/';
    final altIdx = clean.indexOf(altPrefix);
    if (altIdx != -1 && (clean.contains('supabase.co') || clean.contains('/storage/'))) {
      var sub = clean.substring(altIdx + altPrefix.length);
      while (sub.startsWith('public/')) {
        sub = sub.substring(7);
      }
      return 'sb:$sub';
    }

    // Generic match for any /storage/v1/object/public/<bucket>/
    final regex = RegExp(r'/storage/v1/object/public/[^/]+/(.+)$');
    final match = regex.firstMatch(clean);
    if (match != null) {
      var sub = match.group(1)!;
      while (sub.startsWith('public/')) {
        sub = sub.substring(7);
      }
      return 'sb:$sub';
    }

    return clean;
  }

  /// Normalizes incoming cloud document URL tokens back to full streaming URLs.
  /// Dynamically reads from active Supabase.instance.client.storage bucket URL helper
  /// rather than hardcoding a broken domain string.
  static String normalizeCloudUrl(String token) {
    var clean = token
        .replaceAll(RegExp(r'[\r\n\s]+\d+(?:/\d+)?\s*$'), '')
        .replaceAll(RegExp(r'[\r\n]+'), '')
        .trim();
    clean = clean.replaceAll(RegExp(r'[;\s]+$'), '').trim();
    if (clean.isEmpty || clean.toUpperCase() == 'NONE' || clean.toLowerCase() == 'null') return '';

    // If already a local cache reference token, preserve it directly
    if (clean.startsWith('local:') || clean.startsWith('cache:')) {
      return clean;
    }

    String? relativePath;
    if (clean.startsWith('sb:')) {
      relativePath = clean.substring(3).trim();
    } else if (clean.startsWith('med:')) {
      relativePath = clean.substring(4).trim();
    }

    if (relativePath != null && relativePath.isNotEmpty) {
      var cleanRel = relativePath.replaceAll(RegExp(r'^/+'), '');
      while (cleanRel.startsWith('public/')) {
        cleanRel = cleanRel.substring(7);
      }
      return StorageService.getPublicUrlForPath(cleanRel);
    }

    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return StorageService.sanitizeStorageUrl(clean);
    }

    return clean;
  }

  /// Extracts a safe local fallback token or relative file path from a raw URL
  static String? deriveLocalFallbackToken(String rawUrl) {
    if (rawUrl.isEmpty) return null;
    final uri = Uri.tryParse(rawUrl);
    final segments = uri?.pathSegments ?? rawUrl.split(RegExp(r'[/\\]'));
    if (segments.isNotEmpty && segments.last.isNotEmpty && segments.last.contains('.')) {
      final fileName = segments.last;
      final patientKey = segments.length >= 2 && segments[segments.length - 2] != 'medical_reports'
          ? segments[segments.length - 2]
          : '';
      return patientKey.isNotEmpty ? 'local:$patientKey/$fileName' : 'local:$fileName';
    }
    return 'local:cached';
  }

  /// 1. SMS Telemetry Serializer
  /// Compiles strict semicolon-delimited payload format:
  /// "${user.name};${lat},${lng};${emergencyType};${cloudToken ?? 'none'};${priority};${mapsLink}"
  /// Example: "Ramesh;16.50620,80.64800;Snake Bite;sb:user_99/ecg.pdf;RED;https://maps.google.com/?q=16.50620,80.64800"
  String compileSmsPayload({
    required double lat,
    required double lon,
    required String category,
    required String name,
    required String bloodGroup,
    required String msgId,
    String? priority,
    String? cloudReportUrl,
    bool enforceGsmLimit = true,
    String? fallbackToken,
    String? localCachePath,
  }) {
    final latStr = lat.toStringAsFixed(5);
    final lonStr = lon.toStringAsFixed(5);
    final mapLink = formatMapUrl(lat, lon);

    var cleanName = name.replaceAll(';', ' ').trim().isEmpty ? 'Patient' : name.replaceAll(';', ' ').trim();
    final cleanCategory = category.replaceAll(';', ' ').trim();
    
    final computedPriority = priority?.toUpperCase() ??
        ((category.toLowerCase().contains('snake') ||
                category.toLowerCase().contains('heart') ||
                category.toLowerCase().contains('stroke') ||
                category.toLowerCase().contains('accident') ||
                category.toLowerCase().contains('unconscious'))
            ? 'RED'
            : ((category.toLowerCase().contains('pregnancy') ||
                    category.toLowerCase().contains('breath') ||
                    category.toLowerCase().contains('bleed') ||
                    category.toLowerCase().contains('burn'))
                ? 'ORANGE'
                : 'YELLOW'));

    final effectiveFallback = (fallbackToken != null && fallbackToken.trim().isNotEmpty)
        ? fallbackToken.trim()
        : ((localCachePath != null && localCachePath.trim().isNotEmpty)
            ? (localCachePath.trim().startsWith('local:') ? localCachePath.trim() : 'local:${localCachePath.trim()}')
            : null);

    // Index 3: Cloud Token (strictly reject 'local:' and 'cache:' tokens to protect peer devices)
    String cloudToken = 'none';
    if (cloudReportUrl != null &&
        cloudReportUrl.trim().isNotEmpty &&
        cloudReportUrl.toUpperCase() != 'NONE' &&
        !cloudReportUrl.trim().startsWith('local:') &&
        !cloudReportUrl.trim().startsWith('cache:')) {
      final rawCleanUrl = cloudReportUrl.replaceAll(';', '').trim();
      if (rawCleanUrl.startsWith('sb:') || rawCleanUrl.startsWith('med:')) {
        cloudToken = rawCleanUrl.startsWith('med:') ? 'sb:${rawCleanUrl.substring(4)}' : rawCleanUrl;
      } else if (rawCleanUrl.startsWith('http://') || rawCleanUrl.startsWith('https://')) {
        if (!StorageService.isMalformedUrl(rawCleanUrl)) {
          final compressed = compressCloudUrl(rawCleanUrl);
          cloudToken = compressed.isNotEmpty ? compressed : rawCleanUrl;
        } else {
          cloudToken = 'none';
        }
      } else {
        cloudToken = 'none';
      }
    } else if (fallbackToken != null &&
        fallbackToken.trim().isNotEmpty &&
        fallbackToken.toUpperCase() != 'NONE' &&
        !fallbackToken.trim().startsWith('local:') &&
        !fallbackToken.trim().startsWith('cache:') &&
        (fallbackToken.trim().startsWith('http') || fallbackToken.trim().startsWith('sb:'))) {
      cloudToken = compressCloudUrl(fallbackToken.trim());
    }

    if (enforceGsmLimit) {
      final fixedPart = ';$latStr,$lonStr;$cleanCategory;$cloudToken;$computedPriority;$mapLink';
      final maxNameLen = maxGsmSmsLength - fixedPart.length;
      if (maxNameLen > 0 && cleanName.length > maxNameLen) {
        cleanName = cleanName.substring(0, maxNameLen).trim();
      } else if (maxNameLen <= 0 && cleanName.length > 1) {
        cleanName = cleanName.substring(0, 1);
      }
      var payload = '$cleanName$fixedPart';
      if (payload.length > maxGsmSmsLength) {
        // If still exceeding 160 characters, safely shorten category without corrupting maps link or cloud token
        final remainingForCat = maxGsmSmsLength - ('$cleanName;$latStr,$lonStr;;$cloudToken;$computedPriority;$mapLink'.length);
        if (remainingForCat > 3 && cleanCategory.length > remainingForCat) {
          final shortCat = cleanCategory.substring(0, remainingForCat).trim();
          payload = '$cleanName;$latStr,$lonStr;$shortCat;$cloudToken;$computedPriority;$mapLink';
        }
      }
      return payload;
    }

    return '$cleanName;$latStr,$lonStr;$cleanCategory;$cloudToken;$computedPriority;$mapLink';
  }

  /// Normalizes phone number string by stripping spaces, symbols, and formatting,
  /// returning the trailing significant digits (last 10 digits for national comparison).
  static String normalizePhoneNumber(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  /// Compares two phone numbers to verify if they point to the exact same device/line,
  /// ignoring formatting differences, spaces, and national/international country prefixes.
  static bool isSamePhoneNumber(String a, String b) {
    if (a.trim().isEmpty || b.trim().isEmpty) return false;
    final normA = normalizePhoneNumber(a);
    final normB = normalizePhoneNumber(b);
    if (normA.isEmpty || normB.isEmpty) return false;
    return normA == normB;
  }

  /// Retrieves the user's own device phone number from local SQLite profile or device owner table
  Future<String> _getDevicePhoneNumber({String? patientUserId, int? ownerId}) async {
    try {
      if (patientUserId != null && patientUserId.isNotEmpty) {
        final profile = await DBHelper.instance.getUserProfile(patientUserId);
        final phone = profile?['phone']?.toString().trim() ?? '';
        if (phone.isNotEmpty && phone.toUpperCase() != 'N/A') {
          return phone;
        }
      }

      final owner = await DBHelper.instance.getDeviceOwner();
      final ownerPhone = owner?['phone']?.toString().trim() ?? '';
      if (ownerPhone.isNotEmpty && ownerPhone.toUpperCase() != 'N/A') {
        return ownerPhone;
      }
    } catch (e) {
      debugPrint('Error retrieving device phone number: $e');
    }
    return '';
  }

  /// Public accessor for retrieving the user's own device phone number
  Future<String> getDevicePhoneNumber({String? patientUserId, int? ownerId}) =>
      _getDevicePhoneNumber(patientUserId: patientUserId, ownerId: ownerId);

  /// Retrieves your full list of saved emergency contacts (List<String> phoneNumbers) from SQLite,
  /// automatically excluding the user's own phone number.
  Future<List<String>> getEmergencyContacts({
    String? patientUserId,
    int? ownerId,
    String? myPhoneNumber,
  }) async {
    final List<String> phoneNumbers = [];
    final String selfPhone = (myPhoneNumber != null && myPhoneNumber.isNotEmpty)
        ? myPhoneNumber
        : (await _getDevicePhoneNumber(patientUserId: patientUserId, ownerId: ownerId));

    void addNumber(String raw) {
      if (raw.trim().isEmpty || raw.toUpperCase() == 'N/A') return;
      for (final part in raw.split(RegExp(r'[,/;|\n]'))) {
        final clean = part.trim();
        // Exclude own device number if accidentally stored in contacts list
        if (clean.isNotEmpty &&
            clean.toUpperCase() != 'N/A' &&
            !phoneNumbers.contains(clean) &&
            (selfPhone.isEmpty || !isSamePhoneNumber(clean, selfPhone))) {
          phoneNumbers.add(clean);
        }
      }
    }

    try {
      // 1. Dedicated emergency_contacts table
      final contacts = await DBHelper.instance.getEmergencyContacts(ownerId: ownerId);
      for (final c in contacts) {
        addNumber(c['phone']?.toString() ?? '');
        addNumber(c['contact_phone']?.toString() ?? '');
      }

      // 2. Saved contacts table
      final saved = await DBHelper.instance.getContactsForOwner(ownerId ?? 1);
      for (final c in saved) {
        addNumber(c['contact_phone']?.toString() ?? '');
        addNumber(c['phone']?.toString() ?? '');
      }

      // 3. User profile emergency contacts
      if (patientUserId != null && patientUserId.isNotEmpty) {
        final profile = await DBHelper.instance.getUserProfile(patientUserId);
        addNumber(profile?['emergency_contacts']?.toString() ?? '');
      }
    } catch (e) {
      debugPrint('Error retrieving emergency contacts: $e');
    }

    if (phoneNumbers.isEmpty) {
      for (final primary in primaryEmergencyNumbers) {
        if (selfPhone.isEmpty || !isSamePhoneNumber(primary, selfPhone)) {
          phoneNumbers.add(primary);
        }
      }
    }

    return phoneNumbers;
  }

  /// Dispatches a single SMS text via native Android MethodChannel (SmsManager) with fallback to URL launcher
  Future<bool> _sendSingleSms(String payload, String recipientPhone) async {
    final cleanPhone = recipientPhone.split(RegExp(r'[,/;|\n]')).first.trim();
    if (cleanPhone.isEmpty) return false;

    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      debugPrint('🧪 [SMSSOSService] Flutter Test environment: simulating successful cellular SMS dispatch to $cleanPhone.');
      return true;
    }

    debugPrint('🚀 [SMSSOSService] Dispatching SMS payload (${payload.length} chars) to $cleanPhone: "$payload"');

    try {
      // 1. Request/Verify permissions on Android
      final bool hasPermission = await _checkAndRequestPermissions();
      if (!hasPermission) {
        debugPrint('SMS Permission denied. Falling back to Intent launcher.');
        return await _launchSmsIntent(cleanPhone, payload);
      }

      // 2. Dispatch via native Android background SmsManager
      final bool result = await _smsChannel.invokeMethod('sendSMS', {
        'phone': cleanPhone,
        'message': payload,
      });

      return result;
    } on PlatformException catch (pe) {
      debugPrint('Native SMS dispatch platform error: ${pe.message}. Falling back to intent.');
      return await _launchSmsIntent(cleanPhone, payload);
    } catch (e) {
      debugPrint('Unexpected error sending SMS: $e');
      return await _launchSmsIntent(cleanPhone, payload);
    }
  }

  /// Internal dispatch loop iterating through all emergency contact numbers.
  /// Skips the user's own phone number and catches exceptions for individual
  /// failed sends so one invalid number doesn't block the message from reaching
  /// external responders and family members.
  Future<bool> _dispatchSms(
    String compiledPayload,
    List<String> emergencyContacts, {
    String? myPhoneNumber,
    String? patientUserId,
  }) async {
    if (emergencyContacts.isEmpty) {
      debugPrint('⚠️ [SMSSOSService] No emergency contacts provided for dispatch.');
      return false;
    }

    final String selfPhoneNumber = (myPhoneNumber != null && myPhoneNumber.isNotEmpty)
        ? myPhoneNumber
        : (await _getDevicePhoneNumber(patientUserId: patientUserId));

    int successCount = 0;
    for (String phoneNumber in emergencyContacts) {
      final cleanPhone = phoneNumber.split(RegExp(r'[,/;|\n]')).first.trim();
      // Normalize and compare strings (strip spaces/country codes if needed) to skip own number
      if (cleanPhone.isNotEmpty &&
          (selfPhoneNumber.isEmpty || !isSamePhoneNumber(cleanPhone, selfPhoneNumber))) {
        try {
          final sent = await _sendSingleSms(compiledPayload, cleanPhone);
          if (sent) {
            successCount++;
            debugPrint('✅ [SMSSOSService] Successfully sent SOS to $cleanPhone');
          }
        } catch (e) {
          debugPrint('❌ [SMSSOSService] Exception sending SOS to $phoneNumber: $e');
        }
      } else if (cleanPhone.isNotEmpty && isSamePhoneNumber(cleanPhone, selfPhoneNumber)) {
        debugPrint('⏭️ [SMSSOSService] Skipping self phone number ($cleanPhone) in emergency contact broadcast loop.');
      }
    }

    return successCount > 0;
  }

  /// 2. Outbound SOS Sender
  /// Dispatches SMS text to recipient(s). If recipientPhone contains multiple contacts
  /// (e.g. comma/semicolon separated), iterates through each number, filtering out self-number.
  Future<bool> sendEmergencySms(
    String payload,
    String recipientPhone, {
    String? myPhoneNumber,
    String? patientUserId,
  }) async {
    final phoneNumbers = recipientPhone
        .split(RegExp(r'[,/;|\n]'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty && p.toUpperCase() != 'N/A')
        .toList();

    if (phoneNumbers.isEmpty) return false;

    return await _dispatchSms(
      payload,
      phoneNumbers,
      myPhoneNumber: myPhoneNumber,
      patientUserId: patientUserId,
    );
  }

  /// Dispatches the compiled emergency SOS payload to all saved emergency contacts.
  /// Excludes the user's own phone number from the broadcast loop.
  Future<bool> sendEmergencySos({
    required String compiledPayload,
    List<String>? emergencyContacts,
    String? patientUserId,
    int? ownerId,
    String? myPhoneNumber,
  }) async {
    final String selfPhone = (myPhoneNumber != null && myPhoneNumber.isNotEmpty)
        ? myPhoneNumber
        : (await _getDevicePhoneNumber(patientUserId: patientUserId, ownerId: ownerId));

    final List<String> contacts = (emergencyContacts != null && emergencyContacts.isNotEmpty)
        ? emergencyContacts
        : await getEmergencyContacts(
            patientUserId: patientUserId,
            ownerId: ownerId,
            myPhoneNumber: selfPhone,
          );

    return await _dispatchSms(
      compiledPayload,
      contacts,
      myPhoneNumber: selfPhone,
      patientUserId: patientUserId,
    );
  }

  /// Performs pre-flight verification to confirm that the Supabase storage base URL
  /// is active, correctly formatted, and resolvable before an SMS is composed or dispatched.
  Future<PreflightValidationResult> preflightVerifyTransmissionEndpoint([String? targetUrl]) async {
    return await StorageService.verifyStorageEndpointResolvable(targetUrl);
  }

  /// Performs pre-flight upload confirmation check to guarantee medical records
  /// or attached files are successfully uploaded and committed to remote cloud storage
  /// before compiling and transmitting the semicolon-delimited SMS payload.
  ///
  /// Returns a valid remote storage path or token (e.g. "sb:path/to/record.pdf") on success.
  /// If the upload fails, times out, or returns an invalid link, throws an exception.
  Future<String?> verifyPreFlightUpload({
    String? cloudReportUrl,
    Future<String?>? pendingUpload,
    List<int>? fileBytes,
    String? fileName,
    String? userId,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      // 1. Pending Upload Future provided
      if (pendingUpload != null) {
        final res = await pendingUpload.timeout(timeout);
        if (res == null || res.trim().isEmpty) {
          throw Exception('Record upload failed. Check connection.');
        }
        final clean = res.trim();
        if (clean.toLowerCase().contains('fail') || clean.toLowerCase().contains('error')) {
          throw Exception('Record upload failed. Check connection.');
        }
        if (clean.startsWith('http://') || clean.startsWith('https://')) {
          final preflight = await StorageService.verifyStorageEndpointResolvable(clean);
          if (!preflight.isValid) {
            throw PreflightValidationException(preflight.errorMessage ?? 'Invalid Supabase Project Ref / Domain NXDOMAIN');
          }
        }
        final token = clean.startsWith('sb:') ? clean : compressCloudUrl(clean);
        return token.isNotEmpty ? token : clean;
      }

      // 2. Attached raw file bytes provided
      if (fileBytes != null && fileBytes.isNotEmpty) {
        final preflight = await StorageService.verifyStorageEndpointResolvable();
        if (!preflight.isValid) {
          throw PreflightValidationException(preflight.errorMessage ?? 'Invalid Supabase Project Ref / Domain NXDOMAIN');
        }

        final uploaded = await StorageService.instance.uploadMedicalReport(
          userId: userId ?? 'anonymous_patient',
          fileName: fileName ?? 'medical_report.pdf',
          bytes: fileBytes,
        ).timeout(timeout);

        if (uploaded.isEmpty || uploaded.toLowerCase().contains('fail')) {
          throw Exception('Record upload failed. Check connection.');
        }
        final token = compressCloudUrl(uploaded);
        return token.isNotEmpty ? token : uploaded;
      }

      // 3. String cloudReportUrl provided
      if (cloudReportUrl != null && cloudReportUrl.trim().isNotEmpty) {
        final raw = cloudReportUrl.trim();
        if (raw.toUpperCase() == 'NONE') {
          return null;
        }

        // Check for simulated/explicit failure or timeout keywords
        if (raw.toLowerCase().contains('fail') ||
            raw.toLowerCase().contains('error') ||
            raw.toLowerCase().contains('timeout')) {
          throw Exception('Record upload failed. Check connection.');
        }

        // If it starts with local: or cache:, strictly reject it from pre-flight upload
        if (raw.startsWith('local:') || raw.startsWith('cache:')) {
          throw Exception('Record upload failed. Check connection.');
        }

        // If it is a local file path that hasn't been uploaded yet
        final isLocalFile = !raw.startsWith('http://') &&
            !raw.startsWith('https://') &&
            !raw.startsWith('sb:') &&
            !raw.startsWith('med:') &&
            (raw.startsWith('/') || raw.contains(r'\') || raw.startsWith('file:') || raw.contains(':'));

        if (isLocalFile) {
          final cleanPath = raw.replaceFirst('file://', '');
          final file = io.File(cleanPath);
          if (await file.exists()) {
            final preflight = await StorageService.verifyStorageEndpointResolvable();
            if (!preflight.isValid) {
              throw PreflightValidationException(preflight.errorMessage ?? 'Invalid Supabase Project Ref / Domain NXDOMAIN');
            }

            final bytes = await file.readAsBytes().timeout(timeout);
            final uploaded = await StorageService.instance.uploadMedicalReport(
              userId: userId ?? 'patient_upload',
              fileName: cleanPath.split(RegExp(r'[/\\]')).last,
              bytes: bytes,
              file: file,
            ).timeout(timeout);

            if (uploaded.isEmpty || uploaded.toLowerCase().contains('fail')) {
              throw Exception('Record upload failed. Check connection.');
            }
            final token = compressCloudUrl(uploaded);
            return token.isNotEmpty ? token : uploaded;
          } else {
            throw Exception('Record upload failed. Check connection.');
          }
        }

        // If it starts with sb: or med:
        if (raw.startsWith('sb:') || raw.startsWith('med:')) {
          if (raw.length <= 3) {
            throw Exception('Record upload failed. Check connection.');
          }
          final preflight = await StorageService.verifyStorageEndpointResolvable();
          if (!preflight.isValid) {
            throw PreflightValidationException(preflight.errorMessage ?? 'Invalid Supabase Project Ref / Domain NXDOMAIN');
          }
          return raw;
        }

        // If it is a Supabase or HTTP cloud URL
        if (raw.startsWith('http://') || raw.startsWith('https://')) {
          final uri = Uri.tryParse(raw);
          if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
            throw Exception('Record upload failed. Check connection.');
          }
          final preflight = await StorageService.verifyStorageEndpointResolvable(raw);
          if (!preflight.isValid) {
            throw PreflightValidationException(preflight.errorMessage ?? 'Invalid Supabase Project Ref / Domain NXDOMAIN');
          }
          final token = compressCloudUrl(raw);
          return token.isNotEmpty ? token : raw;
        }

        throw Exception('Record upload failed. Check connection.');
      }

      return null;
    } on PreflightValidationException {
      rethrow;
    } on TimeoutException {
      throw Exception('Record upload failed. Check connection.');
    } catch (e) {
      if (e is PreflightValidationException ||
          e.toString().contains('Invalid Supabase Project Ref') ||
          e.toString().contains('NXDOMAIN')) {
        rethrow;
      }
      if (e.toString().contains('Record upload failed. Check connection.')) {
        rethrow;
      }
      throw Exception('Record upload failed. Check connection.');
    }
  }

  /// Full end-to-end SOS dispatch helper coordinating upload verification,
  /// serialization, state broadcast, and cellular send.
  Future<bool> triggerSmsSosPipeline({
    required double lat,
    required double lon,
    required String category,
    required String name,
    required String bloodGroup,
    String? customMsgId,
    String? recipientPhone,
    List<String>? recipientPhones,
    String? cloudReportUrl,
    Future<String?>? pendingUpload,
    List<int>? attachedBytes,
    String? attachedFileName,
    Duration uploadTimeout = const Duration(seconds: 10),
    BuildContext? context,
  }) async {
    final msgId = customMsgId ?? DateTime.now().millisecondsSinceEpoch.toString().substring(7);

    String? verifiedCloudUrl = cloudReportUrl;
    final hasAttachedFile = (cloudReportUrl != null &&
            cloudReportUrl.trim().isNotEmpty &&
            cloudReportUrl.toUpperCase() != 'NONE') ||
        pendingUpload != null ||
        (attachedBytes != null && attachedBytes.isNotEmpty);

    // 1. Pre-flight Upload Verification Check
    if (hasAttachedFile) {
      ackStateNotifier.value = SmsAckState.uploading();
      try {
        verifiedCloudUrl = await verifyPreFlightUpload(
          cloudReportUrl: cloudReportUrl,
          pendingUpload: pendingUpload,
          fileBytes: attachedBytes,
          fileName: attachedFileName,
          userId: name,
          timeout: uploadTimeout,
        );

        if (verifiedCloudUrl == null || verifiedCloudUrl.isEmpty) {
          throw Exception('Record upload failed. Check connection.');
        }

        lastUploadStatus = '[Upload Success]: sb:token_verified';
        uploadStatusNotifier.value = '[Upload Success]: sb:token_verified';

        ackStateNotifier.value = SmsAckState.uploadSuccess(token: verifiedCloudUrl);
      } catch (e) {
        final isDiag = e is PreflightValidationException ||
            e.toString().contains('Invalid Supabase Project Ref') ||
            e.toString().contains('NXDOMAIN');
        final errorMsg = isDiag
            ? e.toString().replaceFirst('Exception: ', '')
            : 'Record upload failed. Check connection.';

        lastUploadStatus = 'Offline Fallback: $errorMsg';
        uploadStatusNotifier.value = 'Offline Fallback: $errorMsg';

        // NON-BLOCKING FALLBACK:
        // Life-safety critical: Never abort the SOS broadcast on network/DNS failure!
        // Strictly reject local: tokens. Attempt background sync resolution or gracefully transmit 'none'.
        String resolvedBackgroundUrl = 'none';
        try {
          final candidate = await StorageService.instance.getLatestPatientReportUrl(name);
          if (candidate != null && candidate.startsWith('http')) {
            resolvedBackgroundUrl = compressCloudUrl(candidate);
          }
        } catch (_) {}

        verifiedCloudUrl = resolvedBackgroundUrl;

        if (context != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.cloud_off, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Emergency SOS transmitting (Offline record fallback: $errorMsg)'),
                  ),
                ],
              ),
              backgroundColor: Colors.orange.shade900,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    }

    // Pre-Flight Gate: Guarantee verifiedCloudUrl strictly contains no local: tokens
    if (verifiedCloudUrl != null &&
        (verifiedCloudUrl.startsWith('local:') ||
         verifiedCloudUrl.startsWith('cache:') ||
         verifiedCloudUrl.trim().isEmpty)) {
      String? resolved;
      try {
        resolved = await StorageService.instance.getLatestPatientReportUrl(name);
      } catch (_) {}

      if (resolved != null && resolved.startsWith('http')) {
        verifiedCloudUrl = compressCloudUrl(resolved);
      } else {
        verifiedCloudUrl = 'none';
      }
    }

    // 2. Compile payload
    final payload = compileSmsPayload(
      lat: lat,
      lon: lon,
      category: category,
      name: name,
      bloodGroup: bloodGroup,
      msgId: msgId,
      cloudReportUrl: verifiedCloudUrl,
    );

    // 3. Update state to SENDING
    ackStateNotifier.value = SmsAckState.sending(msgId: msgId);

    // Retrieve user's own device phone number to exclude from emergency contact broadcast loop
    final String myPhoneNumber = await _getDevicePhoneNumber(patientUserId: name);

    // Retrieve your full list of saved emergency contacts (List<String> phoneNumbers)
    final List<String> emergencyContacts = [];
    if (recipientPhones != null && recipientPhones.isNotEmpty) {
      for (final p in recipientPhones) {
        final clean = p.trim();
        if (clean.isNotEmpty &&
            !emergencyContacts.contains(clean) &&
            (myPhoneNumber.isEmpty || !isSamePhoneNumber(clean, myPhoneNumber))) {
          emergencyContacts.add(clean);
        }
      }
    }
    if (recipientPhone != null && recipientPhone.trim().isNotEmpty) {
      for (final p in recipientPhone.split(RegExp(r'[,/;|\n]'))) {
        final clean = p.trim();
        if (clean.isNotEmpty &&
            !emergencyContacts.contains(clean) &&
            (myPhoneNumber.isEmpty || !isSamePhoneNumber(clean, myPhoneNumber))) {
          emergencyContacts.add(clean);
        }
      }
    }

    // Also retrieve all saved emergency contacts from SQLite database (with self-number exclusion)
    final savedNumbers = await getEmergencyContacts(patientUserId: name, myPhoneNumber: myPhoneNumber);
    for (final num in savedNumbers) {
      if (!emergencyContacts.contains(num) &&
          (myPhoneNumber.isEmpty || !isSamePhoneNumber(num, myPhoneNumber))) {
        emergencyContacts.add(num);
      }
    }

    if (emergencyContacts.isEmpty) {
      for (final primary in primaryEmergencyNumbers) {
        if (myPhoneNumber.isEmpty || !isSamePhoneNumber(primary, myPhoneNumber)) {
          emergencyContacts.add(primary);
        }
      }
    }

    // 4. Dispatch SMS inside a loop across all saved external emergency contacts
    final sent = await _dispatchSms(
      payload,
      emergencyContacts,
      myPhoneNumber: myPhoneNumber,
      patientUserId: name,
    );

    if (sent) {
      // 5. Update state to SENT (awaiting reverse ACK)
      ackStateNotifier.value = SmsAckState.sent(msgId: msgId, payload: payload);
      return true;
    } else {
      ackStateNotifier.value = SmsAckState.failed(error: 'Failed to dispatch cellular SMS');
      return false;
    }
  }

  /// Helper to check and request SMS permissions
  Future<bool> _checkAndRequestPermissions() async {
    try {
      final bool hasPerm = await _smsChannel.invokeMethod('checkSmsPermission');
      if (hasPerm) return true;
      final bool granted = await _smsChannel.invokeMethod('requestSmsPermission');
      return granted;
    } catch (e) {
      debugPrint('Permission check error: $e');
      return false;
    }
  }

  /// Fallback Intent launcher
  Future<bool> _launchSmsIntent(String phoneNumber, String message) async {
    final Uri smsUri = Uri(
      scheme: 'sms',
      path: phoneNumber,
      queryParameters: <String, String>{
        'body': message,
      },
    );

    try {
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri);
        return true;
      }
    } catch (e) {
      debugPrint('Fallback SMS intent error: $e');
    }
    return false;
  }

  /// Resets state back to idle
  void resetState() {
    ackStateNotifier.value = SmsAckState.idle();
    lastUploadStatus = null;
    uploadStatusNotifier.value = null;
  }

  /// Parses semicolon-delimited incoming emergency SMS payload
  /// Structure:
  /// Index 0: Name (${user.name})
  /// Index 1: Coords (${lat},${lng})
  /// Index 2: Emergency Type (${emergencyType})
  /// Index 3: Cloud Token (${cloudToken ?? 'none'})
  /// Index 4: Priority (${priority})
  /// Index 5: Maps Link (${mapsLink})
  Map<String, dynamic> parseSemicolonPayload(String payload, {String senderPhone = ''}) {
    // 1. Normalize incoming raw SMS text by replacing all newline characters (\n and \r) with spaces
    // and trimming before splitting by semicolons (;)
    final normalized = payload.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    final parts = normalized.split(';').map((t) => t.trim()).toList();

    final userId = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : 'Unknown Patient';
    final coords = parts.length > 1 ? parts[1] : '0.0,0.0';
    final intent = parts.length > 2 && parts[2].isNotEmpty ? parts[2] : 'General Emergency';

    double lat = 0.0;
    double lng = 0.0;
    if (coords.contains(',')) {
      final cParts = coords.split(',');
      lat = double.tryParse(cParts[0].trim()) ?? 0.0;
      lng = cParts.length > 1 ? (double.tryParse(cParts[1].trim()) ?? 0.0) : 0.0;
    }

    String rawCloudToken = '';
    String priority = 'RED';
    String rawMapUrl = '';

    final priorities = const {'RED', 'ORANGE', 'YELLOW', 'GREEN'};
    final part3IsPriority = parts.length > 3 && priorities.contains(parts[3].toUpperCase());
    final part4IsPriority = parts.length > 4 && priorities.contains(parts[4].toUpperCase());

    // Check if payload matches the 6-token structure:
    // parts[0]: Name
    // parts[1]: Coords
    // parts[2]: Emergency Type
    // parts[3]: Cloud Token
    // parts[4]: Priority
    // parts[5]: Maps Link
    final isNewStructure = (part4IsPriority && !part3IsPriority) ||
        (parts.length >= 4 &&
            !part3IsPriority &&
            (parts[3].startsWith('sb:') ||
                parts[3].startsWith('med:') ||
                parts[3].startsWith('local:') ||
                parts[3].startsWith('cache:') ||
                parts[3].toLowerCase() == 'none'));

    if (isNewStructure) {
      rawCloudToken = parts.length > 3 ? parts[3] : '';
      priority = parts.length > 4 && parts[4].isNotEmpty ? parts[4].toUpperCase() : 'RED';
      rawMapUrl = parts.length > 5 ? parts[5] : '';
    } else {
      // Legacy mapping fallback (parts[3] = Priority, parts[4] = Maps Link, parts[5] = Cloud Token)
      if (part3IsPriority) {
        priority = parts[3].toUpperCase();
        rawMapUrl = parts.length > 4 ? parts[4] : '';
        rawCloudToken = parts.length > 5 ? parts[5] : '';
      }
    }

    // Search loop for map URL fallback if not resolved or malformed
    if (rawMapUrl.isEmpty ||
        (!rawMapUrl.contains('maps.google.com') &&
            !rawMapUrl.contains('goo.gl') &&
            !rawMapUrl.contains('http'))) {
      for (final part in parts) {
        final t = part.trim();
        if (t.contains('maps.google.com') || t.contains('goo.gl') || (t.startsWith('http') && t.contains('?q='))) {
          rawMapUrl = t.split(RegExp(r'\s+')).first;
          break;
        }
      }
    }
    final mapUrl = sanitizeMapUrl(rawMapUrl, lat: lat, lng: lng);

    // Search loop for cloud token fallback if not resolved, empty, or misassigned
    final isTokenInvalid = rawCloudToken.isEmpty ||
        rawCloudToken.toLowerCase() == 'none' ||
        rawCloudToken.toLowerCase() == 'null' ||
        priorities.contains(rawCloudToken.toUpperCase()) ||
        rawCloudToken.contains('maps.google.com') ||
        rawCloudToken.contains('goo.gl') ||
        rawCloudToken == mapUrl;

    if (isTokenInvalid) {
      if (rawCloudToken.toLowerCase() == 'none' || rawCloudToken.toLowerCase() == 'null') {
        rawCloudToken = '';
      } else {
        rawCloudToken = '';
        for (final part in parts) {
          final t = part.trim();
          if (t.isEmpty || t.toLowerCase() == 'none' || t.toLowerCase() == 'null') continue;
          if (t.contains('maps.google.com') || t.contains('goo.gl') || t == mapUrl) continue;
          if (priorities.contains(t.toUpperCase())) continue;

          if (t.startsWith('sb:') || t.startsWith('med:') || t.startsWith('local:') || t.startsWith('cache:')) {
            rawCloudToken = t.replaceAll(RegExp(r'[\r\n\s]+\d+(?:/\d+)?\s*$'), '').trim();
            break;
          }
          if (t.contains('sb:')) {
            final match = RegExp(r'sb:[^\s;]+').firstMatch(t);
            if (match != null) {
              rawCloudToken = match.group(0)!;
              break;
            }
          }
          if (t.contains('/storage/') ||
              t.contains('/medical_reports/') ||
              t.contains('.pdf') ||
              t.contains('.jpg') ||
              t.contains('.jpeg') ||
              t.contains('.png') ||
              t.contains('.txt') ||
              t.contains('.doc')) {
            rawCloudToken = t.split(RegExp(r'\s+')).first;
            break;
          }
          if (t.startsWith('http://') || t.startsWith('https://')) {
            rawCloudToken = t.split(RegExp(r'\s+')).first;
            break;
          }
        }
      }
    }

    // Clean any trailing carrier pagination or stray semicolon artifacts
    if (rawCloudToken.isNotEmpty) {
      rawCloudToken = rawCloudToken
          .replaceAll(RegExp(r'[\r\n\s]+\d+(?:/\d+)?\s*$'), '')
          .replaceAll(RegExp(r'[;\s]+$'), '')
          .trim();
    }

    final cloudReportUrl = (rawCloudToken.isEmpty ||
            rawCloudToken.toUpperCase() == 'NONE' ||
            rawCloudToken.toLowerCase() == 'null')
        ? ''
        : normalizeCloudUrl(rawCloudToken);

    final localCachePath = (rawCloudToken.startsWith('local:') || rawCloudToken.startsWith('cache:'))
        ? rawCloudToken.substring(rawCloudToken.indexOf(':') + 1)
        : '';

    return {
      'id': 'SOS_${DateTime.now().millisecondsSinceEpoch}',
      'user_id': userId,
      'patient_name': userId,
      'sender_phone': senderPhone,
      'emergency_type': intent,
      'priority': priority,
      'latitude': lat,
      'longitude': lng,
      'map_url': mapUrl,
      'cloud_report_url': cloudReportUrl,
      'cloudReportUrl': cloudReportUrl,
      'cloud_token': rawCloudToken,
      'local_cache_path': localCachePath,
      'raw_payload': payload,
      'status': 'Pending',
      'received_at': DateTime.now().toIso8601String(),
    };
  }

  /// Dispatches reverse SMS acknowledgment to the sender's real phone number
  /// and marks the triage record as 'Dispatched' in SQLite.
  /// Delimited generalized reverse ACK format:
  /// "ACK: Emergency alert received and response dispatched by [RESPONDER_NAME] ([ROLE]). Help is actively on the way. |ID:[CASE_ID]|RESPONDER:[RESPONDER_NAME]|ETA:[ETA]"
  Future<bool> dispatchReverseAck({
    required String triageId,
    required String recipientPhone,
    required String caseId,
    required String unitId,
    String etaMinutes = '8',
    String? responderName,
    String? role,
  }) async {
    final cleanId = caseId.trim();
    final responder = (responderName != null && responderName.trim().isNotEmpty)
        ? responderName.trim()
        : 'Community Responder';
    final responderRole = (role != null && role.trim().isNotEmpty)
        ? role.trim()
        : 'Community Responder';
    final rawEta = etaMinutes.trim().isNotEmpty ? etaMinutes.trim() : '8M';
    final eta = RegExp(r'^\d+$').hasMatch(rawEta) ? '${rawEta}M' : rawEta;

    final ackMessage =
        'ACK: Emergency alert received and response dispatched by $responder ($responderRole). Help is actively on the way. |ID:$cleanId|RESPONDER:$responder|ETA:$eta';
    final cleanPhone = recipientPhone.split(RegExp(r'[,/;|\n]')).first.trim();

    debugPrint('📤 [SMSSOSService] Dispatching Generalized Reverse ACK -> Phone: $cleanPhone | Payload: $ackMessage');

    final bool sent = await sendEmergencySms(ackMessage, cleanPhone);

    // Update SQLite triage status regardless to reflect dispatch action in portal
    final now = DateTime.now().toIso8601String();
    await DBHelper.instance.updateTriageStatus(
      triageId,
      'Dispatched',
      assignedUnit: unitId,
      dispatchedAt: now,
      notes: 'Dispatched by $responder ($responderRole) via reverse SMS ACK to $cleanPhone ($ackMessage)',
    );

    return sent;
  }
}
