import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/sms_sos_service.dart';

class AmbulanceDashboard extends StatefulWidget {
  const AmbulanceDashboard({super.key});

  @override
  State<AmbulanceDashboard> createState() => _AmbulanceDashboardState();
}

class _AmbulanceDashboardState extends State<AmbulanceDashboard> {
  List<Map<String, dynamic>> _dispatches = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDispatches();
  }

  Future<void> _loadDispatches() async {
    final alerts = await DBHelper.instance.getTriageQueue();
    // Prioritize active dispatches (Dispatched or Pending)
    final active = alerts.where((a) => a['status'] != 'Resolved').toList();
    if (mounted) {
      setState(() {
        _dispatches = active;
        _isLoading = false;
      });
    }
  }

  void _markArrived(String caseId) async {
    await DBHelper.instance.updateTriageStatus(caseId, 'Arrived', notes: 'Ambulance arrived at patient');
    await _loadDispatches();
  }

  void _completeJob(String caseId) async {
    await DBHelper.instance.updateTriageStatus(caseId, 'Resolved', notes: 'Patient transported to hospital');
    await _loadDispatches();
    if (mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Case Closed'),
          content: const Text('Patient successfully transported to Primary Health Centre. Transport logs updated.'),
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
                'Ambulance Terminal',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22, color: Colors.blueAccent),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _loadDispatches,
                tooltip: 'Refresh Dispatches',
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_dispatches.isEmpty)
            Expanded(
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.airport_shuttle, color: Colors.grey, size: 56),
                        const SizedBox(height: 12),
                        const Text(
                          'No Active Dispatch Orders',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Ambulance unit is on standby. Incoming dispatches will appear here in real-time.',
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
                itemCount: _dispatches.length,
                itemBuilder: (context, index) {
                  final job = _dispatches[index];
                  final caseId = job['id']?.toString() ?? '';
                  final patientName = job['patient_name'] ?? job['user_id'] ?? 'Patient';
                  final emergencyType = job['emergency_type'] ?? 'Emergency';
                  final status = job['status'] ?? 'Pending';
                  final priority = (job['priority'] ?? 'RED').toString().toUpperCase();
                  final unit = job['assigned_unit'] ?? 'Unit Assigned';
                  final lat = (job['latitude'] is num) ? (job['latitude'] as num).toDouble() : 0.0;
                  final lng = (job['longitude'] is num) ? (job['longitude'] as num).toDouble() : 0.0;
                  final mapUrl = job['map_url'] ?? '';

                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Dispatch: $emergencyType',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              Chip(
                                label: Text(status),
                                backgroundColor: AppTheme.primaryBlue.withOpacity(0.1),
                              ),
                            ],
                          ),
                          const Divider(),
                          Text('Patient: $patientName', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('Priority: $priority'),
                          Text('Unit: $unit'),
                          Text('GPS: $lat, $lng'),
                          const SizedBox(height: 16),

                          Row(
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryBlue),
                                onPressed: () => _openMap(mapUrl, lat, lng),
                                icon: const Icon(Icons.navigation, size: 16),
                                label: const Text('GPS ROUTE'),
                              ),
                              const SizedBox(width: 8),
                              if (status == 'Dispatched' || status == 'Pending')
                                ElevatedButton(
                                  onPressed: () => _markArrived(caseId),
                                  child: const Text('MARK ARRIVED'),
                                )
                              else if (status == 'Arrived')
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                                  onPressed: () => _completeJob(caseId),
                                  child: const Text('DELIVERED TO PHC'),
                                ),
                            ],
                          ),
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
