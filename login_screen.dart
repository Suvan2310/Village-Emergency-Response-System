import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/gps_service.dart';
import '../home/home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // Registration controllers
  final _regNameController = TextEditingController();
  final _regAgeController = TextEditingController();
  String _regGender = 'Male';
  String _regBloodGroup = 'O+ Positive';
  final _regConditionsController = TextEditingController(text: 'None');
  final _regAllergiesController = TextEditingController(text: 'None');
  final _regContactsController = TextEditingController();
  final _regVillageController = TextEditingController(text: 'Ramapuram');
  final _regDistrictController = TextEditingController(text: 'Krishna');
  final _regStateController = TextEditingController(text: 'Andhra Pradesh');
  String _regLanguage = 'English';

  String _selectedRole = 'Patient';
  bool _isOtpSent = false;
  bool _isEmailMode = false;
  bool _isLoading = false;
  bool _isRegistering = false;
  User? _registeringUser;
  sb.User? _registeringSupabaseUser;
  String? _verificationId;

  final List<String> _roles = [
    'Patient',
    'Family Member',
    'ASHA Worker',
    'Volunteer',
    'Ambulance Driver',
    'Hospital Admin',
    'System Admin'
  ];

  void _sendOTP() async {
    if (_phoneController.text.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid 10-digit mobile number')),
      );
      return;
    }
    setState(() {
      _isLoading = true;
    });

    final phoneNumber = '+91${_phoneController.text.trim()}';

    // Mock OTP Bypass trigger (if number starts with 999 or is 1234567890, or always as fallback for offline testing)
    final bool isMockBypass = _phoneController.text.startsWith('999') || _phoneController.text == '1234567890';

    if (isMockBypass) {
      Future.delayed(const Duration(seconds: 1), () {
        setState(() {
          _verificationId = 'mock_verification_id_12345';
          _isOtpSent = true;
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('[MOCK] OTP sent successfully. Use code 123456 to login.')),
        );
      });
      return;
    }

    try {
      if (SupabaseService.instance.isInitialized) {
        print('Supabase: Attempting OTP send to $phoneNumber...');
        await SupabaseService.instance.signInWithOtp(phoneNumber);
        setState(() {
          _verificationId = 'supabase_verification_id';
          _isOtpSent = true;
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('OTP sent successfully to registered mobile (Supabase).')),
        );
        return;
      }
    } catch (e) {
      print('Supabase OTP dispatch failed: $e. Falling back to Firebase Auth...');
    }

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          final userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
          if (mounted) {
            _handlePostAuth(userCredential.user);
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          // If Firebase verification fails (e.g. not configured on emulator/web), auto-fallback to mock mode
          print('Firebase verification failed: ${e.message}. Falling back to mock OTP.');
          setState(() {
            _verificationId = 'mock_verification_id_12345';
            _isOtpSent = true;
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('[FALLBACK] Firebase error. Simulating OTP (code: 123456).')),
          );
        },
        codeSent: (String verificationId, int? resendToken) {
          setState(() {
            _verificationId = verificationId;
            _isOtpSent = true;
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('OTP sent successfully to registered mobile.')),
          );
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      print('Firebase exception: $e. Falling back to mock OTP.');
      setState(() {
        _verificationId = 'mock_verification_id_12345';
        _isOtpSent = true;
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('[FALLBACK] Initialization error. Simulating OTP (code: 123456).')),
      );
    }
  }

  void _verifyLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    if (!_isEmailMode) {
      if (_verificationId == null) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verification ID is missing. Send OTP again.')),
        );
        return;
      }

      if (_verificationId == 'supabase_verification_id') {
        try {
          final phone = '+91${_phoneController.text.trim()}';
          final token = _otpController.text.trim();
          final user = await SupabaseService.instance.verifyOTP(phone, token);
          if (user != null) {
            _handlePostSupabaseAuth(user);
            return;
          }
        } catch (e) {
          print('Supabase OTP verification failed: $e. Attempting Firebase fallback...');
        }
      }

      // Check mock bypass
      if (_verificationId == 'mock_verification_id_12345') {
        if (_otpController.text.trim() == '123456') {
          try {
            // Attempt anonymous sign in to obtain a real Firebase user session
            final userCredential = await FirebaseAuth.instance.signInAnonymously();
            if (mounted) {
              _handlePostAuth(userCredential.user);
            }
          } catch (e) {
            // Direct bypass to home screen if completely offline or firebase fails
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const HomeScreen(userRole: 'Patient')),
              );
            }
          }
        } else {
          setState(() {
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid Mock OTP code. Use 123456.')),
          );
        }
        return;
      }

      try {
        final credential = PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: _otpController.text.trim(),
        );

        final userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
        if (mounted) {
          _handlePostAuth(userCredential.user);
        }
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invalid OTP or Verification Failed: $e')),
        );
      }
    } else {
      try {
        if (SupabaseService.instance.isInitialized) {
          final user = await SupabaseService.instance.signInWithEmail(
            _emailController.text.trim(),
            _passwordController.text.trim(),
          );
          if (user != null) {
            _handlePostSupabaseAuth(user);
            return;
          }
        }
      } catch (e) {
        print('Supabase Email Login failed: $e. Trying Firebase Auth fallback...');
      }

      try {
        final userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
        if (mounted) {
          _handlePostAuth(userCredential.user);
        }
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login failed: $e')),
        );
      }
    }
  }

  void _handlePostSupabaseAuth(sb.User? sbUser) async {
    if (sbUser == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    final uid = sbUser.id;
    // Check local SQLite DB first
    final localUser = await DBHelper.instance.getUser(uid);
    if (localUser != null) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen(userRole: localUser['role'] ?? 'Patient')),
        );
      }
      return;
    }

    // No existing profile found - Show Registration Form
    setState(() {
      _isLoading = false;
      _isRegistering = true;
      _registeringSupabaseUser = sbUser;
    });
  }

  void _handlePostAuth(User? user) async {
    if (user == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    final uid = user.uid;
    // Check local SQLite DB first
    final localUser = await DBHelper.instance.getUser(uid);
    if (localUser != null) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen(userRole: localUser['role'] ?? 'Patient')),
        );
      }
      return;
    }

    // Check remote Cloud Firestore
    final remoteUser = await FirebaseService.instance.getUserProfile(uid);
    if (remoteUser != null) {
      await DBHelper.instance.saveUser(remoteUser);
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen(userRole: remoteUser['role'] ?? 'Patient')),
        );
      }
      return;
    }

    // No existing profile found - Show Registration Form
    setState(() {
      _isLoading = false;
      _isRegistering = true;
      _registeringUser = user;
    });
  }

  void _saveRegistration() async {
    if (_registeringUser == null && _registeringSupabaseUser == null) return;
    if (_regNameController.text.trim().isEmpty || 
        _regAgeController.text.trim().isEmpty ||
        _regVillageController.text.trim().isEmpty ||
        _regDistrictController.text.trim().isEmpty ||
        _regStateController.text.trim().isEmpty ||
        _regContactsController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all mandatory fields')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final pos = await GPSService.instance.getCurrentLocation() ??
          Position(
            latitude: 16.5062, longitude: 80.6480,
            timestamp: DateTime.now(), accuracy: 1.0, altitude: 1.0,
            altitudeAccuracy: 1.0, heading: 0.0, headingAccuracy: 1.0,
            speed: 0.0, speedAccuracy: 1.0
          );

      final age = int.tryParse(_regAgeController.text.trim()) ?? 0;
      final medicalId = 'MED-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}-AP';
      final userId = _registeringSupabaseUser?.id ?? _registeringUser!.uid;

      final userProfile = {
        'id': userId,
        'name': _regNameController.text.trim(),
        'age': age,
        'gender': _regGender,
        'bloodGroup': _regBloodGroup,
        'medicalConditions': _regConditionsController.text.trim(),
        'allergies': _regAllergiesController.text.trim(),
        'emergencyContacts': _regContactsController.text.trim(),
        'village': _regVillageController.text.trim(),
        'district': _regDistrictController.text.trim(),
        'state': _regStateController.text.trim(),
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'language': _regLanguage,
        'medicalId': medicalId,
        'role': _selectedRole,
        'isSynced': 1
      };

      // Save locally
      await DBHelper.instance.saveUser(userProfile);

      // Save to Supabase (if initialized)
      if (_registeringSupabaseUser != null) {
        await SupabaseService.instance.saveUserProfile(userId, userProfile);
      }

      // Save to Firebase Firestore
      if (_registeringUser != null) {
        await FirebaseService.instance.saveUserProfile(userId, userProfile);
      }

      setState(() {
        _isLoading = false;
        _isRegistering = false;
      });

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => HomeScreen(userRole: _selectedRole)),
        );
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Registration failed: $e')),
      );
    }
  }

  void _guestAccess() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const HomeScreen(userRole: 'Guest')),
    );
  }

  Widget _buildRegistrationForm() {
    final theme = Theme.of(context);
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Complete Digital Medical ID',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 22, 
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryBlue
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Enter your health profile for offline emergency dispatch.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const Divider(height: 32),

            TextFormField(
              controller: _regNameController,
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _regAgeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Age *',
                      prefixIcon: Icon(Icons.calendar_today),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _regGender,
                    decoration: const InputDecoration(labelText: 'Gender'),
                    items: ['Male', 'Female', 'Other'].map((g) {
                      return DropdownMenuItem(value: g, child: Text(g));
                    }).toList(),
                    onChanged: (val) => setState(() => _regGender = val!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _regBloodGroup,
                    decoration: const InputDecoration(labelText: 'Blood Group'),
                    items: ['A+ Positive', 'A- Negative', 'B+ Positive', 'B- Negative', 'AB+ Positive', 'AB- Negative', 'O+ Positive', 'O- Negative', 'Unknown'].map((bg) {
                      return DropdownMenuItem(value: bg, child: Text(bg));
                    }).toList(),
                    onChanged: (val) => setState(() => _regBloodGroup = val!),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _regLanguage,
                    decoration: const InputDecoration(labelText: 'Language'),
                    items: ['English', 'Telugu', 'Hindi', 'Tamil', 'Kannada'].map((lang) {
                      return DropdownMenuItem(value: lang, child: Text(lang));
                    }).toList(),
                    onChanged: (val) => setState(() => _regLanguage = val!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _regVillageController,
              decoration: const InputDecoration(
                labelText: 'Village *',
                prefixIcon: Icon(Icons.home),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _regDistrictController,
                    decoration: const InputDecoration(
                      labelText: 'District *',
                      prefixIcon: Icon(Icons.map),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    controller: _regStateController,
                    decoration: const InputDecoration(
                      labelText: 'State *',
                      prefixIcon: Icon(Icons.location_city),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _regContactsController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Emergency Contacts (comma separated) *',
                prefixIcon: Icon(Icons.contact_phone),
                hintText: '+919988776655, +918877665544',
              ),
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _regConditionsController,
              decoration: const InputDecoration(
                labelText: 'Medical Conditions (comma separated)',
                prefixIcon: Icon(Icons.medical_services),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _regAllergiesController,
              decoration: const InputDecoration(
                labelText: 'Allergies (comma separated)',
                prefixIcon: Icon(Icons.warning),
              ),
            ),
            const SizedBox(height: 24),

            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else
              ElevatedButton.icon(
                onPressed: _saveRegistration,
                icon: const Icon(Icons.assignment_turned_in),
                label: const Text('Complete Registration & Save ID'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              theme.brightness == Brightness.dark ? const Color(0xFF0F2027) : const Color(0xFFE0F2F1),
              theme.scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.healing_rounded,
                      size: 80,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Smart Rural Emergency',
                      style: theme.textTheme.headlineLarge?.copyWith(fontSize: 28),
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      'Healthcare System',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: AppTheme.primaryGreen,
                        fontSize: 20,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),

                    if (_isRegistering)
                      _buildRegistrationForm()
                    else ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                          child: DropdownButtonFormField<String>(
                            value: _selectedRole,
                            decoration: const InputDecoration(
                              labelText: 'Login As',
                              border: InputBorder.none,
                            ),
                            items: _roles.map((role) {
                              return DropdownMenuItem(
                                value: role,
                                child: Text(role),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedRole = value!;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (!_isEmailMode) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                    labelText: 'Mobile Number',
                                    prefixText: '+91 ',
                                    icon: Icon(Icons.phone),
                                  ),
                                  validator: (val) =>
                                      (val == null || val.isEmpty) ? 'Required' : null,
                                ),
                                if (_isOtpSent) ...[
                                  const SizedBox(height: 16),
                                  TextFormField(
                                    controller: _otpController,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Enter 6-Digit OTP',
                                      icon: Icon(Icons.lock_clock),
                                    ),
                                    validator: (val) =>
                                        (val == null || val.length != 6) ? 'Enter valid OTP' : null,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ] else ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(
                                    labelText: 'Email Address',
                                    icon: Icon(Icons.email),
                                  ),
                                  validator: (val) =>
                                      (val == null || !val.contains('@')) ? 'Invalid Email' : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _passwordController,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Password',
                                    icon: Icon(Icons.lock),
                                  ),
                                  validator: (val) =>
                                      (val == null || val.length < 6) ? 'Short password' : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 24),

                      if (_isLoading)
                        const Center(child: CircularProgressIndicator())
                      else
                        ElevatedButton(
                          onPressed: (!_isEmailMode && !_isOtpSent) ? _sendOTP : _verifyLogin,
                          child: Text(
                            (!_isEmailMode && !_isOtpSent) ? 'Send OTP' : 'Verify & Login',
                          ),
                        ),

                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _isEmailMode = !_isEmailMode;
                                _isOtpSent = false;
                              });
                            },
                            child: Text(_isEmailMode ? 'Use Mobile OTP' : 'Use Email / Password'),
                          ),
                          TextButton(
                            onPressed: () {},
                            child: const Text('Forgot Password?'),
                          ),
                        ],
                      ),

                      const Divider(height: 32),

                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emergencyRed,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _guestAccess,
                        icon: const Icon(Icons.warning_amber_rounded),
                        label: const Text('BYPASS LOGIN - GUEST SOS'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
