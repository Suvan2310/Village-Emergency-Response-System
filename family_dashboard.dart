import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/sms_sos_service.dart';

class FamilyDashboard extends StatefulWidget {
  const FamilyDashboard({super.key});

  @override
  State<FamilyDashboard> createState() => _FamilyDashboardState();
}

class _FamilyDashboardState extends State<FamilyDashboard> {
  Map<String, dynamic>? _ownerProfile;
  List<Map<String, dynamic>> _alertHistory = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFamilyData();
  }

  Future<void> _loadFamilyData() async {
    final owner = await DBHelper.instance.getDeviceOwner();
    final alerts = await DBHelper.instance.getTriageQueue();

    if (mounted) {
      setState(() {
        _ownerProfile = owner;
        _alertHistory = alerts;
        _isLoading = false;
      });
    }
  }

  Future<void> _callPatient(String phone) async {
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
    final patientName = _ownerProfile?['name'] ?? 'Family Member';
    final patientPhone = _ownerProfile?['phone'] ?? '';
    final patientLocation = _ownerProfile?['location'] ?? 'Registered Home';

    final latestAlert = _alertHistory.isNotEmpty ? _alertHistory.first : null;
    final hasActiveAlert = latestAlert != null && latestAlert['status'] != 'Resolved';

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Family Coordination Console',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22, color: Colors.blue[900]),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _loadFamilyData,
                tooltip: 'Refresh Status',
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else ...[
            // Active Patient Alert Status Card
            Card(
              color: hasActiveAlert ? Colors.red[50] : Colors.green[50],
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          patientName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black87),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: hasActiveAlert ? AppTheme.emergencyRed : AppTheme.primaryGreen,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            hasActiveAlert ? (latestAlert['status'] ?? 'SOS Active') : 'Safe / Monitored',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Text('Village Location: $patientLocation', style: const TextStyle(color: Colors.black87)),
                    Text('Registered Contact: $patientPhone', style: const TextStyle(color: Colors.black87)),
                    if (hasActiveAlert) ...[
                      const SizedBox(height: 4),
                      Text('Emergency: ${latestAlert['emergency_type'] ?? 'Emergency Alert'}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                      Text('Assigned Unit: ${latestAlert['assigned_unit'] ?? 'Dispatching...'}', style: const TextStyle(color: Colors.black87)),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _callPatient(patientPhone),
                            icon: const Icon(Icons.phone),
                            label: const Text('CALL PATIENT'),
                          ),
                        ),
                        if (hasActiveAlert) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                final lat = (latestAlert['latitude'] is num) ? (latestAlert['latitude'] as num).toDouble() : 0.0;
                                final lng = (latestAlert['longitude'] is num) ? (latestAlert['longitude'] as num).toDouble() : 0.0;
                                _openMap(latestAlert['map_url'] ?? '', lat, lng);
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                              icon: const Icon(Icons.navigation),
                              label: const Text('NAVIGATE'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Emergency Logs / Timeline from SQLite
            Text(
              'Real-Time Emergency Timeline (${_alertHistory.length})',
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),

            if (_alertHistory.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'No emergency incidents logged on this device.',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: _alertHistory.length,
                  itemBuilder: (context, index) {
                    final item = _alertHistory[index];
                    final time = item['received_at']?.toString().substring(0, 16) ?? '';
                    final emergencyType = item['emergency_type'] ?? 'Emergency';
                    final status = item['status'] ?? 'Pending';
                    final assigned = item['assigned_unit'];

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blue[100],
                          child: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                        title: Text('$emergencyType • Status: $status', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text('Time: $time ${assigned != null ? '• Unit: $assigned' : ''}'),
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
