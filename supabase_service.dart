import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'storage_service.dart';

class SupabaseService {
  static final SupabaseService instance = SupabaseService._internal();
  SupabaseService._internal();

  bool _initialized = false;
  bool get isInitialized => _initialized;

  String? _activeAnonKey;
  String get activeAnonKey => _activeAnonKey ?? defaultAnonKey;

  /// Default public anon key placeholder; pass via --dart-define=SUPABASE_ANON_KEY=...
  static const String defaultAnonKey = 'sb_publishable_YOUR_SUPABASE_ANON_KEY';

  /// Validates whether a given key is a secret service_role key.
  /// The secret service_role key must NEVER be used to initialize client-side Supabase SDK.
  static bool isServiceRoleKey(String? key) {
    if (key == null || key.trim().isEmpty) return false;
    final clean = key.trim();
    if (clean.toLowerCase().contains('service_role')) return true;
    try {
      final parts = clean.split('.');
      if (parts.length == 3) {
        final normalized = base64Url.normalize(parts[1]);
        final decoded = utf8.decode(base64Url.decode(normalized));
        if (decoded.contains('"role":"service_role"') ||
            decoded.contains('"role": "service_role"')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Checks whether a key is a valid public anon or publishable key.
  static bool isPublicAnonKey(String? key) {
    if (key == null || key.trim().isEmpty) return false;
    if (isServiceRoleKey(key)) return false;
    final clean = key.trim();
    // Modern Supabase publishable keys start with 'sb_publishable_' or 'sbp_'
    if (clean.startsWith('sb_publishable_') || clean.startsWith('sbp_')) return true;
    // Standard Supabase anon keys are JWTs with role 'anon'
    try {
      final parts = clean.split('.');
      if (parts.length == 3) {
        final normalized = base64Url.normalize(parts[1]);
        final decoded = utf8.decode(base64Url.decode(normalized));
        if (decoded.contains('"role":"anon"') ||
            decoded.contains('"role": "anon"')) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Reset initialized state for testing
  void resetForTesting() {
    _initialized = false;
  }

  /// Sets or updates the active public anon key at runtime and persists it
  static void setAnonKey(String key, {bool persist = true}) {
    final clean = key.trim();
    if (clean.isNotEmpty) {
      if (isServiceRoleKey(clean)) {
        debugPrint("⚠️ [SupabaseService] Cannot use service_role key as anon key.");
        return;
      }
      instance._activeAnonKey = clean;
      if (persist) {
        SharedPreferences.getInstance().then((prefs) {
          prefs.setString('custom_supabase_anon_key', clean);
        }).catchError((_) {});
      }
      // Re-configure active Supabase client for storage calls
      try {
        final targetUrl = StorageService.supabaseProjectUrl;
        StorageService.customSupabaseClient = SupabaseClient(
          targetUrl,
          clean,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
      } catch (e) {
        debugPrint('⚠️ [SupabaseService] Error updating customSupabaseClient: $e');
      }
    }
  }

  /// Loads persisted custom anon key from local preferences
  static Future<void> loadPersistedAnonKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedKey = prefs.getString('custom_supabase_anon_key');
      if (savedKey != null && savedKey.trim().isNotEmpty) {
        setAnonKey(savedKey, persist: false);
      }
    } catch (_) {}
  }

  Future<void> initialize({String? customUrl, String? customAnonKey, bool force = false}) async {
    if (_initialized && !force) return;

    try {
      // 1. Resolve and strictly validate public project URL
      final targetUrl = customUrl ?? StorageService.supabaseProjectUrl;
      StorageService.validateSupabaseUrl(targetUrl);

      // 2. Resolve public anon key (never secret service_role key)
      const envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
      var candidateKey = customAnonKey ??
          (_activeAnonKey ?? (envAnonKey.isNotEmpty ? envAnonKey : defaultAnonKey));

      // Strict enforcement: Never use secret service_role key inside initialization
      if (isServiceRoleKey(candidateKey)) {
        print("⚠️ [SupabaseService] Security Warning: Secret service_role key detected. "
            "Supabase client must be initialized strictly with the public anon/publishable key. "
            "Reverting to public anon key.");
        candidateKey = defaultAnonKey;
      }

      final targetAnonKey = candidateKey;

      // 3. Standard initialization strictly using public URL and public anon key
      // without overriding headers or corrupted tokens:
      // await Supabase.initialize(url: 'YOUR_URL', anonKey: 'YOUR_ANON_KEY')
      if (StorageService.isTestMode) {
        await Supabase.initialize(
          url: targetUrl,
          anonKey: targetAnonKey,
          authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
        );
      } else {
        await Supabase.initialize(
          url: targetUrl,
          anonKey: targetAnonKey,
        );
      }
      _activeAnonKey = targetAnonKey;
      _initialized = true;
    } catch (_) {}
  }

  /// Ensures a valid Supabase authentication session is active (such as anonymous sign-in
  /// or verifying existing session) so that authenticated queries can proceed smoothly.
  Future<Session?> ensureValidSession({Map<String, dynamic>? userMetadata}) async {
    if (!_initialized) {
      await initialize();
    }
    try {
      final currentSession = Supabase.instance.client.auth.currentSession;
      if (currentSession != null && !currentSession.isExpired) {
        return currentSession;
      }

      final response = await Supabase.instance.client.auth.signInAnonymously(
        data: userMetadata,
      );
      return response.session;
    } catch (_) {
      try {
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null && !session.isExpired) {
          return session;
        }
        return null;
      } catch (_) {
        return null;
      }
    }
  }

  /// Supabase Auth - Sign In with Email
  Future<User?> signInWithEmail(String email, String password) async {
    if (!_initialized) return null;
    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      return response.user;
    } catch (e) {
      print("Supabase: Login failed: $e");
      rethrow;
    }
  }

  /// Supabase Auth - Sign Up with Email
  Future<User?> signUpWithEmail(String email, String password) async {
    if (!_initialized) return null;
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
      );
      return response.user;
    } catch (e) {
      print("Supabase: Registration failed: $e");
      rethrow;
    }
  }

  /// Supabase Auth - Sign In / Send OTP via Phone
  Future<void> signInWithOtp(String phone) async {
    if (!_initialized) return;
    try {
      await Supabase.instance.client.auth.signInWithOtp(
        phone: phone,
      );
    } catch (e) {
      print("Supabase: Failed to send OTP: $e");
      rethrow;
    }
  }

  /// Supabase Auth - Verify OTP Token
  Future<User?> verifyOTP(String phone, String token) async {
    if (!_initialized) return null;
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );
      return response.user;
    } catch (e) {
      print("Supabase: OTP verification failed: $e");
      rethrow;
    }
  }

  /// Gets currently logged-in user ID
  String? get currentUserId {
    if (!_initialized) return null;
    return Supabase.instance.client.auth.currentUser?.id;
  }

  /// Gets currently logged-in user email/phone
  String? get currentUserEmail {
    if (!_initialized) return null;
    final user = Supabase.instance.client.auth.currentUser;
    return user?.email ?? user?.phone;
  }

  /// Signs out of the current Supabase session
  Future<void> signOut() async {
    if (!_initialized) return;
    await Supabase.instance.client.auth.signOut();
  }

  /// Save user profile details to `profiles` table in Supabase
  Future<bool> saveUserProfile(String userId, Map<String, dynamic> data) async {
    if (!_initialized) return false;
    try {
      print("Supabase: Saving user profile for $userId...");
      await Supabase.instance.client.from('profiles').upsert({
        'id': userId,
        ...data,
      });
      return true;
    } catch (e) {
      print("Supabase: Failed to save user profile (Exception): $e");
      return false;
    }
  }

  /// Save medical report metadata and notes to `medical_reports` table in Supabase
  Future<bool> saveMedicalReport(Map<String, dynamic> reportData) async {
    if (!_initialized) return false;
    try {
      print("Supabase: Saving medical report ${reportData['id']} for user ${reportData['user_id']}...");
      await Supabase.instance.client.from('medical_reports').upsert({
        'id': reportData['id'],
        'user_id': reportData['user_id'],
        'title': reportData['title'],
        'file_name': reportData['file_name'],
        'file_type': reportData['file_type'],
        'notes': reportData['notes'] ?? '',
        'file_size_bytes': reportData['file_size_bytes'] ?? 0,
        'cloud_url': reportData['cloud_url'] ?? '',
        'created_at': reportData['created_at'] ?? DateTime.now().toIso8601String(),
      });
      return true;
    } catch (e) {
      print("Supabase: Failed to save medical report (Exception): $e");
      return false;
    }
  }

  /// Dispatches emergency telemetry securely.
  /// First attempts to call the `sms-dispatcher-webhook` edge function.
  /// If it fails, falls back to directly inserting into the `emergency_requests` table.
  Future<bool> logEmergencyTelemetry(Map<String, dynamic> payload) async {
    if (!_initialized) {
      print("Supabase: Cannot log telemetry because Supabase is not initialized.");
      return false;
    }

    // 1. Attempt to dispatch to the edge function 'sms-dispatcher-webhook'
    try {
      print("Supabase: Attempting to invoke edge function 'sms-dispatcher-webhook'...");
      final response = await Supabase.instance.client.functions.invoke(
        'sms-dispatcher-webhook',
        body: payload,
      );

      if (response.status == 200 || response.status == 201) {
        print("Supabase: Successfully dispatched payload to sms-dispatcher-webhook.");
        return true;
      }
      print("Supabase: Edge function invocation returned status code ${response.status}.");
    } catch (e) {
      print("Supabase: Edge function call failed (Exception): $e");
    }

    // 2. Direct database insert fallback
    try {
      print("Supabase: Attempting fallback direct insert into 'emergency_requests' table...");
      await Supabase.instance.client
          .from('emergency_requests')
          .insert(payload);
      print("Supabase: Successfully inserted record into 'emergency_requests' table.");
      return true;
    } catch (e) {
      print("Supabase: Direct database insert failed (Exception): $e");
    }

    return false;
  }
}

