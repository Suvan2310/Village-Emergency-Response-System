import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../database/db_helper.dart';
import 'gemini_chat_service.dart';

/// SMS-Bridge AI Relay Protocol Model
class RelayRequest {
  final String id;
  final String query;
  final String peerPhone;
  final String status; // 'PENDING', 'ANSWERED', 'FAILED'
  final int timestamp;
  final String? responseText;
  final int? answeredAt;
  final String senderId;

  RelayRequest({
    required this.id,
    required this.query,
    required this.peerPhone,
    required this.status,
    required this.timestamp,
    this.responseText,
    this.answeredAt,
    this.senderId = 'Patient',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'query': query,
        'peer_phone': peerPhone,
        'status': status,
        'timestamp': timestamp,
        'response_text': responseText,
        'answered_at': answeredAt,
      };

  factory RelayRequest.fromMap(Map<String, dynamic> map) => RelayRequest(
        id: map['id'],
        query: map['query'],
        peerPhone: map['peer_phone'] ?? '',
        status: map['status'] ?? 'PENDING',
        timestamp: map['timestamp'] ?? 0,
        responseText: map['response_text'],
        answeredAt: map['answered_at'],
        senderId: 'Patient',
      );
}

/// Inbound peer consultation query model
class InboundRelayQuery {
  final String id;
  final String query;
  final String senderPhone;
  final String senderName;
  final int timestamp;

  InboundRelayQuery({
    required this.id,
    required this.query,
    required this.senderPhone,
    required this.senderName,
    required this.timestamp,
  });
}

/// Service providing direct phone-to-phone SMS bridging for AI medical queries
class SmsBridgeRelayService {
  static final SmsBridgeRelayService instance = SmsBridgeRelayService._internal();

  SmsBridgeRelayService._internal() {
    _initNativeChannelListener();
  }

  static const String protocolReqTag = 'MED_RELAY_REQ:';
  static const String protocolRespTag = 'MED_RELAY_RESP:';

  static const MethodChannel _smsChannel = MethodChannel('com.smart_rural.emergency/sms');

  static const String loadingPreviewText = 'Querying Gemini API...';

  static final Set<String> invalidDispatchStrings = {
    loadingPreviewText.toLowerCase(),
    'querying gemini api...',
    'querying gemini ai...',
    'loading...',
    'please wait...',
    'fetching response...',
    're-query gemini ai',
    'medical advice to send back via sms...',
    'medical response preview (review or edit before sms relay):',
    'response preview (review or edit before sms relay):',
  };

  final Set<String> _processedReqIds = <String>{};
  final Set<String> _respondedReqIds = <String>{};

  bool markRequestProcessed(String id) {
    if (id.isEmpty) return false;
    return _processedReqIds.add(id.trim());
  }

  bool isRequestProcessed(String id) {
    return _processedReqIds.contains(id.trim());
  }

  bool markRequestResponded(String id) {
    if (id.isEmpty) return false;
    return _respondedReqIds.add(id.trim());
  }

  bool isRequestResponded(String id) {
    return _respondedReqIds.contains(id.trim());
  }

  void resetTracking() {
    _processedReqIds.clear();
    _respondedReqIds.clear();
  }

  bool isValidAdvice(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 2) return false;
    final lower = trimmed.toLowerCase();
    for (final invalid in invalidDispatchStrings) {
      if (lower == invalid || lower.startsWith(invalid)) return false;
    }
    return true;
  }

  /// Notifier for patient's device when a peer response arrives via SMS
  final ValueNotifier<Map<String, dynamic>?> latestRelayResponseNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);

  /// Notifier for peer's device when an inbound consultation request arrives via SMS
  final ValueNotifier<InboundRelayQuery?> latestInboundQueryNotifier =
      ValueNotifier<InboundRelayQuery?>(null);

  bool get _isTest =>
      !kIsWeb &&
      (io.Platform.resolvedExecutable.contains('flutter_tester') ||
          io.Platform.environment.containsKey('FLUTTER_TEST'));

  void _initNativeChannelListener() {
    if (_isTest) return;

    _smsChannel.setMethodCallHandler((call) async {
      try {
        if (call.method == 'onSmsRelayResponseReceived') {
          final data = Map<String, dynamic>.from(call.arguments as Map);
          await handleInboundRelayResponse(data);
        } else if (call.method == 'onSmsRelayRequestReceived') {
          final data = Map<String, dynamic>.from(call.arguments as Map);
          handleInboundRelayRequest(data);
        }
      } catch (e) {
        debugPrint('⚠️ [SmsBridgeRelay] MethodCallHandler error: $e');
      }
    });
  }

  // =========================================================================
  // 1. PROTOCOL SERIALIZATION & PARSING
  // =========================================================================

  /// Packages patient query into structured protocol payload
  String packageRequestPayload({
    required String id,
    required String query,
    int? timestamp,
    String senderId = 'Patient',
  }) {
    final t = timestamp ?? DateTime.now().millisecondsSinceEpoch;
    final jsonObj = {
      'id': id,
      'q': query,
      't': t,
      's': senderId,
    };
    return '$protocolReqTag${jsonEncode(jsonObj)}';
  }

  /// Parses an incoming MED_RELAY_REQ SMS payload
  Map<String, dynamic>? parseRequestPayload(String rawBody, [String senderPhone = '']) {
    if (!rawBody.contains(protocolReqTag)) return null;

    final jsonPart = rawBody.substring(rawBody.indexOf(protocolReqTag) + protocolReqTag.length).trim();
    try {
      final decoded = jsonDecode(jsonPart) as Map<String, dynamic>;
      return {
        'id': decoded['id']?.toString() ?? '',
        'query': decoded['q']?.toString() ?? '',
        'timestamp': decoded['t'] is int ? decoded['t'] : int.tryParse(decoded['t']?.toString() ?? '') ?? DateTime.now().millisecondsSinceEpoch,
        'senderId': decoded['s']?.toString() ?? 'Patient',
        'senderPhone': senderPhone,
      };
    } catch (_) {
      // Fallback delimited parser: MED_RELAY_REQ:[ID]:[QUERY]:[SENDER]
      final parts = jsonPart.split(':');
      if (parts.isNotEmpty) {
        return {
          'id': parts[0].trim(),
          'query': parts.length > 1 ? parts[1].trim() : jsonPart,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'senderId': parts.length > 2 ? parts[2].trim() : 'Patient',
          'senderPhone': senderPhone,
        };
      }
    }
    return null;
  }

  /// Packages peer response into structured protocol payload
  String packageResponsePayload({
    required String id,
    required String approvedText,
  }) {
    return '$protocolRespTag$id:$approvedText';
  }

  /// Parses an incoming MED_RELAY_RESP SMS payload
  Map<String, dynamic>? parseResponsePayload(String rawBody, {String senderPhone = ''}) {
    if (!rawBody.contains(protocolRespTag)) return null;

    final content = rawBody.substring(rawBody.indexOf(protocolRespTag) + protocolRespTag.length).trim();
    final firstColon = content.indexOf(':');
    if (firstColon != -1) {
      final id = content.substring(0, firstColon).trim();
      final text = content.substring(firstColon + 1).trim();
      return {
        'id': id,
        'approvedText': text,
        'senderPhone': senderPhone,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
    }
    return null;
  }

  /// Dispatches an offline query to a saved peer contact via SMS-Bridge
  Future<RelayRequest> sendRelayRequest({
    required String query,
    required String peerPhone,
    String senderId = 'Patient',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final reqId = 'REQ_${now.toRadixString(16).toUpperCase()}';

    final payload = packageRequestPayload(
      id: reqId,
      query: query,
      timestamp: now,
      senderId: senderId,
    );

    // Save to local SQLite database table
    final requestRecord = RelayRequest(
      id: reqId,
      query: query,
      peerPhone: peerPhone,
      status: 'PENDING',
      timestamp: now,
      senderId: senderId,
    );

    await DBHelper.instance.saveRelayRequest(requestRecord.toMap());

    // Send SMS via Android telephony
    if (!_isTest) {
      try {
        await _smsChannel.invokeMethod('sendSMS', {
          'phone': peerPhone,
          'message': payload,
        });
        debugPrint('🚀 [SmsBridgeRelay] Dispatched SMS relay request $reqId to $peerPhone');
      } catch (e) {
        debugPrint('⚠️ [SmsBridgeRelay] Native SMS dispatch notice: $e');
      }
    }

    return requestRecord;
  }

  /// Calls Google Gemini API directly via GeminiChatService
  Future<String> queryGeminiAI(String patientQuery) async {
    return GeminiChatService.instance.queryGeminiAI(patientQuery);
  }

  String generateIntelligentFallback(String query) {
    return GeminiChatService.instance.generateIntelligentFallback(query);
  }

  /// Sends the peer-approved response back to the patient via SMS
  Future<bool> sendRelayResponse({
    required String reqId,
    required String patientPhone,
    required String approvedText,
  }) async {
    // 1. Strict validation guard: Prevent empty or default string dispatches
    if (!isValidAdvice(approvedText)) {
      debugPrint('⚠️ [SmsBridgeRelay] Refusing to dispatch empty, loading, or placeholder response for $reqId');
      return false;
    }

    // 2. Exactly-once response guard: Prevent duplicate SMS replies
    if (!markRequestResponded(reqId)) {
      debugPrint('⚠️ [SmsBridgeRelay] Request $reqId has already been responded to. Blocking duplicate SMS dispatch.');
      return true;
    }

    final payload = packageResponsePayload(id: reqId, approvedText: approvedText);

    if (!_isTest) {
      try {
        await _smsChannel.invokeMethod('sendSMS', {
          'phone': patientPhone,
          'message': payload,
        });
        debugPrint('🚀 [SmsBridgeRelay] Dispatched approved response for $reqId back to $patientPhone');
        return true;
      } catch (e) {
        debugPrint('⚠️ [SmsBridgeRelay] Native SMS response dispatch failed: $e');
        return false;
      }
    }
    return true;
  }

  // =========================================================================
  // 2. INBOUND EVENT HANDLERS
  // =========================================================================

  /// Handles incoming peer consultation request on receiver's device
  void handleInboundRelayRequest(Map<String, dynamic> data) {
    final rawPayload = data['rawPayload']?.toString() ?? data['body']?.toString() ?? '';
    final senderPhone = data['senderPhone']?.toString() ?? data['sender']?.toString() ?? '';

    final parsed = parseRequestPayload(rawPayload, senderPhone);
    final String id = parsed?['id'] ?? data['id']?.toString() ?? 'REQ_${DateTime.now().millisecondsSinceEpoch}';
    final String q = parsed?['query'] ?? data['query']?.toString() ?? '';
    final String sender = parsed?['senderId'] ?? data['senderName']?.toString() ?? 'Offline Patient';
    final int ts = parsed?['timestamp'] ?? (data['timestamp'] is int ? data['timestamp'] as int : DateTime.now().millisecondsSinceEpoch);
    final String phone = (parsed?['senderPhone'] != null && parsed!['senderPhone'].toString().isNotEmpty)
        ? parsed['senderPhone'].toString()
        : senderPhone;

    // Atomic duplicate check: ensure each unique incoming request ID is processed EXACTLY ONCE
    if (id.isNotEmpty && !markRequestProcessed(id)) {
      debugPrint('⚠️ [SmsBridgeRelay] Duplicate incoming request $id detected. Dropping to prevent double processing.');
      return;
    }

    if (q.isNotEmpty) {
      final inbound = InboundRelayQuery(
        id: id,
        query: q,
        senderPhone: phone,
        senderName: sender,
        timestamp: ts,
      );
      latestInboundQueryNotifier.value = inbound;
    }
  }

  /// Handles incoming peer consultation response on patient's device
  Future<void> handleInboundRelayResponse(Map<String, dynamic> data) async {
    final rawPayload = data['rawPayload']?.toString() ?? data['body']?.toString() ?? '';
    final senderPhone = data['senderPhone']?.toString() ?? data['sender']?.toString() ?? '';

    final parsed = parseResponsePayload(rawPayload, senderPhone: senderPhone);
    final String reqId = parsed?['id'] ?? data['id']?.toString() ?? '';
    final String approvedText = parsed?['approvedText'] ?? data['approvedText']?.toString() ?? '';

    if (reqId.isNotEmpty && approvedText.isNotEmpty) {
      // Update SQLite database
      await DBHelper.instance.updateRelayResponse(reqId, approvedText);

      // Notify UI
      latestRelayResponseNotifier.value = {
        'id': reqId,
        'approvedText': approvedText,
        'senderPhone': senderPhone,
        'timestamp': parsed?['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
      };
    }
  }
}
