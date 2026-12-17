import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/sms_sos_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/storage_service.dart';

class HospitalResponderPortal extends StatefulWidget {
  final String responderStaffId;
  final String responderName;

  const HospitalResponderPortal({
    super.key,
    this.responderStaffId = 'HOSP-01',
    this.responderName = 'Community Responder',
  });

  @override
  State<HospitalResponderPortal> createState() => _HospitalResponderPortalState();
}

class _HospitalResponderPortalState extends State<HospitalResponderPortal> {
  int _availableBeds = 14;
  int _activeDoctors = 4;
  String _selectedFilter = 'All'; // 'All', 'Pending', 'Dispatched'
  String _searchQuery = '';

  List<Map<String, dynamic>> _triageAlerts = [];
  bool _isLoading = true;

  final TextEditingController _searchController = TextEditingController();
  late final TextEditingController _activeResponderController;
  String _activeResponderName = 'Community Responder';
  static const String _kResponderPrefKey = 'active_responder_name';

  @override
  void initState() {
    super.initState();
    final initialName = widget.responderName.trim().isNotEmpty
        ? widget.responderName.trim()
        : 'Community Responder';
    _activeResponderName = initialName;
    _activeResponderController = TextEditingController(text: initialName);

    _loadSavedResponderName();
    _loadTriageQueue();

    // Listen for live background SMS triage alerts
    SMSSOSService.instance.latestTriageAlertNotifier.addListener(_onLiveTriageAlertReceived);
  }

  Future<void> _loadSavedResponderName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kResponderPrefKey);
      if (saved != null && saved.trim().isNotEmpty && mounted) {
        setState(() {
          _activeResponderName = saved.trim();
          _activeResponderController.text = saved.trim();
        });
      }
    } catch (e) {
      debugPrint('Note: SharedPreferences fallback in responder portal: $e');
    }
  }

  Future<void> _updateResponderName(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    if (mounted) {
      setState(() {
        _activeResponderName = trimmed;
      });
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kResponderPrefKey, trimmed);
    } catch (e) {
      debugPrint('Note: Error saving responder name: $e');
    }
  }

  @override
  void dispose() {
    SMSSOSService.instance.latestTriageAlertNotifier.removeListener(_onLiveTriageAlertReceived);
    _searchController.dispose();
    _activeResponderController.dispose();
    super.dispose();
  }

  void _onLiveTriageAlertReceived() {
    final newAlert = SMSSOSService.instance.latestTriageAlertNotifier.value;
    if (newAlert != null && mounted) {
      _loadTriageQueue();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🚨 Priority ${newAlert['priority']} Alert Received: ${newAlert['patient_name']} (${newAlert['emergency_type']})'),
          backgroundColor: newAlert['priority'] == 'RED' ? AppTheme.emergencyRed : AppTheme.warningOrange,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _loadTriageQueue() async {
    final alerts = await DBHelper.instance.getTriageQueue();
    if (mounted) {
      setState(() {
        _triageAlerts = alerts;
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredAlerts {
    return _triageAlerts.where((alert) {
      final status = alert['status']?.toString() ?? 'Pending';
      if (_selectedFilter == 'Pending' && status != 'Pending') return false;
      if (_selectedFilter == 'Dispatched' && status != 'Dispatched') return false;

      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final name = (alert['patient_name'] ?? alert['user_id'] ?? '').toString().toLowerCase();
        final type = (alert['emergency_type'] ?? '').toString().toLowerCase();
        final priority = (alert['priority'] ?? '').toString().toLowerCase();
        return name.contains(query) || type.contains(query) || priority.contains(query);
      }
      return true;
    }).toList();
  }

  // --- Dynamic Patient Medical History & Attached Reports Detail Sheet ---
  void _openPatientDetailSheet(Map<String, dynamic> patient) async {
    try {
      final alert = Map<String, dynamic>.from(patient); // maintains backward-compatibility across entire sheet
      final userId = alert['user_id']?.toString() ??
          alert['patient_name']?.toString() ??
          alert['name']?.toString() ??
          alert['id']?.toString() ??
          '';
      final alertId = alert['id']?.toString() ?? alert['alert_id']?.toString() ?? '';
      final rawSenderPhone = alert['sender_phone']?.toString() ?? alert['phone']?.toString() ?? '+919999988888';
      final senderPhone = rawSenderPhone.split(RegExp(r'[,/;|\n]')).first.trim();

      final rawLat = (alert['latitude'] ?? alert['lat'] ?? '16.5062').toString();
      final rawLng = (alert['longitude'] ?? alert['lng'] ?? alert['lon'] ?? '80.6480').toString();
      final cleanLat = rawLat.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();
      final cleanLng = rawLng.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();
      final lat = cleanLat.isNotEmpty ? cleanLat : '16.5062';
      final lng = cleanLng.isNotEmpty ? cleanLng : '80.6480';
      final parsedLat = double.tryParse(lat) ?? 16.5062;
      final parsedLng = double.tryParse(lng) ?? 80.6480;

      final mapUrl = alert['map_url']?.toString().isNotEmpty == true
          ? SMSSOSService.sanitizeMapUrl(alert['map_url'].toString(), lat: parsedLat, lng: parsedLng)
          : SMSSOSService.formatMapUrl(parsedLat, parsedLng);

      // Extract trailing cloud report URL from incoming live cellular text packet or patient record
      String cloudReportUrl = alert['cloud_report_url']?.toString().trim() ??
          alert['cloud_url']?.toString().trim() ??
          alert['cloud_token']?.toString().trim() ??
          alert['report_url']?.toString().trim() ??
          alert['document_url']?.toString().trim() ??
          alert['url']?.toString().trim() ??
          '';

      final rawPayload = alert['raw_payload']?.toString() ?? alert['message']?.toString() ?? '';
      if (rawPayload.contains(';')) {
        final parsed = SMSSOSService.instance.parseSemicolonPayload(rawPayload);
        if (cloudReportUrl.isEmpty || cloudReportUrl.toUpperCase() == 'NONE' || cloudReportUrl.toLowerCase() == 'null') {
          cloudReportUrl = parsed['cloud_report_url']?.toString().trim() ?? '';
        }

        const validPriorities = {'RED', 'CRITICAL', 'ORANGE', 'HIGH', 'YELLOW', 'MEDIUM', 'GREEN', 'LOW'};
        if (alert['priority'] == null ||
            alert['priority'].toString().isEmpty ||
            !validPriorities.contains(alert['priority'].toString().toUpperCase())) {
          alert['priority'] = parsed['priority'] ?? 'RED';
        }

        if (alert['map_url'] == null || alert['map_url'].toString().isEmpty) {
          alert['map_url'] = parsed['map_url'] ?? mapUrl;
        }
      }

      if (cloudReportUrl.isEmpty) {
        final fp = alert['file_path']?.toString().trim() ?? '';
        if (fp.startsWith('http') || fp.startsWith('sb:') || fp.startsWith('med:') || fp.contains('/storage/v1/object/public/')) {
          cloudReportUrl = fp;
        }
      }

      if (cloudReportUrl.toUpperCase() == 'NONE' || cloudReportUrl.toLowerCase() == 'null') {
        cloudReportUrl = '';
      } else if (cloudReportUrl.isNotEmpty) {
        cloudReportUrl = SMSSOSService.normalizeCloudUrl(cloudReportUrl);
        // Bind extracted cloud token and normalized URL to the active responder session
        alert['cloud_report_url'] = cloudReportUrl;
        alert['cloud_token'] = cloudReportUrl;
      }

      // Query SQLite in real-time for matched patient profile and documents
      final matchedData = await DBHelper.instance.findPatientAndReportsByUserId(userId);
      final profile = matchedData['profile'] != null
          ? Map<String, dynamic>.from(matchedData['profile'] as Map)
          : null;
      // Guarantee a fresh, mutable growable List<Map<String, dynamic>>
      final List<Map<String, dynamic>> reports = (matchedData['reports'] as List<dynamic>?)
              ?.map((r) => Map<String, dynamic>.from(r as Map))
              .toList() ??
          <Map<String, dynamic>>[];
      final List<Map<String, dynamic>> contacts = (matchedData['contacts'] as List<dynamic>?)
              ?.map((c) => Map<String, dynamic>.from(c as Map))
              .toList() ??
          <Map<String, dynamic>>[];

      // If cloud report URL was not in the alert, check if any existing report has a cloud URL or remote token
      if (cloudReportUrl.isEmpty && reports.isNotEmpty) {
        for (final r in reports) {
          final cUrl = r['cloud_url']?.toString().trim() ?? '';
          final fPath = r['file_path']?.toString().trim() ?? '';
          if (cUrl.isNotEmpty && cUrl.toUpperCase() != 'NONE' && cUrl.toLowerCase() != 'null') {
            cloudReportUrl = SMSSOSService.normalizeCloudUrl(cUrl);
            break;
          } else if (fPath.startsWith('http') || fPath.startsWith('sb:') || fPath.startsWith('med:')) {
            cloudReportUrl = SMSSOSService.normalizeCloudUrl(fPath);
            break;
          }
        }
      }

      // Ensure extracted remote cloud record is also populated in the patient reports list so responders can click & view
      if (cloudReportUrl.isNotEmpty && !reports.any((r) => r['cloud_url'] == cloudReportUrl || r['file_path'] == cloudReportUrl)) {
        reports.insert(0, {
          'id': 'cloud_$alertId',
          'user_id': userId,
          'title': 'Remote Cloud Medical Document',
          'file_name': cloudReportUrl.split('/').last,
          'file_path': cloudReportUrl,
          'file_type': cloudReportUrl.toLowerCase().endsWith('.pdf') ? 'PDF' : 'Cloud Record',
          'notes': 'Verified clinical record attached via cellular SMS telemetry',
          'cloud_url': cloudReportUrl,
          'synced': 1,
        });
      }

      if (!mounted) return;

      final rawRec = alert['received_at']?.toString() ?? '';
      final displayRec = rawRec.length >= 16 ? rawRec.substring(0, 16) : rawRec;

      String defaultRole = 'Community Responder';
      final lowerName = _activeResponderName.toLowerCase();
      if (lowerName.contains('asha')) {
        defaultRole = 'ASHA Worker';
      } else if (lowerName.contains('dr') || lowerName.contains('doctor')) {
        defaultRole = 'Doctor';
      } else if (lowerName.contains('nurse')) {
        defaultRole = 'Nurse';
      } else if (lowerName.contains('volunteer')) {
        defaultRole = 'Volunteer';
      } else if (lowerName.contains('family')) {
        defaultRole = 'Family Member';
      }

      final modalResponderController = TextEditingController(text: _activeResponderName);
      final modalRoleController = TextEditingController(text: defaultRole);

      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          final currentStatus = alert['status']?.toString() ?? 'Pending';
          final isDispatched = currentStatus == 'Dispatched';

          return Theme(
            data: theme.copyWith(splashFactory: InkRipple.splashFactory),
            child: StatefulBuilder(
              builder: (modalContext, setModalState) {
                return Container(
                height: MediaQuery.of(ctx).size.height * 0.88,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF181E29) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Bar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _getSeverityColor(alert['priority']?.toString() ?? 'RED'),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                (alert['priority']?.toString() ?? 'RED').toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              alert['emergency_type']?.toString() ?? 'Emergency',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Case ID: $alertId • Received: $displayRec',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const Divider(height: 20),

                  // Scrollable Content
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Patient Medical Profile Card
                          Card(
                            color: const Color(0xFF8B0000), // High-visibility Emergency Red
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              profile?['name'] ?? userId,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'USER ID: $userId • 📞 ${profile?['phone'] ?? senderPhone}',
                                              style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          profile?['blood_group'] ?? 'O+',
                                          style: const TextStyle(
                                            color: Color(0xFF8B0000),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(color: Colors.white24, height: 16),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('ALLERGIES', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
                                            Text(
                                              profile?['allergies'] ?? 'None Reported',
                                              style: TextStyle(
                                                color: (profile?['allergies'] != null && profile!['allergies'] != 'None') ? const Color(0xFFFFD54F) : Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('CONDITIONS', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
                                            Text(
                                              profile?['chronic_conditions'] ?? 'None Reported',
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  const Text('CURRENT MEDICATIONS', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
                                  Text(
                                    profile?['current_medications'] ?? 'None Reported',
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 2. Clickable Google Maps GPS Location Link Card
                          Card(
                            elevation: 2,
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFE8F0FE),
                                child: Icon(Icons.pin_drop, color: AppTheme.primaryBlue),
                              ),
                              title: const Text('Patient GPS Coordinates', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              subtitle: Text('$lat, $lng • $mapUrl', style: const TextStyle(fontSize: 11)),
                              trailing: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryBlue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () => _launchGoogleMaps(lat, lng, mapUrl),
                                icon: const Icon(Icons.navigation, size: 16),
                                label: const Text('OPEN MAPS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 3. Real Attached Patient Medical Reports & Dynamic Cloud Fetcher
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  cloudReportUrl.isNotEmpty
                                      ? 'Attached Medical Records (Cloud Linked)'
                                      : 'Attached Patient Records (${reports.length})',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (cloudReportUrl.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryGreen.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppTheme.primaryGreen, width: 0.8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.cloud_done, size: 12, color: AppTheme.primaryGreen),
                                      SizedBox(width: 4),
                                      Text(
                                        'CLOUD ATTACHED',
                                        style: TextStyle(fontSize: 10, color: AppTheme.primaryGreen, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                )
                              else if (reports.isNotEmpty)
                                Text('${reports.length} local file(s)', style: const TextStyle(fontSize: 11, color: Colors.grey))
                              else
                                const Text('No attachment in SMS', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Dynamic Remote Cloud Report Card
                          if (cloudReportUrl.isNotEmpty)
                            Card(
                              elevation: 2,
                              color: isDark ? const Color(0xFF1E2638) : const Color(0xFFF0F7FF),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: AppTheme.primaryBlue.withOpacity(0.3),
                                  width: 1.2,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _showRemoteReportViewer(
                                  context,
                                  cloudReportUrl,
                                  alert['patient_name']?.toString() ?? userId,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: AppTheme.primaryBlue.withOpacity(0.15),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.cloud_download, color: AppTheme.primaryBlue, size: 20),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Remote Medical Record Attached',
                                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  cloudReportUrl,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (['.jpg', '.jpeg', '.png', '.webp'].any((ext) => cloudReportUrl.toLowerCase().contains(ext)))
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.network(
                                              cloudReportUrl,
                                              height: 140,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                              loadingBuilder: (ctx, child, progress) {
                                                if (progress == null) return child;
                                                return Container(
                                                  height: 140,
                                                  color: Colors.grey.withOpacity(0.08),
                                                  child: const Center(
                                                    child: SizedBox(
                                                      width: 24,
                                                      height: 24,
                                                      child: CircularProgressIndicator(strokeWidth: 2),
                                                    ),
                                                  ),
                                                );
                                              },
                                              errorBuilder: (ctx, err, stack) => _buildGracefulImageErrorState(
                                                ctx,
                                                isDark: isDark,
                                                message: 'Remote telemetry image preview unavailable or stale.',
                                              ),
                                            ),
                                          ),
                                        ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: AppTheme.primaryBlue,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(vertical: 8),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                              ),
                                              onPressed: () => _showRemoteReportViewer(
                                                context,
                                                cloudReportUrl,
                                                alert['patient_name']?.toString() ?? userId,
                                              ),
                                              icon: const Icon(Icons.stream, size: 16),
                                              label: const Text(
                                                'STREAM & PREVIEW',
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            onPressed: () async {
                                              if (StorageService.isKnownUnreachableHost(cloudReportUrl)) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text('Cannot launch external browser: Cloud domain is unreachable/NXDOMAIN. Use STREAM & PREVIEW for offline records.'),
                                                    backgroundColor: AppTheme.emergencyRed,
                                                  ),
                                                );
                                                return;
                                              }
                                              final uri = Uri.tryParse(cloudReportUrl);
                                              if (uri == null) return;
                                              try {
                                                if (await canLaunchUrl(uri)) {
                                                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                                                }
                                              } catch (_) {}
                                            },
                                            icon: const Icon(Icons.open_in_new, size: 14),
                                            label: const Text('BROWSER', style: TextStyle(fontSize: 11)),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else if (reports.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white10 : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.info_outline, color: Colors.grey, size: 20),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Incoming cellular SMS contained no remote cloud document URL. No local files on this station.',
                                      style: TextStyle(fontSize: 12, color: Colors.grey),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // If local reports exist, show them as well (filtered to avoid duplicating the banner cloud report)
                          Builder(
                            builder: (context) {
                              final localReports = reports.where((r) {
                                if (cloudReportUrl.isEmpty) return true;
                                final repCloud = SMSSOSService.normalizeCloudUrl(r['cloud_url']?.toString().trim() ?? '');
                                final repPath = SMSSOSService.normalizeCloudUrl(r['file_path']?.toString().trim() ?? '');
                                return repCloud != cloudReportUrl && repPath != cloudReportUrl;
                              }).toList();

                              if (localReports.isEmpty) return const SizedBox.shrink();

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (cloudReportUrl.isNotEmpty) const SizedBox(height: 8),
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: localReports.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                                    itemBuilder: (ctx, i) {
                                      final rep = localReports[i];
                                      final repType = rep['file_type']?.toString() ?? 'DOC';
                                      final repTitle = rep['title']?.toString() ?? 'Report';
                                      final repNotes = rep['notes']?.toString() ?? '';

                                      return Card(
                                        elevation: 1,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(10),
                                          onTap: () => _viewReportFile(rep),
                                          child: ListTile(
                                            dense: true,
                                            onTap: () => _viewReportFile(rep),
                                            leading: CircleAvatar(
                                              radius: 16,
                                              backgroundColor: AppTheme.primaryBlue.withOpacity(0.15),
                                              child: const Icon(Icons.description, size: 18, color: AppTheme.primaryBlue),
                                            ),
                                            title: Text(repTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                            subtitle: Text('$repType • $repNotes', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                                            trailing: TextButton(
                                              onPressed: () => _viewReportFile(rep),
                                              child: const Text('VIEW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 14),

                          // 4. Emergency Contacts List
                          if (contacts.isNotEmpty) ...[
                            const Text('Saved Emergency Network Contacts', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 6),
                            ...contacts.map((c) => ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.contact_phone, color: AppTheme.primaryGreen, size: 20),
                                  title: Text(c['contact_name'] ?? 'Contact', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  subtitle: Text('${c['contact_type']} • ${c['contact_phone']}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.call, color: AppTheme.primaryGreen),
                                    onPressed: () => _launchCall(c['contact_phone']?.toString() ?? ''),
                                  ),
                                )),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 4.5. Responder Name & Role Identity Inputs for Outgoing SMS ACK
                  if (!isDispatched) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? Colors.white24 : Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.badge, size: 16, color: Color(0xFF0F62FE)),
                              const SizedBox(width: 6),
                              Text(
                                'Responder Name & Role for Outgoing SMS ACK:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: modalResponderController,
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              hintText: 'e.g. Dr. Rao, Sita, Ramesh Kumar',
                              prefixIcon: const Icon(Icons.person, size: 18, color: Color(0xFF0F62FE)),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                            ),
                            onChanged: (val) {
                              _updateResponderName(val);
                            },
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: modalRoleController,
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              hintText: 'Role (e.g. ASHA Worker, Volunteer, Doctor, Family)',
                              prefixIcon: const Icon(Icons.work_outline, size: 18, color: Color(0xFF0F62FE)),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // 5. One-Tap Action Button: DISPATCH RESPONSE & SEND SMS ACK
                  if (isDispatched)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.primaryGreen),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_circle, color: AppTheme.primaryGreen, size: 22),
                          const SizedBox(width: 8),
                          Text(
                            'RESPONSE DISPATCHED (${alert['assigned_unit'] ?? 'AP-04-TX-9912'})',
                            style: const TextStyle(
                              color: AppTheme.primaryGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 3,
                      ),
                      onPressed: () async {
                        const assignedUnit = 'AP-04-TX-9912';
                        const etaMinutes = '8';
                        final responderToAck = modalResponderController.text.trim().isNotEmpty
                            ? modalResponderController.text.trim()
                            : _activeResponderName;
                        final responderRole = modalRoleController.text.trim().isNotEmpty
                            ? modalRoleController.text.trim()
                            : 'Community Responder';

                        // 1. Dispatch two-way generalized reverse cellular SMS ACK
                        await SMSSOSService.instance.dispatchReverseAck(
                          triageId: alertId,
                          recipientPhone: senderPhone,
                          caseId: alertId,
                          unitId: assignedUnit,
                          etaMinutes: etaMinutes,
                          responderName: responderToAck,
                          role: responderRole,
                        );

                        // 2. Play vocal confirmation
                        TTSService.instance.speak(
                          'Emergency response dispatched by $responderToAck ($responderRole) for patient $userId. Reverse SMS acknowledgment transmitted.',
                        );

                        // 3. Refresh local queue
                        await _loadTriageQueue();

                        if (modalContext.mounted) {
                          setModalState(() {
                            alert['status'] = 'Dispatched';
                            alert['assigned_unit'] = assignedUnit;
                          });
                        }

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Response dispatched by $responderToAck ($responderRole)! Reverse SMS ACK sent to $senderPhone.'),
                              backgroundColor: AppTheme.primaryGreen,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.send_rounded, size: 22),
                      label: const Text(
                        'DISPATCH RESPONSE & SEND SMS ACK',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
    },
    );
    modalResponderController.dispose();
    modalRoleController.dispose();
  } catch (e, stack) {
    debugPrint('Error opening patient triage detail sheet: $e\n$stack');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to open triage details: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

  Future<void> _launchGoogleMaps(String lat, String lng, String fallbackUrl) async {
    final cleanLat = lat.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();
    final cleanLng = lng.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();
    final cleanFallback = SMSSOSService.sanitizeMapUrl(
      fallbackUrl,
      lat: double.tryParse(cleanLat),
      lng: double.tryParse(cleanLng),
    );
    final uri = Uri.parse(cleanFallback);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open maps: $e')),
        );
      }
    }
  }

  Future<void> _launchCall(String phone) async {
    final primary = phone.split(RegExp(r'[,/;|\n]')).first.trim();
    if (primary.isEmpty || primary.toUpperCase() == 'N/A') return;
    final uri = Uri(scheme: 'tel', path: primary);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  void _viewReportFile(Map<String, dynamic> report) async {
    try {
      String extractCloudUrl(Map<String, dynamic> r) {
        for (final key in ['cloud_url', 'cloud_report_url', 'cloud_token', 'document_url', 'report_url', 'url']) {
          final val = r[key]?.toString().trim() ?? '';
          if (val.isNotEmpty && val.toUpperCase() != 'NONE' && val.toLowerCase() != 'null') {
            return val;
          }
        }
        final fp = r['file_path']?.toString().trim() ?? '';
        if (fp.startsWith('http') ||
            fp.startsWith('sb:') ||
            fp.startsWith('med:') ||
            fp.contains('/storage/v1/object/public/')) {
          return fp;
        }
        return '';
      }

      final cloudTarget = extractCloudUrl(report);
      final patientDisplayName = report['patient_name']?.toString() ??
          report['name']?.toString() ??
          report['user_id']?.toString() ??
          'Patient';

      // If report points to a remote cloud URL or token, stream it via remote viewer
      if (cloudTarget.isNotEmpty) {
        _showRemoteReportViewer(
          context,
          SMSSOSService.normalizeCloudUrl(cloudTarget),
          patientDisplayName,
        );
        return;
      }

      final filePath = report['file_path']?.toString().trim() ?? '';
      final cloudUrl = report['cloud_url']?.toString().trim() ?? '';
      String preview = report['content']?.toString() ?? report['notes']?.toString() ?? 'No notes available.';
      final fileType = report['file_type']?.toString() ?? 'DOC';
      final isImage = ['jpg', 'jpeg', 'png', 'webp'].any((ext) => filePath.toLowerCase().endsWith(ext) || cloudUrl.toLowerCase().endsWith(ext)) ||
          fileType == 'Scan / Image';

      if (!isImage && filePath.isNotEmpty) {
        try {
          final f = File(filePath);
          if (f.existsSync()) {
            preview = await f.readAsString();
          }
        } catch (_) {}
      }

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => Theme(
          data: Theme.of(ctx).copyWith(splashFactory: InkRipple.splashFactory),
          child: AlertDialog(
          title: Text(report['title'] ?? 'Document Details'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Type: $fileType', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Notes: ${report['notes'] ?? 'None'}'),
                const Divider(height: 16),
                const Text('Stored Document File:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                const SizedBox(height: 6),
                if (isImage && cloudUrl.startsWith('http'))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      cloudUrl,
                      height: 220,
                      fit: BoxFit.contain,
                      loadingBuilder: (ctx, child, progress) =>
                          progress == null ? child : const Center(child: CircularProgressIndicator()),
                      errorBuilder: (ctx, err, stack) =>
                          _buildGracefulImageErrorState(ctx, isDark: Theme.of(ctx).brightness == Brightness.dark),
                    ),
                  )
                else if (isImage && filePath.isNotEmpty && File(filePath).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(filePath),
                      height: 220,
                      fit: BoxFit.contain,
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(8),
                    color: Colors.black12,
                    child: Text(preview, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
          ],
        ),
      ),
      );
    } catch (e) {
      debugPrint('Error viewing report: $e');
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.info_outline, color: AppTheme.warningOrange),
                SizedBox(width: 8),
                Text('Document Notice', style: TextStyle(fontSize: 16)),
              ],
            ),
            content: const Text(
              'The requested document is not currently available from remote storage or has expired. Responders can proceed with available triage telemetry.',
              style: TextStyle(fontSize: 13),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('DISMISS')),
            ],
          ),
        );
      }
    }
  }

  void _showConfigureUrlDialog(BuildContext context, Function(String) onUpdated) {
    final controller = TextEditingController(text: StorageService.supabaseProjectUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.settings_suggest, color: AppTheme.primaryBlue),
            SizedBox(width: 8),
            Text('Supabase Storage URL', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter active Supabase project endpoint:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                hintText: 'https://xyz.supabase.co',
                labelText: 'Project Base URL',
              ),
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryBlue, foregroundColor: Colors.white),
            onPressed: () {
              final newUrl = controller.text.trim();
              if (newUrl.isNotEmpty) {
                onUpdated(newUrl);
                Navigator.pop(ctx);
              }
            },
            child: const Text('SAVE & RETRY'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchExternalDocumentUrl(BuildContext context, String rawUrl) async {
    final cleanUrl = SMSSOSService.normalizeCloudUrl(rawUrl);
    if (StorageService.isKnownUnreachableHost(cleanUrl)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cannot launch external viewer: Supabase domain is unreachable/NXDOMAIN. Check project status or URL configuration.'),
            backgroundColor: AppTheme.emergencyRed,
          ),
        );
      }
      return;
    }
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot launch malformed URL')),
        );
      }
      return;
    }
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        final fallbackLaunched = await launchUrl(uri, mode: LaunchMode.platformDefault);
        if (!fallbackLaunched && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not open external viewer for: $cleanUrl')),
          );
        }
      }
    } catch (e) {
      try {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (fallbackError) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unable to open document externally: $fallbackError')),
          );
        }
      }
    }
  }

  void _showRemoteReportViewer(BuildContext context, String url, String patientName) {
    String currentUrl = url;
    late Future<Map<String, dynamic>> fetchFuture;
    fetchFuture = StorageService.instance.fetchRemoteDocument(currentUrl, patientKey: patientName);

    showDialog(
      context: context,
      builder: (ctx) {
        return Theme(
          data: Theme.of(ctx).copyWith(splashFactory: InkRipple.splashFactory),
          child: StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final theme = Theme.of(dialogCtx);
            final isDark = theme.brightness == Brightness.dark;

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  const Icon(Icons.cloud_download, color: AppTheme.primaryBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Remote Record: $patientName',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const Text(
                          'Retrieved via SMS Telemetry',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: FutureBuilder<Map<String, dynamic>>(
                  future: fetchFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 30),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            const Text(
                              'Streaming remote medical document...',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              currentUrl,
                              style: const TextStyle(fontSize: 10, color: Colors.grey),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    }

                    if (!snapshot.hasData || snapshot.data?['success'] != true) {
                      final isDnsOrUnreachable = snapshot.data?['isDnsError'] == true ||
                          (snapshot.data?['error']?.toString().toLowerCase().contains('failed host lookup') ?? false) ||
                          (snapshot.data?['error']?.toString().toLowerCase().contains('unreachable') ?? false) ||
                          (snapshot.data?['error']?.toString().toLowerCase().contains('socketexception') ?? false);

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.emergencyRed.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.emergencyRed.withOpacity(0.35)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off_rounded, color: AppTheme.emergencyRed, size: 38),
                            const SizedBox(height: 10),
                            const Text(
                              'Cloud Storage Unreachable: Check Supabase Project Status or URL Configuration',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.emergencyRed,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isDnsOrUnreachable
                                  ? 'DNS host resolution failed. The Supabase storage endpoint is currently unreachable from this device. Verify cellular/Wi-Fi connection, check Supabase project status, or update URL configuration.'
                                  : (snapshot.data?['error']?.toString() ?? 'Unable to connect to remote storage.'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.black38 : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: SelectableText(
                                currentUrl,
                                style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: AppTheme.primaryBlue),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.primaryBlue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: () {
                                    setDialogState(() {
                                      fetchFuture = StorageService.instance.fetchRemoteDocumentWithNetworkProbe(currentUrl, patientKey: patientName);
                                    });
                                  },
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('RETRY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: () => _launchExternalDocumentUrl(dialogCtx, currentUrl),
                                  icon: const Icon(Icons.open_in_new, size: 14),
                                  label: const Text('EXTERNAL', style: TextStyle(fontSize: 11)),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: () => _showConfigureUrlDialog(dialogCtx, (newUrl) {
                                    setDialogState(() {
                                      final oldBase = StorageService.supabaseProjectUrl;
                                      StorageService.setProjectUrl(newUrl, persist: true);
                                      if (currentUrl.contains(oldBase)) {
                                        currentUrl = currentUrl.replaceAll(oldBase, StorageService.supabaseProjectUrl);
                                      } else if (currentUrl.contains('.supabase.co')) {
                                        final uri = Uri.tryParse(currentUrl);
                                        final newBaseUri = Uri.tryParse(StorageService.supabaseProjectUrl);
                                        if (uri != null && newBaseUri != null) {
                                          currentUrl = uri.replace(host: newBaseUri.host, scheme: newBaseUri.scheme).toString();
                                        }
                                      }
                                      fetchFuture = StorageService.instance.fetchRemoteDocumentWithNetworkProbe(currentUrl, patientKey: patientName);
                                    });
                                  }),
                                  icon: const Icon(Icons.settings, size: 14),
                                  label: const Text('CONFIG URL', style: TextStyle(fontSize: 11)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }

                    final data = snapshot.data!;
                    final isImage = data['isImage'] == true;
                    final isPdf = data['isPdf'] == true;
                    final isFallback = data['isFallback'] == true;
                    final bytes = data['bytes'] as Uint8List?;
                    final content = data['content']?.toString() ?? '';

                    return SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isFallback)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.amber.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.shade700),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.offline_pin, color: Colors.amber, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Offline Fallback: Loaded from ${data['fallbackSource'] ?? 'local storage'}.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isImage ? 'IMAGE RECORD' : (isPdf ? 'PDF DOCUMENT' : 'CLINICAL NOTE'),
                              style: const TextStyle(
                                color: AppTheme.primaryGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (isImage || ['jpg', 'jpeg', 'png', 'webp'].any((ext) => currentUrl.toLowerCase().contains(ext)))
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: currentUrl.startsWith('http')
                                  ? Image.network(
                                      currentUrl,
                                      height: 240,
                                      width: double.infinity,
                                      fit: BoxFit.contain,
                                      loadingBuilder: (ctx, child, progress) {
                                        if (progress == null) return child;
                                        return Container(
                                          height: 200,
                                          alignment: Alignment.center,
                                          child: const CircularProgressIndicator(),
                                        );
                                      },
                                      errorBuilder: (ctx, err, stack) {
                                        if (bytes != null && bytes.isNotEmpty) {
                                          return Image.memory(
                                            bytes,
                                            height: 240,
                                            width: double.infinity,
                                            fit: BoxFit.contain,
                                          );
                                        }
                                        return _buildGracefulImageErrorState(ctx, isDark: isDark);
                                      },
                                    )
                                  : (bytes != null && bytes.isNotEmpty
                                      ? Image.memory(
                                          bytes,
                                          height: 240,
                                          width: double.infinity,
                                          fit: BoxFit.contain,
                                        )
                                      : _buildGracefulImageErrorState(ctx, isDark: isDark)),
                            )
                          else if (isPdf)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white10 : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  const Icon(Icons.picture_as_pdf, color: AppTheme.emergencyRed, size: 48),
                                  const SizedBox(height: 8),
                                  const Text('Remote PDF Attachment', style: TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 4),
                                  Text('${bytes?.length ?? 0} bytes streamed', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      final launchUrlStr = SMSSOSService.normalizeCloudUrl(currentUrl);
                                      final uri = Uri.tryParse(launchUrlStr);
                                      if (uri != null) {
                                        try {
                                          if (await canLaunchUrl(uri)) {
                                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                                          }
                                        } catch (_) {}
                                      }
                                    },
                                    icon: const Icon(Icons.open_in_browser, size: 16),
                                    label: const Text('OPEN PDF IN VIEWER'),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white10 : Colors.black.withOpacity(0.04),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: SelectableText(
                                content,
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                              ),
                            ),
                          const SizedBox(height: 12),
                          SelectableText(
                            'Cloud URI: $currentUrl',
                            style: const TextStyle(fontSize: 10, color: Colors.grey),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('CLOSE'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryBlue, foregroundColor: Colors.white),
                  onPressed: () => _launchExternalDocumentUrl(dialogCtx, currentUrl),
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: const Text('OPEN IN BROWSER'),
                ),
              ],
            );
          },
        ),
        );
      },
    );
  }

  Widget _buildGracefulImageErrorState(BuildContext context, {bool isDark = false, String? message}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : Colors.amber.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade700, width: 0.8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined, color: Colors.amber, size: 36),
          const SizedBox(height: 6),
          const Text(
            'Remote Image Unavailable',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            message ?? 'The remote medical image could not be loaded from cloud storage or the URL has expired.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87),
          ),
        ],
      ),
    );
  }

  Color _getSeverityColor(String priority) {
    switch (priority.toUpperCase()) {
      case 'RED':
      case 'CRITICAL':
        return AppTheme.emergencyRed;
      case 'ORANGE':
      case 'HIGH':
        return AppTheme.warningOrange;
      case 'YELLOW':
      case 'MEDIUM':
        return const Color(0xFFF59E0B); // Amber
      case 'GREEN':
      case 'LOW':
        return AppTheme.primaryGreen;
      default:
        return AppTheme.emergencyRed;
    }
  }

  Widget _buildRoleChip(String label) {
    final isSelected = _activeResponderName == label;
    return ActionChip(
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.white : null,
        ),
      ),
      backgroundColor: isSelected ? const Color(0xFF0F62FE) : null,
      onPressed: () {
        setState(() {
          _activeResponderController.text = label;
        });
        _updateResponderName(label);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeCases = _filteredAlerts;

    return Theme(
      data: theme.copyWith(splashFactory: InkRipple.splashFactory),
      child: Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Community & Responder Triage Portal',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              'Emergency Response & Triage Command Center • Active: $_activeResponderName',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F2942),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Queue',
            onPressed: _loadTriageQueue,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadTriageQueue,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 0. Active Responder Identity Card (Included in reverse SMS ACK)
              Card(
                elevation: 2,
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.badge, color: Color(0xFF0F62FE), size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Active Responder Identity (Included in Outgoing SMS ACK):',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _activeResponderController,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          hintText: 'e.g. Dr. Rao, ASHA Worker Sita, Nurse Mary',
                          prefixIcon: const Icon(Icons.person, size: 18, color: Color(0xFF0F62FE)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        ),
                        onChanged: _updateResponderName,
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildRoleChip('Dr. Rao'),
                            const SizedBox(width: 6),
                            _buildRoleChip('ASHA Worker Sita'),
                            const SizedBox(width: 6),
                            _buildRoleChip('Volunteer Rahul'),
                            const SizedBox(width: 6),
                            _buildRoleChip('Family Member'),
                            const SizedBox(width: 6),
                            _buildRoleChip('Staff Nurse Mary'),
                            const SizedBox(width: 6),
                            _buildRoleChip('Community Responder'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 1. Bed & Doctor Resource Management Counters
              Card(
                elevation: 2,
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(14.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          const Text('Available ICU/Beds', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text('$_availableBeds', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F62FE))),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20),
                                onPressed: () {
                                  if (_availableBeds > 0) setState(() => _availableBeds--);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, color: Colors.green, size: 20),
                                onPressed: () => setState(() => _availableBeds++),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(height: 60, width: 1, color: Colors.grey.shade300),
                      Column(
                        children: [
                          const Text('On-Duty Responders', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text('$_activeDoctors', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.primaryGreen)),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 20),
                                onPressed: () {
                                  if (_activeDoctors > 0) setState(() => _activeDoctors--);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, color: Colors.green, size: 20),
                                onPressed: () => setState(() => _activeDoctors++),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // 2. Filter Tabs & Search Row
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search patient, priority...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      ),
                      onChanged: (val) {
                        setState(() => _searchQuery = val.trim());
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: _selectedFilter,
                    underline: const SizedBox(),
                    items: ['All', 'Pending', 'Dispatched']
                        .map((f) => DropdownMenuItem(value: f, child: Text(f, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedFilter = val);
                    },
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // 3. Priority Queue Header with Sorting Badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.sort, size: 18, color: Color(0xFF0F62FE)),
                      const SizedBox(width: 6),
                      Text(
                        'Live Triage Queue (${activeCases.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const Text(
                    'RED → ORG → YEL → GRN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 4. Real-Time Priority Triage Queue List
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : activeCases.isEmpty
                        ? Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.check_circle_outline, size: 48, color: Colors.grey.shade400),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Triage Queue Clear',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Listening on cellular SMS radio for incoming emergency packets.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: activeCases.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (ctx, index) {
                              final patient = activeCases[index];
                              final priority = (patient['priority']?.toString() ?? 'RED').toUpperCase();
                              final patientName = patient['patient_name'] ?? patient['user_id'] ?? 'Patient';
                              final condition = patient['emergency_type'] ?? 'Emergency';
                              final status = patient['status']?.toString() ?? 'Pending';
                              final isDispatched = status == 'Dispatched';
                              final rawReceivedAt = patient['received_at']?.toString() ?? '';
                              final receivedAt = rawReceivedAt.length >= 16 ? rawReceivedAt.substring(11, 16) : rawReceivedAt;
                              final rawLatStr = (patient['latitude'] ?? '').toString();
                              final rawLngStr = (patient['longitude'] ?? '').toString();
                              final displayLat = rawLatStr.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();
                              final displayLng = rawLngStr.replaceAll(RegExp(r'[\r\n\s]+\d+\s*$'), '').replaceAll(RegExp(r'[\r\n]+.*$'), '').replaceAll(RegExp(r'\s+'), '').trim();

                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openPatientDetailSheet(patient),
                                child: Card(
                                  clipBehavior: Clip.antiAlias,
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(
                                      color: _getSeverityColor(priority).withOpacity(0.5),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => _openPatientDetailSheet(patient),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14.0),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: _getSeverityColor(priority),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      priority,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    patientName,
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                  ),
                                                ],
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isDispatched
                                                      ? AppTheme.primaryGreen.withOpacity(0.15)
                                                      : AppTheme.emergencyRed.withOpacity(0.12),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  isDispatched ? 'DISPATCHED' : 'PENDING TRIAGE',
                                                  style: TextStyle(
                                                    color: isDispatched ? AppTheme.primaryGreen : AppTheme.emergencyRed,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              const Icon(Icons.medical_services_outlined, size: 16, color: Colors.grey),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Emergency: $condition',
                                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                              ),
                                              const Spacer(),
                                              Text(
                                                'Time: $receivedAt',
                                                style: const TextStyle(color: Colors.grey, fontSize: 11),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Icon(Icons.location_on_outlined, size: 16, color: Colors.grey),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  'GPS: $displayLat, $displayLng',
                                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () => _openPatientDetailSheet(patient),
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                                                  child: Text(
                                                    'TAP FOR HISTORY & REPORTS →',
                                                    style: TextStyle(
                                                      color: Color(0xFF0F62FE),
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }
}
