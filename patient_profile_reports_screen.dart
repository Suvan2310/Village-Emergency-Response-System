import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/database/database_helper.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/sms_sos_manager.dart';
import '../../core/services/sms_sos_service.dart';
import '../../core/services/gps_service.dart';

class PatientProfileReportsScreen extends StatefulWidget {
  final String? initialUserId;

  const PatientProfileReportsScreen({super.key, this.initialUserId});

  @override
  State<PatientProfileReportsScreen> createState() => _PatientProfileReportsScreenState();
}

class _PatientProfileReportsScreenState extends State<PatientProfileReportsScreen> {
  bool _isLoading = true;
  String _activeUserId = '';
  Map<String, dynamic>? _userProfile;
  List<Map<String, dynamic>> _reports = [];
  PlatformFile? _pickedFile;

  // Edit Profile Controllers
  final _profileFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _ageController = TextEditingController();
  final _allergiesController = TextEditingController();
  final _conditionsController = TextEditingController();
  final _medicationsController = TextEditingController();
  final _emergencyContactController = TextEditingController();
  final _villageController = TextEditingController();

  String _selectedBloodGroup = 'O+';
  String _selectedGender = 'Male';
  bool _isEditingProfile = false;

  // New Report Controllers
  final _reportFormKey = GlobalKey<FormState>();
  final _reportTitleController = TextEditingController();
  final _reportNotesController = TextEditingController();
  final _reportContentController = TextEditingController();
  String _selectedReportType = 'PDF';

  final List<String> _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Universal'];
  final List<String> _genders = ['Male', 'Female', 'Other'];
  final List<String> _reportTypes = ['PDF', 'Scan / Image', 'Prescription', 'Lab Result', 'Clinical Note'];

  @override
  void initState() {
    super.initState();
    _loadPatientData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    _allergiesController.dispose();
    _conditionsController.dispose();
    _medicationsController.dispose();
    _emergencyContactController.dispose();
    _villageController.dispose();
    _reportTitleController.dispose();
    _reportNotesController.dispose();
    _reportContentController.dispose();
    super.dispose();
  }

  Future<void> _loadPatientData() async {
    setState(() => _isLoading = true);

    String uid = widget.initialUserId ?? '';
    if (uid.isEmpty) {
      final owner = await DBHelper.instance.getDeviceOwner();
      uid = owner?['unique_id'] ?? owner?['name'] ?? owner?['id']?.toString() ?? 'citizen_01';
    }
    _activeUserId = uid;

    final profile = await DBHelper.instance.getUserProfile(_activeUserId);
    final reportsList = await DBHelper.instance.getReportsForUser(_activeUserId);

    if (profile != null) {
      _nameController.text = profile['name']?.toString() ?? '';
      _phoneController.text = profile['phone']?.toString() ?? '';
      _ageController.text = profile['age']?.toString() ?? '30';
      _allergiesController.text = profile['allergies']?.toString() ?? '';
      _conditionsController.text = profile['chronic_conditions']?.toString() ?? '';
      _medicationsController.text = profile['current_medications']?.toString() ?? '';
      _emergencyContactController.text = profile['emergency_contacts']?.toString() ?? '';
      _villageController.text = profile['village']?.toString() ?? '';
      _selectedBloodGroup = profile['blood_group']?.toString() ?? 'O+';
      if (!_bloodGroups.contains(_selectedBloodGroup)) {
        _selectedBloodGroup = 'O+';
      }
      _selectedGender = profile['gender']?.toString() ?? 'Male';
      if (!_genders.contains(_selectedGender)) {
        _selectedGender = 'Male';
      }
    } else {
      // Initialize with device owner info if first time
      final owner = await DBHelper.instance.getDeviceOwner();
      if (owner != null) {
        _nameController.text = owner['name']?.toString() ?? '';
        _phoneController.text = owner['phone']?.toString() ?? '';
        _villageController.text = owner['location']?.toString() ?? 'Kanuru';
        _emergencyContactController.text = owner['phone']?.toString() ?? '';
      }
    }

    if (mounted) {
      setState(() {
        _userProfile = profile;
        _reports = reportsList;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveProfile() async {
    if (!_profileFormKey.currentState!.validate()) return;

    final profileData = {
      'user_id': _activeUserId,
      'name': _nameController.text.trim(),
      'phone': _phoneController.text.trim(),
      'age': int.tryParse(_ageController.text.trim()) ?? 30,
      'gender': _selectedGender,
      'blood_group': _selectedBloodGroup,
      'allergies': _allergiesController.text.trim().isEmpty ? 'None' : _allergiesController.text.trim(),
      'chronic_conditions': _conditionsController.text.trim().isEmpty ? 'None' : _conditionsController.text.trim(),
      'current_medications': _medicationsController.text.trim().isEmpty ? 'None' : _medicationsController.text.trim(),
      'emergency_contacts': _emergencyContactController.text.trim(),
      'village': _villageController.text.trim().isEmpty ? 'Kanuru' : _villageController.text.trim(),
      'district': 'Krishna',
      'state': 'Andhra Pradesh',
      'synced': 0,
    };

    await DBHelper.instance.saveUserProfile(profileData);

    // Also update device owner if matching
    final owner = await DBHelper.instance.getDeviceOwner();
    if (owner != null) {
      await DBHelper.instance.registerDeviceOwner({
        'name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'role': owner['role'] ?? 'Patient',
        'location': _villageController.text.trim(),
        'is_registered': 1,
      });
    }

    setState(() {
      _isEditingProfile = false;
    });

    await _loadPatientData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Medical profile updated and saved locally into SQLite!'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    }
  }

  Future<void> _addNewReport() async {
    if (!_reportFormKey.currentState!.validate()) return;

    final title = _reportTitleController.text.trim();
    final notes = _reportNotesController.text.trim();
    final content = _reportContentController.text.trim();
    final type = _selectedReportType;

    final id = 'REP_${DateTime.now().millisecondsSinceEpoch}';
    String fileExt = (type == 'PDF')
        ? 'pdf'
        : (type == 'Scan / Image' ? 'jpg' : 'txt');
    if (_pickedFile != null && _pickedFile!.extension != null) {
      fileExt = _pickedFile!.extension!.toLowerCase();
    }

    final fileName = '${title.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}_$id.$fileExt';

    String filePath = '';
    int fileSizeBytes = 0;

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final reportsDir = Directory('${appDir.path}/medical_reports');
      if (!await reportsDir.exists()) {
        await reportsDir.create(recursive: true);
      }
      final destinationFile = File('${reportsDir.path}/$fileName');

      if (_pickedFile != null && _pickedFile!.path != null && File(_pickedFile!.path!).existsSync()) {
        // Copy user-selected file from storage into secure app storage
        await File(_pickedFile!.path!).copy(destinationFile.path);
        filePath = destinationFile.path;
        fileSizeBytes = await destinationFile.length();
      } else if (_pickedFile != null && _pickedFile!.bytes != null) {
        await destinationFile.writeAsBytes(_pickedFile!.bytes!);
        filePath = destinationFile.path;
        fileSizeBytes = destinationFile.lengthSync();
      } else {
        // Generated text document fallback
        final fileContentString = '--- SMART RURAL EMERGENCY MEDICAL REPORT ---\n'
            'PATIENT USER_ID: $_activeUserId\n'
            'REPORT TITLE: $title\n'
            'TYPE: $type\n'
            'DATE: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}\n'
            'NOTES: $notes\n\n'
            '--- DOCUMENT BODY ---\n'
            '$content\n';

        await destinationFile.writeAsString(fileContentString);
        filePath = destinationFile.path;
        fileSizeBytes = await destinationFile.length();
      }
    } catch (e) {
      debugPrint('File writing/copying error: $e');
      filePath = 'local_storage://$fileName';
      fileSizeBytes = content.length;
    }

    // Prepare bytes for cloud upload
    List<int> fileBytes = [];
    if (_pickedFile != null && _pickedFile!.bytes != null) {
      fileBytes = _pickedFile!.bytes!;
    } else if (filePath.isNotEmpty && File(filePath).existsSync()) {
      try {
        fileBytes = await File(filePath).readAsBytes();
      } catch (e) {
        debugPrint('⚠️ Error reading local file bytes: $e');
      }
    } else {
      fileBytes = utf8.encode(content.isNotEmpty ? content : (notes.isNotEmpty ? notes : title));
    }

    final owner = await DBHelper.instance.getDeviceOwner();
    final folderPath = owner?['storage_folder_path'] ?? 'patients/$_activeUserId';

    String cloudUrl = '';
    try {
      cloudUrl = await StorageService.instance.stageAndSaveMedicalReport(
        reportId: id,
        userId: _activeUserId,
        storageFolderPath: folderPath,
        title: title,
        fileName: fileName,
        bytes: fileBytes,
        fileType: type,
        notes: notes,
        localFilePath: filePath,
        file: filePath.isNotEmpty && File(filePath).existsSync() ? File(filePath) : null,
        context: context,
      );
    } catch (e) {
      debugPrint('ℹ️ [PatientProfileReportsScreen] Cloud staging offline/failed: $e. Saving locally to SQLite.');
      final localReportData = {
        'id': id,
        'user_id': _activeUserId,
        'title': title,
        'file_name': fileName,
        'file_path': filePath,
        'file_type': type,
        'notes': notes,
        'file_size_bytes': fileSizeBytes,
        'cloud_url': '',
        'synced': 0,
        'created_at': DateTime.now().toIso8601String(),
      };
      await DBHelper.instance.saveReport(localReportData);
    }

    _reportTitleController.clear();
    _reportNotesController.clear();
    _reportContentController.clear();
    _pickedFile = null;

    if (mounted) {
      Navigator.of(context).pop(); // Close Bottom Sheet / Dialog
    }

    await _loadPatientData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cloudUrl.isNotEmpty
              ? 'Document "$title" securely uploaded to cloud & linked to patient profile!'
              : 'Document "$title" securely attached and saved to local storage (Offline)!'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    }
  }

  Future<void> _deleteReport(String reportId, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Medical Report?'),
        content: Text('Are you sure you want to delete "$title" from your device?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emergencyRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await DBHelper.instance.deleteReport(reportId);
      await _loadPatientData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Deleted "$title"')),
        );
      }
    }
  }

  Future<void> _sendReportViaSms(Map<String, dynamic> report) async {
    final title = report['title']?.toString() ?? 'Medical Document';
    final cloudUrl = report['cloud_url']?.toString().trim() ?? '';
    final notes = report['notes']?.toString() ?? '';
    final fileType = report['file_type']?.toString() ?? 'DOC';

    // 1. Resolve contacts
    final owner = await DBHelper.instance.getDeviceOwner();
    final ownerId = owner?['id'] is int
        ? owner!['id'] as int
        : (int.tryParse(owner?['id']?.toString() ?? '1') ?? 1);
    final savedContacts = await DBHelper.instance.getContactsForOwner(ownerId);
    final primaryHospital = await DatabaseHelper.instance.getPrimaryEmergencyHospital();

    String defaultPhone = primaryHospital?['phone']?.toString() ??
        primaryHospital?['contact_phone']?.toString() ??
        '+919842012345';
    if (defaultPhone.isEmpty && savedContacts.isNotEmpty) {
      defaultPhone = savedContacts.first['contact_phone']?.toString() ?? '+919842012345';
    }

    final phoneController = TextEditingController(text: defaultPhone);
    bool isSending = false;

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.send_rounded, color: AppTheme.primaryGreen),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Send Medical Report',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Transmit "$title" ($fileType) directly to a medical responder or hospital via SMS telephony:',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                if (savedContacts.isNotEmpty || primaryHospital != null) ...[
                  const Text('Quick Select Recipient:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (primaryHospital != null)
                        ActionChip(
                          avatar: const Icon(Icons.local_hospital, size: 14, color: AppTheme.emergencyRed),
                          label: Text(
                            primaryHospital['name']?.toString() ?? 'Hospital',
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            final p = primaryHospital['phone']?.toString() ??
                                primaryHospital['contact_phone']?.toString() ?? '';
                            if (p.isNotEmpty) {
                              setDialogState(() => phoneController.text = p);
                            }
                          },
                        ),
                      ...savedContacts.take(3).map((c) => ActionChip(
                            avatar: const Icon(Icons.person, size: 14),
                            label: Text(
                              '${c['contact_name']} (${c['contact_type'] ?? 'Contact'})',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () {
                              final p = c['contact_phone']?.toString() ?? '';
                              if (p.isNotEmpty) {
                                setDialogState(() => phoneController.text = p);
                              }
                            },
                          )),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Recipient Phone Number *',
                    hintText: '+919842012345',
                    prefixIcon: Icon(Icons.phone),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Telemetry Preview:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        cloudUrl.isNotEmpty
                            ? 'Cloud Link: $cloudUrl'
                            : (notes.isNotEmpty ? 'Notes: $notes' : 'Local File: ${report['file_name'] ?? 'Attached'}'),
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: isSending
                  ? null
                  : () async {
                      final target = phoneController.text.trim();
                      if (target.isEmpty) return;

                      setDialogState(() => isSending = true);

                      // 1. Check & Request SMS permission
                      final hasPerm = await SmsSosManager.instance.checkSmsPermission();
                      if (!hasPerm) {
                        final granted = await SmsSosManager.instance.requestSmsPermission();
                        if (!granted) {
                          setDialogState(() => isSending = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('SMS permission denied. Cannot transmit medical report.'),
                                backgroundColor: AppTheme.emergencyRed,
                              ),
                            );
                          }
                          return;
                        }
                      }

                      // 2. Obtain GPS location
                      double lat = 16.5062;
                      double lng = 80.6480;
                      try {
                        final pos = await GPSService.instance.getCurrentLocation();
                        if (pos != null) {
                          lat = pos.latitude;
                          lng = pos.longitude;
                        }
                      } catch (_) {}

                      final mapUrl = SMSSOSService.formatMapUrl(lat, lng);
                      final payload = '$_activeUserId;${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)};Medical Report: $title;YELLOW;$mapUrl;${cloudUrl.isNotEmpty ? cloudUrl : 'NONE'}';

                      // 3. Send via native SMS telephony
                      final dispatched = await SmsSosManager.instance.sendSmsToNumber(target, payload);

                      if (context.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(dispatched
                                ? 'Medical Report "$title" transmitted to $target via SMS!'
                                : 'Failed to transmit report via SMS. Check carrier signal.'),
                            backgroundColor: dispatched ? AppTheme.primaryGreen : AppTheme.emergencyRed,
                          ),
                        );
                      }
                    },
              icon: isSending
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 16),
              label: const Text('TRANSMIT REPORT'),
            ),
          ],
        ),
      ),
    );
  }

  void _showReportDetailsModal(Map<String, dynamic> report) async {
    String filePreviewText = report['notes']?.toString() ?? 'No notes available.';
    final filePath = report['file_path']?.toString() ?? '';
    final fileType = report['file_type']?.toString() ?? 'DOC';
    final cloudUrl = report['cloud_url']?.toString().trim() ?? '';
    final isCloudImage = cloudUrl.startsWith('http') &&
        (['jpg', 'jpeg', 'png', 'webp'].any((ext) => cloudUrl.toLowerCase().endsWith(ext)) ||
            fileType == 'Scan / Image');
    final isImage = ['jpg', 'jpeg', 'png', 'webp'].any((ext) => filePath.toLowerCase().endsWith(ext) || cloudUrl.toLowerCase().endsWith(ext)) ||
        fileType == 'Scan / Image';

    if (!isImage && filePath.isNotEmpty && File(filePath).existsSync()) {
      try {
        filePreviewText = await File(filePath).readAsString();
      } catch (_) {}
    }

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        report['title'] ?? 'Medical Document',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryBlue.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        fileType,
                        style: const TextStyle(
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(report['file_size_bytes'] ?? 0) / 1024 > 0 ? ((report['file_size_bytes'] ?? 0) / 1024).toStringAsFixed(1) : '< 1'} KB',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const Spacer(),
                    Text(
                      report['created_at']?.toString().substring(0, 10) ?? '',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
                const Divider(height: 24),
                const Text('Document Notes / Summary:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 4),
                Text(report['notes'] ?? 'None', style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 16),
                const Text('Stored File Contents Preview:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),

                if (isCloudImage)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      cloudUrl,
                      height: 250,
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
                        if (filePath.isNotEmpty && File(filePath).existsSync()) {
                          return Image.file(File(filePath), height: 250, fit: BoxFit.contain);
                        }
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.amber.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade700),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.broken_image, color: Colors.amber),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('Remote medical image could not be loaded.', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  )
                else if (isImage && filePath.isNotEmpty && File(filePath).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(filePath),
                      height: 250,
                      fit: BoxFit.contain,
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade400),
                    ),
                    child: Text(
                      filePreviewText,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),

                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _sendReportViaSms(report);
                  },
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('TRANSMIT REPORT TO DOCTOR / HOSPITAL (SMS)', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.check),
                  label: const Text('CLOSE PREVIEW'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddReportModal() {
    _pickedFile = null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  child: Form(
                    key: _reportFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.upload_file, color: AppTheme.primaryBlue),
                                SizedBox(width: 8),
                                Text(
                                  'Attach Medical Document',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                        const Text(
                          'Select real photos, PDFs, prescription scans, or enter doctor notes stored securely in SQLite.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 16),

                        // File Picker Button
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryBlue.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.primaryBlue.withOpacity(0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryBlue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () async {
                                  try {
                                    final result = await FilePicker.platform.pickFiles(
                                      type: FileType.custom,
                                      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'txt', 'doc', 'docx'],
                                      withData: true,
                                    );
                                    if (result != null && result.files.isNotEmpty) {
                                      final file = result.files.first;
                                      setModalState(() {
                                        _pickedFile = file;
                                        if (_reportTitleController.text.isEmpty) {
                                          _reportTitleController.text = file.name.split('.').first;
                                        }
                                        final ext = (file.extension ?? '').toLowerCase();
                                        if (ext == 'pdf') {
                                          _selectedReportType = 'PDF';
                                        } else if (ext == 'jpg' || ext == 'jpeg' || ext == 'png') {
                                          _selectedReportType = 'Scan / Image';
                                        }
                                      });
                                    }
                                  } catch (e) {
                                    debugPrint('File picker note: $e');
                                  }
                                },
                                icon: const Icon(Icons.attach_file),
                                label: Text(
                                  _pickedFile != null ? 'Selected: ${_pickedFile!.name}' : 'CHOOSE FILE FROM DEVICE (PDF, Photo, Scan)',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_pickedFile != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle, color: AppTheme.primaryGreen, size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Ready to attach: ${_pickedFile!.name} (${(_pickedFile!.size / 1024).toStringAsFixed(1)} KB)',
                                        style: const TextStyle(fontSize: 12, color: AppTheme.primaryGreen, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                                      onPressed: () => setModalState(() => _pickedFile = null),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Document Title
                        TextFormField(
                          controller: _reportTitleController,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: 'Report / Document Title *',
                            hintText: 'e.g. ECG Scan Report 2026',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            prefixIcon: const Icon(Icons.title),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter document title' : null,
                        ),
                        const SizedBox(height: 12),

                        // Document Type
                        DropdownButtonFormField<String>(
                          value: _selectedReportType,
                          decoration: InputDecoration(
                            labelText: 'Document Type *',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            prefixIcon: const Icon(Icons.category),
                          ),
                          items: _reportTypes
                              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => _selectedReportType = val);
                            }
                          },
                        ),
                        const SizedBox(height: 12),

                        // Medical Notes / Clinical Summary
                        TextFormField(
                          controller: _reportNotesController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'Clinical Summary / Doctor Notes',
                            hintText: 'e.g. Normal sinus rhythm, prescribed Aspirin 75mg daily',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            prefixIcon: const Icon(Icons.notes),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Document Body / Notes Details (if not attaching a file)
                        if (_pickedFile == null) ...[
                          TextFormField(
                            controller: _reportContentController,
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: 'Document Text Content (Optional if uploading file)',
                              hintText: 'Enter clinical measurements, observations, or prescription details...',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              prefixIcon: const Icon(Icons.description_outlined),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _addNewReport,
                          icon: const Icon(Icons.save),
                          label: const Text('SAVE DOCUMENT OFFLINE', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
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

    final name = _userProfile?['name'] ?? _nameController.text.trim();
    final bloodGroup = _userProfile?['blood_group'] ?? _selectedBloodGroup;
    final allergies = _userProfile?['allergies'] ?? 'None';
    final conditions = _userProfile?['chronic_conditions'] ?? 'None';
    final medications = _userProfile?['current_medications'] ?? 'None';
    final phone = _userProfile?['phone'] ?? _phoneController.text.trim();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Digital Health Profile & Reports'),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.key),
            tooltip: 'Configure Supabase API Key',
            onPressed: () => StorageService.showConfigureApiKeyDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Sync Offline Data with Cloud',
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Starting background sync with cloud...')),
              );
              await SyncService.instance.syncAllPendingData();
              await _loadPatientData();
            },
          ),
          IconButton(
            icon: Icon(_isEditingProfile ? Icons.close : Icons.edit),
            tooltip: _isEditingProfile ? 'Cancel Edit' : 'Edit Profile',
            onPressed: () {
              setState(() => _isEditingProfile = !_isEditingProfile);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Digital Medical Emergency ID Card
            _buildEmergencyIdCard(name, bloodGroup, allergies, conditions, medications, phone, isDark),

            const SizedBox(height: 20),

            if (_isEditingProfile) ...[
              // 2. Edit Profile Form
              _buildEditProfileCard(theme, isDark),
              const SizedBox(height: 20),
            ],

            // 3. Medical Reports Section Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.folder_shared, color: AppTheme.primaryBlue),
                    const SizedBox(width: 8),
                    Text(
                      'Attached Medical Documents (${_reports.length})',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                  ),
                  onPressed: _showAddReportModal,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('ATTACH FILE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 4. Medical Reports List (Real Data from SQLite)
            if (_reports.isEmpty)
              Card(
                elevation: 1,
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      Icon(Icons.description_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      const Text(
                        'No medical reports uploaded yet.',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Attach your real ECG scans, blood reports, prescriptions, or clinical notes so emergency responders can access them instantly during an SOS.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen),
                        onPressed: _showAddReportModal,
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('UPLOAD FIRST REPORT'),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _reports.length,
                separatorBuilder: (ctx, i) => const SizedBox(height: 8),
                itemBuilder: (ctx, index) {
                  final report = _reports[index];
                  final reportType = report['file_type']?.toString() ?? 'DOC';
                  final title = report['title']?.toString() ?? 'Untitled Document';
                  final notes = report['notes']?.toString() ?? '';
                  final date = report['created_at']?.toString().substring(0, 10) ?? '';
                  final isSynced = (report['synced'] ?? 0) == 1;

                  return Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      leading: CircleAvatar(
                        backgroundColor: _getReportTypeColor(reportType).withOpacity(0.15),
                        child: Icon(
                          _getReportTypeIcon(reportType),
                          color: _getReportTypeColor(reportType),
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ),
                          if (isSynced)
                            const Icon(Icons.cloud_done, color: AppTheme.primaryGreen, size: 16)
                          else
                            const Icon(Icons.cloud_off, color: Colors.grey, size: 16),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (notes.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              notes,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                '$reportType • Added on $date',
                                style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                              ),
                              const SizedBox(width: 6),
                              if (report['cloud_url'] != null && report['cloud_url'].toString().isNotEmpty)
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.cloud_done, size: 12, color: AppTheme.primaryGreen),
                                    SizedBox(width: 2),
                                    Text('Cloud Linked', style: TextStyle(fontSize: 10, color: AppTheme.primaryGreen, fontWeight: FontWeight.bold)),
                                  ],
                                )
                              else
                                Text(
                                  '• Local File',
                                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                                ),
                            ],
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.send_rounded, color: AppTheme.primaryGreen),
                            tooltip: 'Send Report via SMS',
                            onPressed: () => _sendReportViaSms(report),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_red_eye, color: AppTheme.primaryBlue),
                            tooltip: 'Preview Document',
                            onPressed: () => _showReportDetailsModal(report),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            tooltip: 'Delete',
                            onPressed: () => _deleteReport(report['id'], title),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

            const SizedBox(height: 24),

            // 5. Cloud Sync Status Display
            ValueListenableBuilder<String>(
              valueListenable: SyncService.instance.syncStatusMessage,
              builder: (context, msg, _) {
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.primaryBlue.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_sync, color: AppTheme.primaryBlue, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Offline SQLite Status: $msg',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // --- High-Contrast Digital Medical Emergency ID Card ---
  Widget _buildEmergencyIdCard(
    String name,
    String bloodGroup,
    String allergies,
    String conditions,
    String medications,
    String phone,
    bool isDark,
  ) {
    return Card(
      elevation: 4,
      color: const Color(0xFF8B0000), // High-visibility deep crimson
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Colors.white24, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.health_and_safety, color: Colors.white, size: 28),
                    SizedBox(width: 8),
                    Text(
                      'EMERGENCY MEDICAL ID',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    bloodGroup,
                    style: const TextStyle(
                      color: Color(0xFF8B0000),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              name.isEmpty ? 'Registered Patient' : name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
            Text(
              'USER ID: $_activeUserId • 📞 $phone',
              style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'monospace'),
            ),
            const Divider(color: Colors.white24, height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ALLERGIES', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(
                        allergies,
                        style: TextStyle(
                          color: allergies != 'None' && allergies.isNotEmpty ? const Color(0xFFFFD54F) : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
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
                      const SizedBox(height: 2),
                      Text(
                        conditions,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text('CURRENT MEDICATIONS', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(
              medications,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  // --- Edit Profile Form Card ---
  Widget _buildEditProfileCard(ThemeData theme, bool isDark) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Form(
          key: _profileFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit Real Medical Information',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),

              // Full Name & Age
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(labelText: 'Full Name *', prefixIcon: Icon(Icons.person)),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter name' : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _ageController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Age *', prefixIcon: Icon(Icons.cake)),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Age' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Blood Group & Gender
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedBloodGroup,
                      decoration: const InputDecoration(labelText: 'Blood Type *', prefixIcon: Icon(Icons.bloodtype)),
                      items: _bloodGroups.map((bg) => DropdownMenuItem(value: bg, child: Text(bg))).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedBloodGroup = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedGender,
                      decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.wc)),
                      items: _genders.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedGender = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Phone & Emergency Contact
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Patient Phone *', prefixIcon: Icon(Icons.phone)),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Phone required' : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _emergencyContactController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Emergency Contact', prefixIcon: Icon(Icons.contact_phone)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Allergies
              TextFormField(
                controller: _allergiesController,
                decoration: const InputDecoration(
                  labelText: 'Allergies (e.g. Penicillin, Peanuts, Sulfa drugs)',
                  prefixIcon: Icon(Icons.warning_amber),
                ),
              ),
              const SizedBox(height: 12),

              // Chronic Conditions
              TextFormField(
                controller: _conditionsController,
                decoration: const InputDecoration(
                  labelText: 'Chronic Conditions (e.g. Hypertension, Diabetes, Asthma)',
                  prefixIcon: Icon(Icons.medical_information),
                ),
              ),
              const SizedBox(height: 12),

              // Current Medications
              TextFormField(
                controller: _medicationsController,
                decoration: const InputDecoration(
                  labelText: 'Current Medications (e.g. Metformin 500mg, Aspirin 75mg)',
                  prefixIcon: Icon(Icons.medication),
                ),
              ),
              const SizedBox(height: 12),

              // Village
              TextFormField(
                controller: _villageController,
                decoration: const InputDecoration(
                  labelText: 'Village / City *',
                  prefixIcon: Icon(Icons.location_on),
                ),
              ),
              const SizedBox(height: 16),

              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _saveProfile,
                icon: const Icon(Icons.check_circle),
                label: const Text('SAVE REAL PROFILE TO SQLITE', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getReportTypeIcon(String type) {
    switch (type.toUpperCase()) {
      case 'PDF':
        return Icons.picture_as_pdf;
      case 'SCAN / IMAGE':
      case 'SCAN':
      case 'IMAGE':
        return Icons.document_scanner;
      case 'PRESCRIPTION':
        return Icons.receipt_long;
      case 'LAB RESULT':
      case 'LAB':
        return Icons.biotech;
      default:
        return Icons.description;
    }
  }

  Color _getReportTypeColor(String type) {
    switch (type.toUpperCase()) {
      case 'PDF':
        return Colors.red.shade700;
      case 'SCAN / IMAGE':
      case 'SCAN':
      case 'IMAGE':
        return Colors.purple.shade700;
      case 'PRESCRIPTION':
        return Colors.teal.shade700;
      case 'LAB RESULT':
      case 'LAB':
        return Colors.indigo.shade700;
      default:
        return AppTheme.primaryBlue;
    }
  }
}
