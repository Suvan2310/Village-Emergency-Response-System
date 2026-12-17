import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/database_helper.dart';
import '../../core/services/gps_service.dart';
import '../../core/services/sos_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/hospital_locator_service.dart';
import '../../core/widgets/sos_confirmation_dialog.dart';
import '../first_aid/first_aid_screen.dart';
import '../chat/ai_chat_screen.dart';
import '../auth/registration_screen.dart';
import '../patient/patient_profile_reports_screen.dart';
import '../profile/profile_screen.dart';
import '../hospital/hospital_responder_portal.dart';


class PatientDashboard extends StatefulWidget {
  final Map<String, dynamic>? owner;

  const PatientDashboard({super.key, this.owner});

  @override
  State<PatientDashboard> createState() => _PatientDashboardState();
}

class _PatientDashboardState extends State<PatientDashboard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  Map<String, dynamic>? _deviceOwner;
  List<Map<String, dynamic>> _contacts = [];
  bool _isLoading = true;
  bool _isSosDispatching = false;

  // New Contact Form Controllers
  final _contactFormKey = GlobalKey<FormState>();
  final _contactNameController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  String _selectedContactType = 'Hospital';
  bool _isAddingContact = false;

  // Real-time metadata
  String _gpsCoordsText = 'Acquiring GPS...';
  String _nearestLandmark = '';

  final List<String> _contactTypes = ['Hospital', 'Family', 'ASHA', 'Volunteer'];

  @override
  void initState() {
    super.initState();

    // Pulsating animation for SOS Button
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _loadData();
    _refreshGps();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _contactNameController.dispose();
    _contactPhoneController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    Map<String, dynamic>? owner = widget.owner;
    owner ??= await DBHelper.instance.getDeviceOwner();

    if (owner == null) {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const RegistrationScreen()),
        );
      }
      return;
    }

    final int ownerId = owner['id'] is int
        ? owner['id'] as int
        : (int.tryParse(owner['id']?.toString() ?? '1') ?? 1);

    final contactsList = await DBHelper.instance.getContactsForOwner(ownerId);
    final emergencyList = await DatabaseHelper.instance.getEmergencyContacts(ownerId: ownerId);

    // Merge SQLite records so newly selected real hospitals from Places API appear instantly
    final Map<String, Map<String, dynamic>> contactMap = {};
    for (var c in contactsList) {
      final key = '${c['contact_phone']}_${c['contact_name']}';
      contactMap[key] = c;
    }
    for (var e in emergencyList) {
      final key = '${e['phone'] ?? e['contact_phone']}_${e['name'] ?? e['contact_name']}';
      contactMap[key] = {
        'id': e['id'],
        'owner_id': e['owner_id'] ?? ownerId,
        'contact_name': e['name'] ?? e['contact_name'],
        'contact_phone': e['phone'] ?? e['contact_phone'],
        'contact_type': e['category'] ?? e['contact_type'] ?? 'Hospital',
        'address': e['address'],
        'latitude': e['latitude'],
        'longitude': e['longitude'],
      };
    }

    if (mounted) {
      setState(() {
        _deviceOwner = owner;
        _contacts = contactMap.values.toList();
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshGps() async {
    try {
      final pos = await GPSService.instance.getCurrentLocation();
      if (pos != null && mounted) {
        final landmark = GPSService.instance.getOfflineNearestLandmark(pos.latitude, pos.longitude);
        setState(() {
          _gpsCoordsText = '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}';
          _nearestLandmark = landmark;
        });
      }
    } catch (e) {
      print('GPS refresh error: $e');
    }
  }

  // --- SOS Dispatch Flow & Empty Network Guardrail ---
  void _handleSosTrigger(String category) {
    if (_contacts.isEmpty) {
      _showEmptyNetworkWarning();
      return;
    }
    showSOSConfirmationDialog(
      context,
      category: category,
      patientName: _deviceOwner?['name']?.toString(),
      patientId: _deviceOwner?['id']?.toString(),
      bloodGroup: _deviceOwner?['blood_group']?.toString(),
      onSent: _loadData,
    );
  }

  void _showEmptyNetworkWarning() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Theme(
        data: Theme.of(ctx).copyWith(splashFactory: InkRipple.splashFactory),
        child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.emergencyRed, size: 28),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Emergency Network Empty',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cannot dispatch SOS: Your emergency contacts list is empty.',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            SizedBox(height: 8),
            Text(
              'SOS dispatch has been aborted by safety guardrail. You must save at least one emergency contact or primary hospital before an alert can be dispatched.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('DISMISS'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.emergencyRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _isAddingContact = true;
              });
            },
            icon: const Icon(Icons.person_add, size: 16),
            label: const Text('ADD CONTACT'),
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _triggerSOS(String emergencyType) async {
    if (_contacts.isEmpty) {
      _showEmptyNetworkWarning();
      return;
    }
    if (_isSosDispatching) return;

    setState(() => _isSosDispatching = true);

    // Show Alarm modal
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.emergencyRed,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 70),
              const SizedBox(height: 12),
              const Text(
                'SOS DISPATCH INITIATED',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Broadcasting "$emergencyType" to emergency network...\nGPS: $_gpsCoordsText',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              const CircularProgressIndicator(color: Colors.white),
            ],
          ),
        ),
      ),
    );

    // Execute dynamic SOS SMS dispatch
    await SosService.instance.dispatchEmergencySOS(
      emergencyType: emergencyType,
      context: context,
    );

    // TTS offline voice guidance playback
    final guideCategory = emergencyType == 'Snake Bite' ? 'snake_bite' : 'heart_attack';
    final ttsText = TTSService.instance.getTranslatedText(guideCategory, 'english');
    if (ttsText.isNotEmpty) {
      TTSService.instance.speak(ttsText);
    }

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // Dismiss Dialog
      setState(() => _isSosDispatching = false);
    }
  }

  // --- Add Emergency Contact Flow ---
  Future<void> _handleAddContact() async {
    if (!_contactFormKey.currentState!.validate()) {
      return;
    }

    if (_deviceOwner == null) return;

    final int ownerId = _deviceOwner!['id'] is int
        ? _deviceOwner!['id'] as int
        : (int.tryParse(_deviceOwner!['id']?.toString() ?? '1') ?? 1);

    final String name = _contactNameController.text.trim();
    final String rawPhone = _contactPhoneController.text.trim();
    final String formattedPhone = rawPhone.startsWith('+')
        ? rawPhone
        : (rawPhone.length == 10 ? '+91$rawPhone' : rawPhone);

    final contactData = {
      'owner_id': ownerId,
      'contact_name': name,
      'contact_phone': formattedPhone,
      'contact_type': _selectedContactType,
    };

    try {
      await DBHelper.instance.addEmergencyContact(contactData);

      _contactNameController.clear();
      _contactPhoneController.clear();

      setState(() {
        _isAddingContact = false;
      });

      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added "$name" to emergency network! [Group 48 | e/suvan23]'),
            backgroundColor: AppTheme.primaryGreen,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add contact: $e'),
            backgroundColor: AppTheme.emergencyRed,
          ),
        );
      }
    }
  }

  // --- Delete Contact Flow ---
  Future<void> _handleDeleteContact(int contactId, String contactName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Theme(
        data: Theme.of(ctx).copyWith(splashFactory: InkRipple.splashFactory),
        child: AlertDialog(
        title: const Text('Remove Contact?'),
        content: Text('Remove "$contactName" from your offline emergency network?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emergencyRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('REMOVE'),
          ),
        ],
      ),
      ),
    );

    if (confirmed == true) {
      await DBHelper.instance.deleteEmergencyContact(contactId);
      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Removed "$contactName" from contacts list. [e/suvan23]'),
            backgroundColor: Colors.grey.shade800,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // Direct Phone Call Launcher
  Future<void> _makeCall(String phoneNumber) async {
    final Uri uri = Uri(scheme: 'tel', path: phoneNumber);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not place call to $phoneNumber')),
          );
        }
      }
    } catch (e) {
      print('Call error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final String ownerName = _deviceOwner?['name'] ?? 'Citizen';
    final String ownerPhone = _deviceOwner?['phone'] ?? 'No phone';
    final String ownerLocation = _deviceOwner?['location'] ?? 'Kanuru';

    return Theme(
      data: theme.copyWith(splashFactory: InkRipple.splashFactory),
      child: Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Patient Emergency Console',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            Text(
              'Offline Carrier SMS Dispatch',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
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
                  builder: (_) => PatientProfileReportsScreen(
                    initialUserId: _deviceOwner?['name'] ?? _deviceOwner?['id']?.toString(),
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.medical_services_outlined),
            tooltip: 'First Aid Guides',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const Scaffold(body: FirstAidScreen())),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: 'AI Symptom Checker',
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
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) async {
              if (val == 'reset') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => Theme(
                    data: Theme.of(ctx).copyWith(splashFactory: InkRipple.splashFactory),
                    child: AlertDialog(
                    title: const Text('Reset Device Owner?'),
                    content: const Text(
                      'This will clear the current device registration and all saved contacts.',
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emergencyRed),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('RESET'),
                      ),
                    ],
                  ),
                  ),
                );

                if (confirm == true) {
                  await DBHelper.instance.clearDeviceOwner();
                  if (mounted) {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const RegistrationScreen()),
                      (r) => false,
                    );
                  }
                }
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'reset',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red, size: 18),
                    SizedBox(width: 8),
                    Text('Switch Device Owner / Reset'),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
            color: AppTheme.primaryBlue.withOpacity(0.9),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'PROJECT: Group 48',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'AUTHOR: e/suvan23',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Courier',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadData();
          await _refreshGps();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Device Owner Header Badge Card
              _buildOwnerCard(ownerName, ownerPhone, ownerLocation, isDark),

              const SizedBox(height: 12),

              // Digital Medical Profile & Documents Quick Card
              Card(
                elevation: 2,
                color: isDark ? const Color(0xFF1E293B) : Colors.blue.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: AppTheme.primaryBlue.withOpacity(0.3)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.primaryBlue.withOpacity(0.15),
                    child: const Icon(Icons.medical_information, color: AppTheme.primaryBlue),
                  ),
                  title: const Text(
                    'Digital Medical ID & Reports',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Manage real blood type, allergies, medications & attach documents',
                    style: TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.primaryBlue),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PatientProfileReportsScreen(
                          initialUserId: _deviceOwner?['name'] ?? _deviceOwner?['id']?.toString(),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 16),

              // 2. Main Pulsating SOS Trigger Section
              _buildSosTriggerSection(isDark),

              const SizedBox(height: 24),

              // 3. Quick SOS Category Buttons
              _buildQuickCategories(theme),

              const SizedBox(height: 28),

              // 4. "Manage Emergency Network" Section
              _buildManageNetworkSection(isDark, theme),

              const SizedBox(height: 32),

              // 5. Footer Metadata
              _buildFooterMetadata(isDark),
            ],
          ),
        ),
      ),
    ),
  );
  }

  // --- Device Owner Summary Card ---
  Widget _buildOwnerCard(String name, String phone, String location, bool isDark) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppTheme.primaryBlue.withOpacity(0.12),
              child: const Icon(Icons.person, color: AppTheme.primaryBlue, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryGreen.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'PATIENT',
                          style: TextStyle(
                            color: AppTheme.primaryGreen,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '📍 $location • 📞 $phone',
                    style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'GPS: $_gpsCoordsText${_nearestLandmark.isNotEmpty ? ' ($_nearestLandmark)' : ''}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.primaryBlue, fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, size: 20, color: AppTheme.primaryBlue),
              tooltip: 'Refresh GPS',
              onPressed: _refreshGps,
            ),
          ],
        ),
      ),
    );
  }

  // --- Main SOS Pulsating Button Section ---
  Widget _buildSosTriggerSection(bool isDark) {
    return Column(
      children: [
        Center(
          child: ScaleTransition(
            scale: _pulseAnimation,
            child: GestureDetector(
              onTap: () => _handleSosTrigger('General Emergency'),
              onLongPress: () => _handleSosTrigger('Critical Emergency SOS'),
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  gradient: const RadialGradient(
                    colors: [Color(0xFFFF3B30), Color(0xFFC62828), Color(0xFF8E0000)],
                    radius: 0.85,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.emergencyRed.withOpacity(0.45),
                      blurRadius: 24,
                      spreadRadius: 6,
                    ),
                  ],
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.white, size: 68),
                    SizedBox(height: 6),
                    Text(
                      'SOS EMERGENCY',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'TAP OR HOLD TO DISPATCH',
                      style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _contacts.isNotEmpty
              ? 'Sends instant zero-data carrier SMS to all ${_contacts.length} saved emergency contacts'
              : '⚠️ No emergency contacts configured yet! Add contacts below.',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: _contacts.isNotEmpty
                ? (isDark ? Colors.white60 : Colors.black54)
                : AppTheme.emergencyRed,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // --- Quick Category Grid ---
  Widget _buildQuickCategories(ThemeData theme) {
    final List<Map<String, dynamic>> categories = [
      {'title': 'Snake Bite', 'icon': Icons.pets, 'color': AppTheme.emergencyRed},
      {'title': 'Heart Attack', 'icon': Icons.favorite, 'color': AppTheme.emergencyRed},
      {'title': 'Pregnancy', 'icon': Icons.child_care, 'color': Colors.purple},
      {'title': 'Accident', 'icon': Icons.healing, 'color': AppTheme.warningOrange},
      {'title': 'Severe Bleeding', 'icon': Icons.bloodtype, 'color': AppTheme.emergencyRed},
      {'title': 'Breathing Issue', 'icon': Icons.air, 'color': Colors.blue},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Incident Categories',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 1.15,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final cat = categories[index];
            return Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _handleSosTrigger(cat['title'] as String),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(cat['icon'] as IconData, color: cat['color'] as Color, size: 28),
                      const SizedBox(height: 6),
                      Text(
                        cat['title'] as String,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // --- Live Geoapify Places Medical Network Sheet ---
  Future<void> _showNearbyHospitalsSheet(ThemeData theme, bool isDark) async {
    _refreshGps();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return FutureBuilder<List<NearbyHospital>>(
              future: HospitalLocatorService.instance.fetchNearbyHospitals(
                latitude: GPSService.instance.cachedLatitude,
                longitude: GPSService.instance.cachedLongitude,
              ),
              builder: (ctx, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Container(
                    height: 320,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(color: AppTheme.primaryBlue),
                        const SizedBox(height: 20),
                        const Text(
                          'Querying Real-Time Geoapify Places API...',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Scanning live hospitals & clinics near GPS coordinates (${GPSService.instance.cachedLatitude != null ? "${GPSService.instance.cachedLatitude!.toStringAsFixed(4)}, ${GPSService.instance.cachedLongitude!.toStringAsFixed(4)}" : _gpsCoordsText})...',
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                final hospitals = snapshot.data ?? [];

                return Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.75,
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade400,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(Icons.local_hospital, color: AppTheme.emergencyRed, size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Live Nearby Medical Facilities',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                Text(
                                  'GPS: $_gpsCoordsText • ${hospitals.length} facilities within 15 km',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      if (hospitals.isEmpty)
                        Expanded(
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.location_off, size: 48, color: Colors.grey),
                                const SizedBox(height: 12),
                                const Text(
                                  'No Facilities Found Within Search Radius',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Searched around GPS: $_gpsCoordsText (15 km radius).\nZero-dummy mode: No mock facilities are generated.',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView.separated(
                            itemCount: hospitals.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, idx) {
                              final h = hospitals[idx];
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                                leading: CircleAvatar(
                                  backgroundColor: (h.category.contains('Clinic')
                                          ? const Color(0xFF00897B)
                                          : (h.category.contains('Emergency')
                                              ? AppTheme.emergencyRed
                                              : AppTheme.primaryBlue))
                                      .withOpacity(0.12),
                                  child: Icon(
                                    h.category.contains('Clinic')
                                        ? Icons.medical_services
                                        : (h.category.contains('Emergency')
                                            ? Icons.warning_amber_rounded
                                            : Icons.local_hospital),
                                    color: h.category.contains('Clinic')
                                        ? const Color(0xFF00897B)
                                        : (h.category.contains('Emergency')
                                            ? AppTheme.emergencyRed
                                            : AppTheme.primaryBlue),
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  h.name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: (h.category.contains('Clinic')
                                                    ? const Color(0xFF00897B)
                                                    : (h.category.contains('Emergency')
                                                        ? AppTheme.emergencyRed
                                                        : AppTheme.primaryBlue))
                                                .withOpacity(0.14),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            h.category.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                              color: h.category.contains('Clinic')
                                                  ? const Color(0xFF00897B)
                                                  : (h.category.contains('Emergency')
                                                      ? AppTheme.emergencyRed
                                                      : AppTheme.primaryBlue),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          h.formattedDistance,
                                          style: const TextStyle(fontSize: 11.5, color: AppTheme.primaryBlue, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      h.address,
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'Phone: ${h.phone}',
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                                trailing: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.primaryGreen,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.add, size: 14),
                                  label: const Text('ADD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                  onPressed: () async {
                                    final ownerId = _deviceOwner != null && _deviceOwner!['id'] is int
                                        ? _deviceOwner!['id'] as int
                                        : (int.tryParse(_deviceOwner?['id']?.toString() ?? '1') ?? 1);

                                    await DatabaseHelper.instance.insertEmergencyContact(
                                      h.toSqliteContact(ownerId: ownerId),
                                    );
                                    await _loadData();

                                    if (mounted) {
                                      Navigator.of(modalCtx).pop();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Added "${h.name}" to SQLite Emergency Network!'),
                                          backgroundColor: AppTheme.primaryGreen,
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // --- "Manage Emergency Network" Section ---
  Widget _buildManageNetworkSection(bool isDark, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.connect_without_contact, color: AppTheme.primaryBlue, size: 22),
                const SizedBox(width: 8),
                Text(
                  'Manage Emergency Network',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _showNearbyHospitalsSheet(theme, isDark),
                  icon: const Icon(Icons.travel_explore, size: 15),
                  label: const Text('LIVE PLACES (GPS)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _isAddingContact ? Colors.grey : AppTheme.primaryBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    setState(() => _isAddingContact = !_isAddingContact);
                  },
                  icon: Icon(_isAddingContact ? Icons.close : Icons.person_add_alt_1, size: 15),
                  label: Text(_isAddingContact ? 'CANCEL' : 'MANUAL', style: const TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Add Contact Collapsible Form
        if (_isAddingContact) ...[
          Card(
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppTheme.primaryBlue, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _contactFormKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Add New Emergency Contact',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.primaryBlue),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'This person will automatically receive your offline SMS SOS broadcasts with GPS coordinates.',
                      style: TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 14),

                    // 1. Contact Name
                    TextFormField(
                      controller: _contactNameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Contact Name *',
                        hintText: 'e.g. Local PHC or Dr. Rao',
                        prefixIcon: const Icon(Icons.person_outline, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      validator: (val) =>
                          (val == null || val.trim().isEmpty) ? 'Please enter a contact name' : null,
                    ),

                    const SizedBox(height: 12),

                    // 2. Contact Phone Number
                    TextFormField(
                      controller: _contactPhoneController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Phone Number *',
                        hintText: 'e.g. 9876543210',
                        prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter phone number';
                        }
                        final clean = val.replaceAll('+', '').trim();
                        if (clean.length < 10) {
                          return 'Enter valid 10-digit number';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 12),

                    // 3. Contact Type Dropdown
                    DropdownButtonFormField<String>(
                      value: _selectedContactType,
                      decoration: InputDecoration(
                        labelText: 'Contact Type *',
                        prefixIcon: const Icon(Icons.category_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      items: _contactTypes.map((type) {
                        return DropdownMenuItem(
                          value: type,
                          child: Row(
                            children: [
                              Icon(_getContactTypeIcon(type), size: 18, color: _getContactTypeColor(type)),
                              const SizedBox(width: 8),
                              Text(type, style: const TextStyle(fontSize: 14)),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedContactType = val);
                      },
                    ),

                    const SizedBox(height: 16),

                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _handleAddContact,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('SAVE EMERGENCY CONTACT', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Contacts List View
        if (_contacts.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            color: isDark ? const Color(0xFF1E1E1E) : Colors.amber.shade50,
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Icon(Icons.contact_phone_outlined, size: 40, color: Colors.orange.shade800),
                  const SizedBox(height: 8),
                  const Text(
                    'No Emergency Contacts Configured',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Add at least one hospital, ASHA coordinator, or family member to enable direct zero-data SMS alerts.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _showNearbyHospitalsSheet(theme, isDark),
                    icon: const Icon(Icons.travel_explore, size: 20),
                    label: const Text('AUTO-FIND HOSPITALS (LIVE GPS)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => setState(() => _isAddingContact = true),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+ Manual Contact Entry'),
                  ),
                ],
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _contacts.length,
            itemBuilder: (context, index) {
              final contact = _contacts[index];
              final int contactId = contact['id'] as int;
              final String name = contact['contact_name'] ?? 'Contact';
              final String phone = contact['contact_phone'] ?? '';
              final String type = contact['contact_type'] ?? 'Hospital';
              final Color typeColor = _getContactTypeColor(type);
              final IconData typeIcon = _getContactTypeIcon(type);

              return Card(
                elevation: 1.5,
                margin: const EdgeInsets.symmetric(vertical: 5.0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: typeColor.withOpacity(0.12),
                    child: Icon(typeIcon, color: typeColor, size: 22),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: typeColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          type.toUpperCase(),
                          style: TextStyle(color: typeColor, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        phone,
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: 'Courier',
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      if (contact['address'] != null && contact['address'].toString().trim().isNotEmpty)
                        Text(
                          contact['address'].toString(),
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.call, color: AppTheme.primaryGreen, size: 22),
                        tooltip: 'Call $name',
                        onPressed: () => _makeCall(phone),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 22),
                        tooltip: 'Delete Contact',
                        onPressed: () => _handleDeleteContact(contactId, name),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  // --- Footer Metadata ---
  Widget _buildFooterMetadata(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Project Affiliation: Group 48',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryBlue,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Author Tag: e/suvan23',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Courier',
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Smart Rural Emergency System • Local SQLite + Offline SMS Dispatch',
            style: TextStyle(
              fontSize: 10,
              color: isDark ? Colors.white30 : Colors.black38,
            ),
          ),
        ],
      ),
    );
  }

  IconData _getContactTypeIcon(String type) {
    final lower = type.toLowerCase();
    if (lower.contains('hospital')) {
      return Icons.local_hospital;
    } else if (lower.contains('clinic') || lower.contains('phc')) {
      return Icons.medical_services;
    } else if (lower.contains('emergency')) {
      return Icons.warning_amber_rounded;
    } else if (lower.contains('family')) {
      return Icons.family_restroom;
    } else if (lower.contains('asha')) {
      return Icons.health_and_safety;
    } else if (lower.contains('volunteer')) {
      return Icons.volunteer_activism;
    }
    return Icons.contact_phone;
  }

  Color _getContactTypeColor(String type) {
    final lower = type.toLowerCase();
    if (lower.contains('hospital')) {
      return const Color(0xFFD32F2F);
    } else if (lower.contains('clinic') || lower.contains('phc')) {
      return const Color(0xFF00897B);
    } else if (lower.contains('emergency')) {
      return const Color(0xFFE53935);
    } else if (lower.contains('family')) {
      return const Color(0xFF1976D2);
    } else if (lower.contains('asha')) {
      return const Color(0xFF2E7D32);
    } else if (lower.contains('volunteer')) {
      return const Color(0xFFE65100);
    }
    return Colors.blueGrey;
  }
}
