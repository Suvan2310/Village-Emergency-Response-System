import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/gps_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/storage_service.dart';
import '../dashboards/patient_dashboard.dart';
import '../home/home_screen.dart';
import '../hospital/hospital_responder_portal.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController(text: 'Kanuru');

  String _selectedRole = 'Patient';
  bool _isLoading = false;
  String _gpsStatusText = 'Fetching GPS...';

  final List<Map<String, String>> _roleOptions = [
    {
      'value': 'Patient',
      'label': 'Patient / Village Resident',
      'icon': 'personal_injury',
      'desc': 'Trigger SOS alerts, manage emergency network & view first aid'
    },
    {
      'value': 'ASHA',
      'label': 'ASHA Healthcare Worker',
      'icon': 'medical_services',
      'desc': 'Triage emergency cases, coordinate local response & submit notes'
    },
    {
      'value': 'Hospital_Admin',
      'label': 'Hospital Administrator',
      'icon': 'local_hospital',
      'desc': 'Manage bed availability, duty doctors & ambulance routing'
    },
  ];

  @override
  void initState() {
    super.initState();
    _detectLocation();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    try {
      final pos = await GPSService.instance.getCurrentLocation();
      if (pos != null && mounted) {
        final landmark = GPSService.instance.getOfflineNearestLandmark(pos.latitude, pos.longitude);
        setState(() {
          _gpsStatusText = 'GPS Active: ${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)} ($landmark)';
        });
      } else if (mounted) {
        setState(() {
          _gpsStatusText = 'GPS: Defaulting to local village coordinates';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsStatusText = 'GPS: Ready';
        });
      }
    }
  }

  Future<void> _handleRegistration() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    final String name = _nameController.text.trim();
    final String rawPhone = _phoneController.text.trim();
    final String location = _locationController.text.trim().isNotEmpty 
        ? _locationController.text.trim() 
        : 'Kanuru';

    // Format phone with country code if not already formatted
    final String formattedPhone = rawPhone.startsWith('+') 
        ? rawPhone 
        : (rawPhone.length == 10 ? '+91$rawPhone' : rawPhone);

    try {
      // 1. Initialize a valid Supabase authentication session (e.g. anonymous sign-in or session/anon key header map)
      // so that the 'authorization' header requirement is always satisfied.
      Session? session;
      String? supabaseUid;
      try {
        session = await SupabaseService.instance.ensureValidSession(
          userMetadata: {
            'name': name,
            'phone': formattedPhone,
            'role': _selectedRole,
            'location': location,
            'registered_at': DateTime.now().toIso8601String(),
          },
        );
        supabaseUid = session?.user.id ?? SupabaseService.instance.currentUserId;
        debugPrint('🔑 [Registration] Supabase auth session initialized. UID: $supabaseUid, active: ${session != null}');
      } catch (authError) {
        debugPrint('⚠️ [Registration] Supabase auth session initialization notice: $authError');
      }

      // 2. Generate unique identifier and linked storage folder path
      final String timestampStr = DateTime.now().millisecondsSinceEpoch.toString();
      final String cleanPhone = formattedPhone.replaceAll(RegExp(r'[^0-9]'), '');
      final String cleanName = name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
      final String uniqueIdentifier = (supabaseUid != null && supabaseUid.isNotEmpty)
          ? supabaseUid
          : 'owner_${cleanPhone.isNotEmpty ? cleanPhone : cleanName}_$timestampStr';

      final String storageFolderPath = 'patients/$uniqueIdentifier';
      debugPrint('📁 [Registration] Linked storage folder path: "$storageFolderPath" for uniqueId: "$uniqueIdentifier"');

      final ownerData = {
        'name': name,
        'phone': formattedPhone,
        'role': _selectedRole,
        'location': location,
        'is_registered': 1,
        'unique_id': uniqueIdentifier,
        'storage_folder_path': storageFolderPath,
        'storage_path': storageFolderPath,
        'supabase_uid': supabaseUid ?? '',
      };

      final int ownerId = await DBHelper.instance.registerDeviceOwner(ownerData);
      print("Device owner registered with ID: $ownerId, Unique ID: $uniqueIdentifier");

      // 3. Persist patient profile in dedicated user_profile table with linked storage folder path
      await DBHelper.instance.saveUserProfile({
        'user_id': uniqueIdentifier,
        'name': name,
        'phone': formattedPhone,
        'age': 30,
        'gender': 'Unspecified',
        'blood_group': 'O+',
        'allergies': 'None',
        'chronic_conditions': 'None',
        'current_medications': 'None reported',
        'emergency_contacts': formattedPhone,
        'village': location,
        'district': 'Krishna',
        'state': 'Andhra Pradesh',
        'storage_folder_path': storageFolderPath,
        'unique_id': uniqueIdentifier,
        'synced': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      // Also mirror into local users table for backward compatibility
      await DBHelper.instance.saveUser({
        'id': uniqueIdentifier,
        'name': name,
        'age': 30,
        'gender': 'Unspecified',
        'bloodGroup': 'Universal',
        'medicalConditions': 'None',
        'allergies': 'None',
        'emergencyContacts': formattedPhone,
        'village': location,
        'district': 'Krishna',
        'state': 'Andhra Pradesh',
        'latitude': 16.5062,
        'longitude': 80.6480,
        'language': 'English',
        'medicalId': 'EMERGENCY-ID-$ownerId',
        'role': _selectedRole,
        'isSynced': 0,
      });

      // 4. Persist device owner's profile info locally into SharedPreferences
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('device_owner_unique_id', uniqueIdentifier);
        await prefs.setString('device_owner_storage_folder_path', storageFolderPath);
        await prefs.setString('device_owner_name', name);
        await prefs.setString('device_owner_phone', formattedPhone);
        await prefs.setString('device_owner_role', _selectedRole);
        await prefs.setString('device_owner_location', location);
        if (supabaseUid != null) {
          await prefs.setString('device_owner_supabase_uid', supabaseUid);
        }
        debugPrint('💾 [Registration] Device owner profile & storage folder path "$storageFolderPath" persisted locally in SharedPreferences.');
      } catch (prefsErr) {
        debugPrint('⚠️ [Registration] SharedPreferences save notice: $prefsErr');
      }

      // Also attempt remote profile sync to Supabase if connected
      try {
        await SupabaseService.instance.saveUserProfile(uniqueIdentifier, {
          'name': name,
          'phone': formattedPhone,
          'role': _selectedRole,
          'location': location,
          'storage_folder_path': storageFolderPath,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Device registered successfully as $_selectedRole! [Group 48 | e/suvan23]'),
          backgroundColor: AppTheme.primaryGreen,
          duration: const Duration(seconds: 3),
        ),
      );

      // Navigate to respective role's dashboard
      _navigateToRoleDashboard(_selectedRole, {
        'id': ownerId,
        'unique_id': uniqueIdentifier,
        'name': name,
        'phone': formattedPhone,
        'role': _selectedRole,
        'location': location,
        'storage_folder_path': storageFolderPath,
        'storage_path': storageFolderPath,
        'supabase_uid': supabaseUid ?? '',
        'is_registered': 1,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Registration failed: $e'),
          backgroundColor: AppTheme.emergencyRed,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _navigateToRoleDashboard(String role, Map<String, dynamic> ownerData) {
    if (!mounted) return;
    Widget destination;

    switch (role) {
      case 'Patient':
        destination = PatientDashboard(owner: ownerData);
        break;
      case 'ASHA':
        destination = const HomeScreen(userRole: 'ASHA Worker');
        break;
      case 'Hospital_Admin':
        destination = const HomeScreen(userRole: 'Hospital Admin');
        break;
      default:
        destination = PatientDashboard(owner: ownerData);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => destination),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Smart Rural Emergency',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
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
                  'PROJECT AFFILIATION: Group 48',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // App Icon Header Banner
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                            : [Colors.blue.shade50, Colors.white],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppTheme.primaryBlue.withOpacity(0.2),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.emergencyRed.withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.local_hospital_outlined,
                            size: 42,
                            color: AppTheme.emergencyRed,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Device Owner Registration',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : AppTheme.primaryBlue,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Offline-First Emergency Response Network',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white60 : Colors.black54,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.gps_fixed, size: 14, color: AppTheme.primaryGreen),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _gpsStatusText,
                                style: const TextStyle(fontSize: 11, color: AppTheme.primaryGreen),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Registration Form Card
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Enter Device Details',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Manual setup required. All data is securely stored offline in SQLite.',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 18),

                            // 1. Full Name Field
                            TextFormField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              decoration: InputDecoration(
                                labelText: 'Full Name *',
                                hintText: 'e.g. Ramesh Kumar',
                                prefixIcon: const Icon(Icons.person_outline, color: AppTheme.primaryBlue),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: isDark ? const Color(0xFF242424) : Colors.grey.shade50,
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Please enter your full name';
                                }
                                if (value.trim().length < 2) {
                                  return 'Name must be at least 2 characters';
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: 16),

                            // 2. Phone Number Field
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                              ],
                              decoration: InputDecoration(
                                labelText: 'Phone Number *',
                                hintText: 'e.g. 9876543210',
                                prefixIcon: const Icon(Icons.phone_outlined, color: AppTheme.primaryBlue),
                                prefixText: _phoneController.text.startsWith('+') ? '' : '+91 ',
                                helperText: 'Carrier number used for direct SOS emergency SMS alerts',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: isDark ? const Color(0xFF242424) : Colors.grey.shade50,
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Please enter your phone number';
                                }
                                final clean = value.replaceAll('+', '').trim();
                                if (clean.length < 10) {
                                  return 'Enter a valid 10-digit mobile number';
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: 16),

                            // 3. Location Field (e.g. Kanuru)
                            TextFormField(
                              controller: _locationController,
                              textCapitalization: TextCapitalization.words,
                              decoration: InputDecoration(
                                labelText: 'Village / City Location *',
                                hintText: 'e.g. Kanuru',
                                prefixIcon: const Icon(Icons.location_on_outlined, color: AppTheme.primaryBlue),
                                helperText: 'Rural village or locality for responder routing',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: isDark ? const Color(0xFF242424) : Colors.grey.shade50,
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Please enter your location/village (e.g. Kanuru)';
                                }
                                return null;
                              },
                            ),

                            const SizedBox(height: 18),

                            // 4. Role Dropdown
                            DropdownButtonFormField<String>(
                              value: _selectedRole,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Device Role *',
                                prefixIcon: const Icon(Icons.badge_outlined, color: AppTheme.primaryBlue),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: isDark ? const Color(0xFF242424) : Colors.grey.shade50,
                              ),
                              items: _roleOptions.map((role) {
                                return DropdownMenuItem<String>(
                                  value: role['value'],
                                  child: Text(
                                    role['label']!,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedRole = val);
                                }
                              },
                            ),

                            const SizedBox(height: 8),

                            // Role description callout
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryBlue.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.info_outline, size: 16, color: AppTheme.primaryBlue),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _roleOptions.firstWhere((r) => r['value'] == _selectedRole)['desc']!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.white70 : Colors.black87,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 24),

                            // Submit Button
                            ElevatedButton(
                              onPressed: _isLoading ? null : _handleRegistration,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryBlue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 2,
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.how_to_reg, size: 20),
                                        SizedBox(width: 8),
                                        Text(
                                          'COMPLETE REGISTRATION',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Hospital Emergency Responder Access Button
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Color(0xFF0F62FE), width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const HospitalResponderPortal()),
                      );
                    },
                    icon: const Icon(Icons.local_hospital_outlined, color: Color(0xFF0F62FE)),
                    label: const Text(
                      'COMMUNITY & RESPONDER TRIAGE PORTAL →',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F62FE),
                        fontSize: 13,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Footer Metadata Display
                  Container(
                    padding: const EdgeInsets.all(12),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Text(
                          'Project Affiliation: Group 48 • Tag: e/suvan23',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.black38,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offline SQLite Data Layer • Dual SMS/Cloud Dispatch',
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? Colors.white30 : Colors.black26,
                          ),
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
