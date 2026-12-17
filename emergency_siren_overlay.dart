import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/emergency_alarm_service.dart';
import '../../core/services/sms_bridge_relay_service.dart';
import '../../core/services/sms_sos_service.dart';
import '../hospital/hospital_responder_portal.dart';

/// Global overlay widget that listens to EmergencyAlarmService and renders
/// a persistent, high-visibility flashing siren alert dialog across any screen.
class EmergencySirenOverlay extends StatefulWidget {
  final Widget child;

  const EmergencySirenOverlay({super.key, required this.child});

  @override
  State<EmergencySirenOverlay> createState() => _EmergencySirenOverlayState();
}

class _EmergencySirenOverlayState extends State<EmergencySirenOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _glowAnimation = Tween<double>(begin: 0.2, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    EmergencyAlarmService.instance.activeEmergencyAlertNotifier.addListener(_onAlertChanged);
    if (EmergencyAlarmService.instance.isAlarmActive) {
      _pulseController.repeat(reverse: true);
    }
  }

  void _onAlertChanged() {
    if (!mounted) return;
    if (EmergencyAlarmService.instance.isAlarmActive) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.reset();
      }
    }
  }

  @override
  void dispose() {
    EmergencyAlarmService.instance.activeEmergencyAlertNotifier.removeListener(_onAlertChanged);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: EmergencyAlarmService.instance.activeEmergencyAlertNotifier,
          builder: (context, activeAlert, _) {
            if (activeAlert == null) return const SizedBox.shrink();

            return AnimatedBuilder(
              animation: _glowAnimation,
              builder: (context, _) {
                return _buildFlashingSirenModal(context, activeAlert);
              },
            );
          },
        ),
        ValueListenableBuilder<InboundRelayQuery?>(
          valueListenable: SmsBridgeRelayService.instance.latestInboundQueryNotifier,
          builder: (context, inboundQuery, _) {
            if (inboundQuery == null) return const SizedBox.shrink();

            return InboundRelayReviewModal(
              query: inboundQuery,
              onDismiss: () {
                SmsBridgeRelayService.instance.latestInboundQueryNotifier.value = null;
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildFlashingSirenModal(BuildContext context, Map<String, dynamic> alert) {
    final priority = alert['priority']?.toString().toUpperCase() ?? 'RED';
    final patient = alert['patient_name']?.toString() ?? alert['user_id']?.toString() ?? 'Unknown Patient';
    final emergency = alert['emergency_type']?.toString() ?? 'Critical Emergency';
    final senderPhone = alert['sender_phone']?.toString() ?? 'Emergency Radio';
    final mapUrl = alert['map_url']?.toString() ?? '';
    final lat = (alert['latitude'] is num) ? (alert['latitude'] as num).toDouble() : 0.0;
    final lng = (alert['longitude'] is num) ? (alert['longitude'] as num).toDouble() : 0.0;

    final Color priorityColor = (priority == 'RED')
        ? const Color(0xFFD32F2F)
        : (priority == 'ORANGE')
            ? const Color(0xFFF57C00)
            : (priority == 'YELLOW')
                ? const Color(0xFFFBC02D)
                : const Color(0xFF388E3C);

    final glowVal = _glowAnimation.value;
    final backgroundColor = Colors.black.withOpacity(0.85);

    return Theme(
      data: Theme.of(context).copyWith(splashFactory: InkRipple.splashFactory),
      child: Material(
      color: backgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E24),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: priorityColor.withOpacity(glowVal),
                  width: 3.5 + (glowVal * 2.5),
                ),
                boxShadow: [
                  BoxShadow(
                    color: priorityColor.withOpacity(0.6 * glowVal),
                    blurRadius: 24 * glowVal,
                    spreadRadius: 4 * glowVal,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Strobing Header
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                    decoration: BoxDecoration(
                      color: priorityColor.withOpacity(0.25 + (0.25 * glowVal)),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.warning_rounded,
                          color: priorityColor,
                          size: 24 + (3 * glowVal),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '🚨 INCOMING $priority SOS ALERT',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              letterSpacing: 0.8,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Patient & Emergency Type
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: priorityColor.withOpacity(0.15),
                                shape: BoxShape.circle,
                                border: Border.all(color: priorityColor),
                              ),
                              child: Icon(Icons.person_pin, color: priorityColor, size: 30),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    patient,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    emergency,
                                    style: TextStyle(
                                      color: priorityColor,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Sender: $senderPhone',
                                    style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        const Divider(color: Colors.white24, height: 1),
                        const SizedBox(height: 16),

                        // Coordinates & Map Link
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.location_on, color: Colors.cyanAccent, size: 18),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'GPS Telemetry Coordinates',
                                    style: TextStyle(
                                      color: Colors.cyanAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Lat: ${lat.toStringAsFixed(5)}, Lng: ${lng.toStringAsFixed(5)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                ),
                              ),
                              if (mapUrl.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                InkWell(
                                  onTap: () async {
                                    final uriString = SMSSOSService.sanitizeMapUrl(mapUrl);
                                    final uri = Uri.parse(uriString);
                                    if (await canLaunchUrl(uri)) {
                                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.cyan.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.cyanAccent.withOpacity(0.5)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.map, color: Colors.cyanAccent, size: 16),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            mapUrl,
                                            style: const TextStyle(
                                              color: Colors.cyanAccent,
                                              fontSize: 12,
                                              decoration: TextDecoration.underline,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Action Buttons
                        Row(
                          children: [
                            // Mute Audio & Vibration Button
                            Expanded(
                              flex: 2,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  EmergencyAlarmService.instance.silenceAlarm();
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white70,
                                  side: const BorderSide(color: Colors.white24),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.volume_off, size: 18),
                                label: const Text('Mute Siren', style: TextStyle(fontSize: 13)),
                              ),
                            ),
                            const SizedBox(width: 10),

                            // Acknowledge & Open Triage Button
                            Expanded(
                              flex: 3,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  await EmergencyAlarmService.instance.acknowledgeAlarm();
                                  if (context.mounted) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const HospitalResponderPortal(
                                          responderStaffId: 'RESPONDER-EMERG',
                                          responderName: 'First Responder',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: priorityColor,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  elevation: 6,
                                ),
                                icon: const Icon(Icons.local_hospital, size: 18),
                                label: const Text(
                                  'Acknowledge & Triage',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  }
}

/// Global Pop-Up Review and Approval Modal for Inbound Peer AI Relays
class InboundRelayReviewModal extends StatefulWidget {
  final InboundRelayQuery query;
  final VoidCallback onDismiss;

  const InboundRelayReviewModal({
    super.key,
    required this.query,
    required this.onDismiss,
  });

  @override
  State<InboundRelayReviewModal> createState() => _InboundRelayReviewModalState();
}

class _InboundRelayReviewModalState extends State<InboundRelayReviewModal> {
  final TextEditingController _adviceController = TextEditingController();
  bool _isFetching = true;
  String _statusMessage = 'Querying Gemini API...';
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _adviceController.text = SmsBridgeRelayService.loadingPreviewText;
    _adviceController.addListener(_onTextChanged);
    _fetchGeminiAdvice();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _adviceController.removeListener(_onTextChanged);
    _adviceController.dispose();
    super.dispose();
  }

  Future<void> _fetchGeminiAdvice() async {
    setState(() {
      _isFetching = true;
      _statusMessage = 'Querying Gemini API...';
      _adviceController.text = SmsBridgeRelayService.loadingPreviewText;
    });

    try {
      final advice = await SmsBridgeRelayService.instance.queryGeminiAI(widget.query.query);
      if (mounted) {
        setState(() {
          _isFetching = false;
          _isSuccess = true;
          _statusMessage = '✓ Response received from Gemini. Review and edit:';
          _adviceController.text = advice;
        });
      }
    } catch (e) {
      if (mounted) {
        final fallback = SmsBridgeRelayService.instance.generateIntelligentFallback(widget.query.query);
        setState(() {
          _isFetching = false;
          _isSuccess = false;
          _statusMessage = '⚠️ Server notice or offline. You can re-query or edit fallback:';
          _adviceController.text = fallback;
        });
      }
    }
  }

  Future<void> _approveAndSend() async {
    if (_isFetching) return;

    final text = _adviceController.text.trim();
    if (!SmsBridgeRelayService.instance.isValidAdvice(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot dispatch empty, loading, or placeholder response.')),
      );
      return;
    }

    final sent = await SmsBridgeRelayService.instance.sendRelayResponse(
      reqId: widget.query.id,
      patientPhone: widget.query.senderPhone,
      approvedText: text,
    );

    if (mounted) {
      if (sent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Response approved & dispatched back via SMS!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to dispatch SMS response.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withOpacity(0.75),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 20, spreadRadius: 4),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: const BoxDecoration(
                      color: Color(0xFF1E88E5),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.cell_tower, color: Colors.white, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Emergency AI Relay Request',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'From ${widget.query.senderName} (${widget.query.senderPhone})',
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Patient Query Box
                        const Text(
                          'PATIENT EMERGENCY QUERY:',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: Colors.blueGrey,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Text(
                            widget.query.query,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // AI Advice Status & Editor
                        Row(
                          children: [
                            if (_isFetching) ...[
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                _statusMessage,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _isSuccess
                                      ? Colors.green[700]
                                      : (_isFetching ? Colors.blue[700] : Colors.orange[800]),
                                ),
                              ),
                            ),
                            if (!_isFetching)
                              IconButton(
                                icon: const Icon(Icons.refresh, size: 20),
                                tooltip: 'Re-query Gemini AI',
                                onPressed: _fetchGeminiAdvice,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        TextField(
                          controller: _adviceController,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: 'Medical advice to send back via SMS...',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.all(12),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Actions
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: widget.onDismiss,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                child: const Text('Dismiss / Decline'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                onPressed: (_isFetching || !SmsBridgeRelayService.instance.isValidAdvice(_adviceController.text))
                                    ? null
                                    : _approveAndSend,
                                icon: const Icon(Icons.check, size: 18),
                                label: const Text('Approve & Relay'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2E7D32),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
