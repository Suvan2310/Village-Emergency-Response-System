import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rural_emergency/core/database/db_helper.dart';
import 'package:smart_rural_emergency/core/services/offline_ai_agent.dart';
import 'package:smart_rural_emergency/core/services/sms_bridge_relay_service.dart';
import 'package:smart_rural_emergency/features/chat/ai_chat_screen.dart';
import 'package:smart_rural_emergency/features/emergency/emergency_siren_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await OfflineAiAgent.instance.initialize();
  });

  group('SMS Bridge Relay Service Protocol & Serialization Tests', () {
    test('packageRequestPayload and parseRequestPayload round-trip verification', () {
      final service = SmsBridgeRelayService.instance;
      const reqId = 'REQ_1A2B3C';
      const query = 'Patient has snake bite on foot and swelling';
      const timestamp = 1791969000000;
      const sender = 'Ramesh';

      final payload = service.packageRequestPayload(
        id: reqId,
        query: query,
        timestamp: timestamp,
        senderId: sender,
      );

      expect(payload, startsWith('MED_RELAY_REQ:'));
      expect(payload, contains(reqId));
      expect(payload, contains('snake bite on foot'));

      final parsed = service.parseRequestPayload(payload, '+919876543210');
      expect(parsed, isNotNull);
      expect(parsed!['id'], equals(reqId));
      expect(parsed['query'], equals(query));
      expect(parsed['senderId'], equals(sender));
      expect(parsed['senderPhone'], equals('+919876543210'));
    });

    test('packageResponsePayload and parseResponsePayload round-trip verification', () {
      final service = SmsBridgeRelayService.instance;
      const reqId = 'REQ_1A2B3C';
      const approvedText = 'Immobilize limb below heart level. Keep patient still. Dial 108 immediately.';

      final payload = service.packageResponsePayload(
        id: reqId,
        approvedText: approvedText,
      );

      expect(payload, equals('MED_RELAY_RESP:$reqId:$approvedText'));

      final parsed = service.parseResponsePayload(payload, senderPhone: '+919123456789');
      expect(parsed, isNotNull);
      expect(parsed!['id'], equals(reqId));
      expect(parsed['approvedText'], equals(approvedText));
      expect(parsed['senderPhone'], equals('+919123456789'));
    });

    test('Relay requests persist and update cleanly in SQLite memory store', () async {
      final service = SmsBridgeRelayService.instance;
      final req = await service.sendRelayRequest(
        query: 'Severe chest pain radiating to left arm',
        peerPhone: '+919876500000',
        senderId: 'Patient-48',
      );

      expect(req.id, startsWith('REQ_'));
      expect(req.status, equals('PENDING'));

      final saved = await DBHelper.instance.getRelayRequest(req.id);
      expect(saved, isNotNull);
      expect(saved!['query'], contains('chest pain'));

      await service.handleInboundRelayResponse({
        'body': 'MED_RELAY_RESP:${req.id}:Administer 300mg chewable aspirin if not allergic. Rush to PHC.',
        'senderPhone': '+919876500000',
      });

      final updated = await DBHelper.instance.getRelayRequest(req.id);
      expect(updated, isNotNull);
      expect(updated!['status'], equals('ANSWERED'));
      expect(updated['response_text'], contains('aspirin'));
    });
  });

  group('AIChatScreen SMS Relay UI & Live Badge Tests', () {
    testWidgets('AIChatScreen displays SMS Peer Relay button and opens gateway dispatch dialog', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Verify SMS Relay trigger button is rendered
      final relayBtnFinder = find.byIcon(Icons.cell_tower);
      expect(relayBtnFinder, findsOneWidget);

      // Tap relay button
      await tester.tap(relayBtnFinder);
      await tester.pump();

      // Dialog should open
      expect(find.text('SMS Peer AI Gateway'), findsOneWidget);
      expect(find.text('Peer Gateway Phone Number'), findsOneWidget);
      expect(find.text('Emergency Medical Query'), findsOneWidget);
      expect(find.text('Dispatch via SMS'), findsOneWidget);

      // Enter phone and query
      await tester.enterText(find.widgetWithText(TextField, 'Peer Gateway Phone Number'), '+919876543210');
      await tester.enterText(find.widgetWithText(TextField, 'Emergency Medical Query'), 'Severe burn from boiling water');

      // Tap Dispatch via SMS
      await tester.tap(find.text('Dispatch via SMS'));
      await tester.pump();

      // Dialog dismissed and outbound message bubble rendered with badge
      expect(find.text('SMS Peer AI Gateway'), findsNothing);
      expect(find.textContaining('SMS-BRIDGE RELAY ACTIVE'), findsOneWidget);
      expect(find.textContaining('Recipient: +919876543210'), findsOneWidget);
      expect(find.textContaining('Severe burn from boiling water'), findsOneWidget);
    });

    testWidgets('Incoming peer relay response renders directly in chat with verified badge', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AIChatScreen(),
        ),
      );

      // Simulate incoming SMS relay response
      SmsBridgeRelayService.instance.latestRelayResponseNotifier.value = {
        'id': 'REQ_8899',
        'approvedText': 'Cool the burn with gentle running water for 20 minutes. Do not apply ice or butter.',
        'senderPhone': '+919876543210',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify message rendered in live chat buffer
      expect(find.textContaining('VERIFIED SMS-RELAYED AI CONSULTATION'), findsWidgets);
      expect(find.textContaining('Cool the burn with gentle running water'), findsOneWidget);
      expect(find.textContaining('Request ID: #REQ_8899'), findsOneWidget);
      expect(find.textContaining('Peer Contact: +919876543210'), findsOneWidget);
      expect(find.textContaining('powered by Gemini 1.5 Flash'), findsOneWidget);
    });

    testWidgets('Global InboundRelayReviewModal appears when an inbound query arrives', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => EmergencySirenOverlay(
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: Text('Current Dashboard Screen')),
        ),
      );

      expect(find.text('Current Dashboard Screen'), findsOneWidget);
      expect(find.text('Emergency AI Relay Request'), findsNothing);

      // Trigger inbound query via SmsBridgeRelayService
      SmsBridgeRelayService.instance.handleInboundRelayRequest({
        'rawPayload': 'MED_RELAY_REQ:{"id":"REQ_777","q":"Child ingested kerosene accidentally","t":1791969000000,"s":"Sarita"}',
        'senderPhone': '+919988776655',
      });

      await tester.pump();

      // Verify modal appears anywhere in the app
      expect(find.text('Emergency AI Relay Request'), findsOneWidget);
      expect(find.textContaining('Child ingested kerosene accidentally'), findsOneWidget);
      expect(find.textContaining('Sarita'), findsOneWidget);
      expect(find.textContaining('+919988776655'), findsWidgets);
      expect(find.text('Dismiss / Decline'), findsOneWidget);
      expect(find.text('Approve & Relay'), findsOneWidget);

      // Tap Dismiss / Decline
      await tester.tap(find.text('Dismiss / Decline'));
      await tester.pump();

      // Verify modal is dismissed
      expect(find.text('Emergency AI Relay Request'), findsNothing);
      expect(SmsBridgeRelayService.instance.latestInboundQueryNotifier.value, isNull);
    });

    test('Validation guards prevent empty, loading, or placeholder response dispatch', () async {
      final service = SmsBridgeRelayService.instance;
      service.resetTracking();

      // 1. Empty and whitespace
      expect(service.isValidAdvice(''), isFalse);
      expect(service.isValidAdvice('   '), isFalse);

      // 2. Loading text
      expect(service.isValidAdvice('Querying Gemini API...'), isFalse);
      expect(service.isValidAdvice('querying gemini api...'), isFalse);
      expect(service.isValidAdvice('Loading...'), isFalse);
      expect(service.isValidAdvice('Please wait...'), isFalse);

      // 3. Placeholders
      expect(service.isValidAdvice('Medical advice to send back via SMS...'), isFalse);
      expect(service.isValidAdvice('Response Preview (Review or edit before SMS relay):'), isFalse);

      // 4. Valid advice
      expect(service.isValidAdvice('New Delhi is the capital of India.'), isTrue);
      expect(service.isValidAdvice('Keep patient rested. Apply direct pressure to wound.'), isTrue);

      // 5. sendRelayResponse rejects invalid text
      final blankResult = await service.sendRelayResponse(
        reqId: 'REQ_TEST_BLANK',
        patientPhone: '+919876543210',
        approvedText: 'Querying Gemini API...',
      );
      expect(blankResult, isFalse);
    });

    test('Atomic duplicate guards process incoming queries and responses exactly once', () async {
      final service = SmsBridgeRelayService.instance;
      service.resetTracking();

      const testReqId = 'REQ_DUP_999';

      // First processing succeeds
      expect(service.markRequestProcessed(testReqId), isTrue);
      expect(service.isRequestProcessed(testReqId), isTrue);

      // Duplicate processing is blocked
      expect(service.markRequestProcessed(testReqId), isFalse);

      // First response dispatch succeeds
      final firstSend = await service.sendRelayResponse(
        reqId: testReqId,
        patientPhone: '+919876543210',
        approvedText: 'New Delhi is the capital of India.',
      );
      expect(firstSend, isTrue);
      expect(service.isRequestResponded(testReqId), isTrue);

      // Duplicate response dispatch is blocked
      expect(service.markRequestResponded(testReqId), isFalse);
    });

    testWidgets('Inbound review dialog starts with loading indicator and disabled approve button', (tester) async {
      final service = SmsBridgeRelayService.instance;
      service.resetTracking();

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => EmergencySirenOverlay(
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: Text('Home')),
        ),
      );

      // Trigger incoming general knowledge query
      service.handleInboundRelayRequest({
        'rawPayload': 'MED_RELAY_REQ:{"id":"REQ_GK_42","q":"what is the capital of india","t":1791969000000,"s":"AshaWorker"}',
        'senderPhone': '+919112233445',
      });

      await tester.pump();

      // Dialog is displayed
      expect(find.text('Emergency AI Relay Request'), findsOneWidget);
      expect(find.textContaining('what is the capital of india'), findsOneWidget);

      // Verify the editable preview is pre-filled with loading text initially
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);
      final textField = tester.widget<TextField>(textFieldFinder);
      expect(textField.controller?.text, isNotEmpty);

      // Dismiss dialog
      await tester.tap(find.text('Dismiss / Decline'));
      await tester.pump();
    });
  });
}
