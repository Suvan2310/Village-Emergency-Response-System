import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/sms_sos_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/network_service.dart';
import '../../core/services/gps_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/widgets/sos_confirmation_dialog.dart';

import '../first_aid/first_aid_screen.dart';
import '../chat/ai_chat_screen.dart';
import '../profile/profile_screen.dart';
import '../patient/patient_profile_reports_screen.dart';
import '../hospital/hospital_responder_portal.dart';

// Import dashboards
import '../dashboards/patient_dashboard.dart';
import '../dashboards/asha_dashboard.dart';
import '../dashboards/volunteer_dashboard.dart';
import '../dashboards/family_dashboard.dart';
import '../dashboards/ambulance_dashboard.dart';
import '../dashboards/hospital_dashboard.dart';
import '../dashboards/admin_dashboard.dart';

class HomeScreen extends StatefulWidget {
  final String userRole;
  const HomeScreen({super.key, required this.userRole});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  int _currentIndex = 0;
  
  // Real-time metrics
  String _networkText = 'Checking...';
  Color _networkColor = Colors.orange;
  String _locationText = 'Acquiring GPS...';
  String _latLonText = '';
  
  @override
  void initState() {
    super.initState();
    
    // Set up pulsating animation for Emergency button
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _monitorStatus();
  }

  void _monitorStatus() async {
    // 1. Network monitor listener
    NetworkService.instance.addListener(() {
      if (mounted) {
        setState(() {
          _networkText = NetworkService.instance.isOnline ? 'Online' : 'Offline';
          _networkColor = NetworkService.instance.isOnline ? AppTheme.primaryGreen : AppTheme.emergencyRed;
        });
      }
    });

    // 2. Initial GPS update
    final pos = await GPSService.instance.getCurrentLocation();
    if (pos != null) {
      final landmark = GPSService.instance.getOfflineNearestLandmark(pos.latitude, pos.longitude);
      if (mounted) {
        setState(() {
          _locationText = 'Ramapuram Village';
          _latLonText = '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)} ($landmark)';
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _locationText = 'Location Services Off';
        });
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  // Trigger absolute emergency sequence
  void _triggerEmergencySOS(String type) async {
    // Show visual alarm modal
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: AppTheme.emergencyRed,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 80),
                const SizedBox(height: 16),
                const Text(
                  'SOS ACTIVATED',
                  style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Triggering cellular SMS dispatch for $type...',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                const CircularProgressIndicator(color: Colors.white),
              ],
            ),
          ),
        );
      },
    );

    // Get location
    final pos = await GPSService.instance.getCurrentLocation() ?? 
        Position(
          latitude: 17.3850, longitude: 78.4867, 
          timestamp: DateTime.now(), accuracy: 1.0, altitude: 1.0, 
          altitudeAccuracy: 1.0, heading: 0.0, headingAccuracy: 1.0, 
          speed: 0.0, speedAccuracy: 1.0
        );

    // Fetch currently authenticated user
    final currentUser = FirebaseAuth.instance.currentUser;
    final supabaseUserId = SupabaseService.instance.currentUserId;
    final patientId = supabaseUserId ?? currentUser?.uid ?? 'guest_user';

    final owner = await DBHelper.instance.getDeviceOwner();
    Map<String, dynamic>? userProfile = await DBHelper.instance.getUserProfile(patientId);
    final patientName = userProfile?['name'] ?? owner?['name'] ?? 'Emergency Patient';
    final bloodGroup = userProfile?['blood_group'] ?? 'O+';
    final village = userProfile?['village'] ?? owner?['location'] ?? 'Emergency Sector';

    // Determine priority
    String severity = 'Red';
    if (type == 'Pregnancy' || type == 'Breathing Problem') severity = 'Orange';
    if (type == 'Bleeding' || type == 'Burn') severity = 'Yellow';

    // Local DB save
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final shortMsgId = id.substring(id.length - 4); // 4-digit ID e.g. 9842

    final localSOS = {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'type': type,
      'severity': severity,
      'latitude': pos.latitude,
      'longitude': pos.longitude,
      'village': village,
      'timestamp': DateTime.now().toLocal().toString().substring(0, 19),
      'smsSent': 0,
      'apiSynced': 0,
      'notes': 'SOS triggered via emergency pipeline'
    };
    await DBHelper.instance.saveEmergency(localSOS);

    // If online, also log to Supabase telemetry gateway
    if (NetworkService.instance.isOnline) {
      final supabaseLogged = await SupabaseService.instance.logEmergencyTelemetry(localSOS);
      if (supabaseLogged) {
        localSOS['apiSynced'] = 1;
        await DBHelper.instance.saveEmergency(localSOS);
      }
    }

    // 1. Direct Cellular Offline SMS SOS Pipeline with Delimited Serializer & Cloud Report Link:
    // Format: "USER_ID;LAT,LNG;INTENT;PRIORITY;https://maps.google.com/?q=LAT,LNG;CLOUD_REPORT_URL"
    final cloudReportUrl = await StorageService.instance.getLatestPatientReportUrl(patientName);

    final smsDispatched = await SMSSOSService.instance.triggerSmsSosPipeline(
      lat: pos.latitude,
      lon: pos.longitude,
      category: type,
      name: patientName,
      bloodGroup: bloodGroup,
      customMsgId: shortMsgId,
      cloudReportUrl: cloudReportUrl,
      context: context,
    );

    debugPrint('SMSSOSService: Dispatched semicolon-delimited SOS SMS with Cloud Report Link ($cloudReportUrl). Result: $smsDispatched');

    // TTS offline guidance vocalization
    final ttsText = TTSService.instance.getTranslatedText(
      type == 'Snake Bite' ? 'snake_bite' : 'heart_attack', 
      'english'
    );
    if (ttsText.isNotEmpty) {
      await TTSService.instance.speak(ttsText);
    }

    // Dismiss Alert dialog
    if (mounted) {
      Navigator.of(context).pop();
      final failedMessage = SMSSOSService.instance.ackStateNotifier.value.message;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            smsDispatched 
              ? 'SOS SMS Transmitted! Awaiting Command ACK.' 
              : (failedMessage.isNotEmpty
                  ? failedMessage
                  : 'SOS saved locally. SMS carrier dispatch pending retry.'),
          ),
          backgroundColor: smsDispatched ? AppTheme.primaryGreen : AppTheme.emergencyRed,
        ),
      );
    }
  }

  /// Interactive Live SMS SOS & Silent Reverse ACK Banner
  Widget _buildLiveSmsAckBanner() {
    return ValueListenableBuilder<SmsAckState>(
      valueListenable: SMSSOSService.instance.ackStateNotifier,
      builder: (context, state, child) {
        if (state.status == SmsStatus.idle) {
          return const SizedBox.shrink();
        }

        Color bgColor;
        Color borderColor;
        IconData icon;
        String title;
        String subtitle = state.message;

        switch (state.status) {
          case SmsStatus.uploading:
            bgColor = Colors.blue.shade900.withOpacity(0.9);
            borderColor = Colors.blue.shade400;
            icon = Icons.cloud_upload_outlined;
            title = 'Uploading Medical Record to Cloud...';
            break;
          case SmsStatus.uploadSuccess:
            bgColor = Colors.teal.shade900.withOpacity(0.9);
            borderColor = Colors.teal.shade400;
            icon = Icons.cloud_done_outlined;
            title = 'Medical Record Verified [sb:token_verified]';
            break;
          case SmsStatus.sending:
            bgColor = Colors.amber.shade900.withOpacity(0.9);
            borderColor = Colors.amber.shade400;
            icon = Icons.cell_tower;
            title = 'Sending SOS Alert via Cellular Radio...';
            break;
          case SmsStatus.sent:
            bgColor = const Color(0xFF0D2538).withOpacity(0.95);
            borderColor = Colors.cyan.shade400;
            icon = Icons.mark_email_read_outlined;
            title = 'Alert Transmitted via Cellular Network';
            subtitle = 'Payload broadcasted. Listening for reverse responder ACK...';
            break;
          case SmsStatus.ackReceived:
            bgColor = const Color(0xFF064E3B).withOpacity(0.95); // Deep emerald
            borderColor = const Color(0xFF10B981); // Emerald 500
            icon = Icons.local_hospital_outlined;
            title = 'Help En Route! Assigned: ${state.unitId}';
            subtitle = 'Responder is moving to your GPS. Estimated Arrival: ${state.eta}';
            break;
          case SmsStatus.failed:
            bgColor = const Color(0xFF450A0A).withOpacity(0.95);
            borderColor = Colors.red.shade400;
            icon = Icons.error_outline;
            title = 'Cellular Transmission Error';
            break;
          default:
            return const SizedBox.shrink();
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: borderColor.withOpacity(0.3),
                blurRadius: 12,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: borderColor, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    if (state.status == SmsStatus.ackReceived) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'UNIT: ${state.unitId} • ETA: ${state.eta}',
                              style: const TextStyle(
                                color: Color(0xFF6EE7B7),
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              backgroundColor: Colors.white12,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => SMSSOSService.instance.resetState(),
                            child: const Text('Dismiss', style: TextStyle(color: Colors.white, fontSize: 11)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHomeContent() {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live SMS SOS & Silent Reverse ACK Banner
          _buildLiveSmsAckBanner(),



          // Network & Status Metrics Bar
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStatusIndicator(
                    Icons.wifi, 
                    _networkText, 
                    _networkColor
                  ),
                  _buildStatusIndicator(
                    Icons.gps_fixed, 
                    _latLonText.isNotEmpty ? 'GPS Active' : 'No GPS', 
                    _latLonText.isNotEmpty ? AppTheme.primaryGreen : Colors.grey
                  ),
                  _buildStatusIndicator(
                    Icons.battery_charging_full, 
                    '84%', 
                    AppTheme.primaryGreen
                  ),
                  _buildStatusIndicator(
                    Icons.cloud, 
                    'Sunny, 32°C', 
                    Colors.blue
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Pulsating SOS Trigger Button
          Center(
            child: ScaleTransition(
              scale: _pulseAnimation,
              child: GestureDetector(
                onLongPress: () => showSOSConfirmationDialog(context, category: 'General Emergency'),
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    color: AppTheme.emergencyRed,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.emergencyRed.withOpacity(0.5),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.white, size: 70),
                      SizedBox(height: 8),
                      Text(
                        'SOS EMERGENCY',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'HOLD 2 SECS',
                        style: TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),

          // Village location metadata card
          Card(
            color: theme.brightness == Brightness.dark ? const Color(0xFF2C2C2C) : Colors.blue[50],
            child: ListTile(
              leading: const Icon(Icons.location_on, color: AppTheme.primaryBlue, size: 30),
              title: Text(
                _locationText, 
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)
              ),
              subtitle: Text(_latLonText.isNotEmpty ? _latLonText : 'Acquiring high accuracy coordinates...'),
            ),
          ),
          const SizedBox(height: 20),

          // Quick Emergency Category Icons
          Text(
            'Quick SOS Categories',
            style: theme.textTheme.headlineMedium?.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: [
              _buildCategoryBtn(Icons.pets, 'Snake Bite'),
              _buildCategoryBtn(Icons.favorite, 'Heart Attack'),
              _buildCategoryBtn(Icons.pregnant_woman, 'Pregnancy'),
              _buildCategoryBtn(Icons.healing, 'Accident'),
              _buildCategoryBtn(Icons.local_fire_department, 'Burn'),
              _buildCategoryBtn(Icons.health_and_safety, 'Breathing Problem'),
              _buildCategoryBtn(Icons.bolt, 'Electric Shock'),
              _buildCategoryBtn(Icons.science, 'Poisoning'),
              _buildCategoryBtn(Icons.warning_amber_rounded, 'Animal Attack'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIndicator(IconData icon, String text, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildCategoryBtn(IconData icon, String title) {
    return Card(
      elevation: 3,
      child: InkWell(
        onTap: () => showSOSConfirmationDialog(context, category: title),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppTheme.emergencyRed, size: 32),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _getDynamicDashboard() {
    switch (widget.userRole.toLowerCase()) {
      case 'patient':
        return const PatientDashboard();
      case 'asha worker':
      case 'asha':
        return const ASHADashboard();
      case 'volunteer':
        return const VolunteerDashboard();
      case 'family member':
      case 'family':
        return const FamilyDashboard();
      case 'ambulance driver':
      case 'ambulance':
        return const AmbulanceDashboard();
      case 'hospital admin':
      case 'hospital_admin':
        return const HospitalDashboard();
      case 'system admin':
      case 'admin':
        return const AdminDashboard();
      default:
        return const PatientDashboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      _buildHomeContent(),
      const FirstAidScreen(),
      const AIChatScreen(),
      _getDynamicDashboard(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Rural Emergency'),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Profile',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.folder_shared_outlined),
            tooltip: 'My Medical Profile & Reports',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PatientProfileReportsScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: 'AI Symptom Checker & Chat',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const Scaffold(body: AIChatScreen())),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.assignment_turned_in_outlined),
            tooltip: 'Responder & Triage Acknowledgment',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HospitalResponderPortal()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications_active),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('No active push notifications.')),
              );
            },
          ),
        ],
      ),
      body: screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: AppTheme.primaryBlue,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'SOS'),
          const BottomNavigationBarItem(icon: Icon(Icons.medical_services_outlined), label: 'First Aid'),
          const BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'AI Chat'),
          BottomNavigationBarItem(
            icon: const Icon(Icons.dashboard_customize_outlined), 
            label: widget.userRole == 'Patient' ? 'Profile' : 'Dashboard'
          ),
        ],
      ),
    );
  }
}
