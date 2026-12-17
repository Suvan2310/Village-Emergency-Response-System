import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/sync_service.dart';
import '../patient/patient_profile_reports_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _userData;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final supabaseUserId = SupabaseService.instance.currentUserId;
    final patientId = supabaseUserId ?? currentUser?.uid;
    
    Map<String, dynamic>? user;
    if (patientId != null) {
      user = await DBHelper.instance.getUser(patientId);
    }
    setState(() {
      _userData = user;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_userData == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(
          child: Text('No offline user profile found. Please log in first.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Medical ID'),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Medical ID Card Graphic
            Card(
              color: Colors.red[900],
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16.0),
                side: const BorderSide(color: Colors.white, width: 2.0),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.health_and_safety, color: Colors.white, size: 30),
                            SizedBox(width: 8),
                            Text(
                              'MEDICAL ID',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _userData!['bloodGroup'] ?? 'Unknown',
                            style: TextStyle(
                              color: Colors.red[900],
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      _userData!['name'] ?? 'Guest Patient',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ID: ${_userData!['medicalId'] ?? 'PENDING'}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontFamily: 'Courier',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildCardMetaItem('AGE/GENDER', '${_userData!['age']} / ${_userData!['gender']}'),
                        _buildCardMetaItem('ROLE', _userData!['role']?.toUpperCase() ?? 'PATIENT'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildCardMetaItem(
                      'EMERGENCY CONTACTS',
                      _userData!['emergencyContacts'] ?? 'Not Specified',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Profile Details Metadata
            Text(
              'Detailed Information',
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 8),

            _buildDetailTile(Icons.medical_services, 'Medical Conditions', _userData!['medicalConditions'] ?? 'None Reported'),
            _buildDetailTile(Icons.warning, 'Allergies', _userData!['allergies'] ?? 'None Reported'),
            _buildDetailTile(Icons.home, 'Village / Location', '${_userData!['village']}, ${_userData!['district']}, ${_userData!['state']}'),
            _buildDetailTile(Icons.my_location, 'Home GPS Coordinates', '${_userData!['latitude']}, ${_userData!['longitude']}'),
            _buildDetailTile(Icons.translate, 'Language Preference', _userData!['language'] ?? 'English'),
            
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientProfileReportsScreen(
                      initialUserId: _userData?['id']?.toString() ?? _userData?['name'],
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.folder_shared_outlined),
              label: const Text('MANAGE MEDICAL REPORTS & UPLOADS', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppTheme.primaryGreen),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () async {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Starting background sync with cloud...')),
                );
                await SyncService.instance.syncAllPendingData();
                await _loadProfile();
              },
              icon: const Icon(Icons.sync_outlined, color: AppTheme.primaryGreen),
              label: const Text('SYNC PROFILE & REPORTS TO CLOUD', style: TextStyle(color: AppTheme.primaryGreen, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardMetaItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailTile(IconData icon, String title, String value) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        leading: Icon(icon, color: AppTheme.primaryBlue),
        title: Text(
          title,
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          value,
          style: theme.textTheme.bodyLarge,
        ),
      ),
    );
  }
}
