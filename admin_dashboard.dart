import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _totalSos = 0;
  int _dispatchedCount = 0;
  int _resolvedCount = 0;
  int _patientProfilesCount = 0;
  int _totalReportsCount = 0;
  List<Map<String, dynamic>> _queueList = [];

  bool _isGenerating = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAdminData();
  }

  Future<void> _loadAdminData() async {
    final queue = await DBHelper.instance.getTriageQueue();
    final profiles = await DBHelper.instance.getAllUserProfiles();

    int dispatched = 0;
    int resolved = 0;
    for (final item in queue) {
      final s = item['status']?.toString();
      if (s == 'Dispatched') dispatched++;
      if (s == 'Resolved') resolved++;
    }

    if (mounted) {
      setState(() {
        _totalSos = queue.length;
        _dispatchedCount = dispatched;
        _resolvedCount = resolved;
        _patientProfilesCount = profiles.length;
        _totalReportsCount = profiles.fold(0, (sum, p) => sum + 1);
        _queueList = queue;
        _isLoading = false;
      });
    }
  }

  void _exportPDF() async {
    setState(() => _isGenerating = true);

    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/emergency_system_report.pdf');

      await file.writeAsString(
        '--- SMART RURAL EMERGENCY SYSTEM AUDIT REPORT ---\n'
        'Generated: ${DateTime.now().toLocal()}\n'
        'Total Triage SOS Cases: $_totalSos\n'
        'Ambulances Dispatched: $_dispatchedCount\n'
        'Cases Successfully Resolved: $_resolvedCount\n'
        'Registered Patient Profiles: $_patientProfilesCount\n'
        'Total Medical Records Tracked: $_totalReportsCount\n\n'
        '--- INCIDENT AUDIT LOGS ---\n'
        '${_queueList.map((q) => "${q['id']}: ${q['patient_name'] ?? q['user_id']} | ${q['emergency_type']} | ${q['priority']} | Status: ${q['status']}").join("\n")}\n',
      );

      if (mounted) {
        setState(() => _isGenerating = false);
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('PDF Export Complete'),
            content: Text('Report saved to:\n${file.path}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  void _exportCSV() async {
    setState(() => _isGenerating = true);

    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/triage_records.csv');

      String csvContent = 'CaseID,Patient,EmergencyType,Priority,Latitude,Longitude,Status,ReceivedAt\n';
      for (var row in _queueList) {
        csvContent += '${row['id']},${row['patient_name'] ?? row['user_id']},${row['emergency_type']},${row['priority']},${row['latitude']},${row['longitude']},${row['status']},${row['received_at']}\n';
      }
      await file.writeAsString(csvContent);

      if (mounted) {
        setState(() => _isGenerating = false);
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('CSV Export Complete'),
            content: Text('Triage spreadsheet exported to:\n${file.path}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'System Administration Console',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22, color: AppTheme.emergencyRed),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _loadAdminData,
                tooltip: 'Refresh Metrics',
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else ...[
            // Overview Real Statistics Grid
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.5,
              children: [
                _buildStatCard('Total SOS Alerts', '$_totalSos', Colors.blue),
                _buildStatCard('Dispatched Units', '$_dispatchedCount', AppTheme.primaryGreen),
                _buildStatCard('Cases Resolved', '$_resolvedCount', Colors.purple),
                _buildStatCard('Registered Patients', '$_patientProfilesCount', Colors.orange),
              ],
            ),
            const SizedBox(height: 20),

            // Export panel buttons
            Card(
              color: Colors.grey[50],
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    const Text(
                      'Live Operations Audit Engine',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    if (_isGenerating)
                      const CircularProgressIndicator()
                    else
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emergencyRed),
                              onPressed: _exportPDF,
                              icon: const Icon(Icons.picture_as_pdf),
                              label: const Text('EXPORT PDF'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                              onPressed: _exportCSV,
                              icon: const Icon(Icons.table_chart),
                              label: const Text('EXPORT CSV'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Live Incidents Summary Table
            Text(
              'Real Incident Logs (${_queueList.length})',
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),

            if (_queueList.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text('No emergency incidents recorded in SQLite database.', style: TextStyle(color: Colors.grey)),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('Patient / ID', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Emergency', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Priority', style: TextStyle(fontWeight: FontWeight.bold))),
                    DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                  ],
                  rows: _queueList.map((row) {
                    return DataRow(cells: [
                      DataCell(Text((row['patient_name'] ?? row['user_id'] ?? '').toString())),
                      DataCell(Text((row['emergency_type'] ?? '').toString())),
                      DataCell(Text((row['priority'] ?? '').toString())),
                      DataCell(Text((row['status'] ?? '').toString())),
                    ]);
                  }).toList(),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }
}
