import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/sms_sos_service.dart';

class ASHADashboard extends StatefulWidget {
  const ASHADashboard({super.key});

  @override
  State<ASHADashboard> createState() => _ASHADashboardState();
}

class _ASHADashboardState extends State<ASHADashboard> {
  List<Map<String, dynamic>> _realCases = [];
  bool _isLoading = true;
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadCases() async {
    final alerts = await DBHelper.instance.getTriageQueue();
    if (mounted) {
      setState(() {
        _realCases = alerts;
        _isLoading = false;
      });
    }
  }

  void _acceptCase(String caseId, String patientName) async {
    await DBHelper.instance.updateTriageStatus(caseId, 'Accepted', notes: 'ASHA accepted SOS');
    await _loadCases();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Accepted SOS for $patientName'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    }
  }

  void _markArrived(String caseId) async {
    await DBHelper.instance.updateTriageStatus(caseId, 'Arrived', notes: 'ASHA arrived at location');
    await _loadCases();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ASHA Worker status updated to: Arrived at patient location.')),
      );
    }
  }

  void _submitNotes(String caseId) async {
    if (_notesController.text.trim().isEmpty) return;

    final notes = _notesController.text.trim();
    await DBHelper.instance.updateTriageStatus(caseId, 'Resolved', notes: notes);
    _notesController.clear();
    await _loadCases();

    if (mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Report Submitted'),
          content: const Text('Clinical encounter notes successfully saved in local SQLite.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _callPhone(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  Future<void> _openMap(String mapUrl, double lat, double lng) async {
    final cleanUrl = SMSSOSService.sanitizeMapUrl(mapUrl, lat: lat, lng: lng);
    final uri = Uri.parse(cleanUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ASHA Worker Console',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22, color: AppTheme.primaryGreen),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _loadCases,
                tooltip: 'Refresh Cases',
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_realCases.isEmpty)
            Expanded(
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppTheme.primaryGreen, size: 56),
                        const SizedBox(height: 12),
                        const Text(
                          'No Active Emergencies in Queue',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Standing by on rural cellular radio. Incoming SOS messages will populate here automatically.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: _realCases.length,
                itemBuilder: (context, index) {
                  final item = _realCases[index];
                  final caseId = item['id']?.toString() ?? '';
                  final patientName = item['patient_name'] ?? item['user_id'] ?? 'Patient';
                  final emergencyType = item['emergency_type'] ?? 'General Emergency';
                  final priority = (item['priority'] ?? 'RED').toString().toUpperCase();
                  final status = item['status'] ?? 'Pending';
                  final phone = item['sender_phone'] ?? '';
                  final lat = (item['latitude'] is num) ? (item['latitude'] as num).toDouble() : 0.0;
                  final lng = (item['longitude'] is num) ? (item['longitude'] as num).toDouble() : 0.0;
                  final mapUrl = item['map_url'] ?? '';

                  final isAccepted = status == 'Accepted';
                  final isArrived = status == 'Arrived';
                  final isResolved = status == 'Resolved';

                  final severityColor = priority == 'RED'
                      ? AppTheme.emergencyRed
                      : priority == 'ORANGE'
                          ? AppTheme.warningOrange
                          : const Color(0xFFF59E0B);

                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                emergencyType,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: severityColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  priority,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Patient: $patientName', style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('Coordinates: $lat, $lng'),
                          Text('Phone: $phone'),
                          Text('Status: $status', style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 16),

                          if (!isAccepted && !isArrived && !isResolved) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => _acceptCase(caseId, patientName),
                                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                                    child: const Text('ACCEPT SOS'),
                                  ),
                                ),
                              ],
                            ),
                          ] else if (isAccepted) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => _markArrived(caseId),
                                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryBlue),
                                    child: const Text('MARK ARRIVED'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.phone, color: AppTheme.primaryGreen),
                                  onPressed: () => _callPhone(phone),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.map, color: AppTheme.primaryBlue),
                                  onPressed: () => _openMap(mapUrl, lat, lng),
                                ),
                              ],
                            ),
                          ] else if (isArrived) ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: _notesController,
                                  decoration: const InputDecoration(
                                    labelText: 'Add Clinical Encounter Notes',
                                    border: OutlineInputBorder(),
                                  ),
                                  maxLines: 2,
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton(
                                  onPressed: () => _submitNotes(caseId),
                                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                                  child: const Text('SUBMIT REPORT & CLOSE CASE'),
                                ),
                              ],
                            ),
                          ] else ...[
                            const Row(
                              children: [
                                Icon(Icons.check_circle_outline, color: AppTheme.primaryGreen),
                                SizedBox(width: 8),
                                Text('Encounter Completed & Resolved', style: TextStyle(color: AppTheme.primaryGreen)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
