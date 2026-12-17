import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/theme/app_theme.dart';
import 'core/database/db_helper.dart';
import 'core/services/supabase_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/offline_ai_agent.dart';
import 'features/emergency/emergency_siren_overlay.dart';
import 'features/auth/registration_screen.dart';
import 'features/dashboards/patient_dashboard.dart';
import 'features/home/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    await Firebase.initializeApp();
    print("Firebase Core initialized successfully.");
  } catch (e) {
    print("Firebase Core initialization failed: $e");
  }

  try {
    await StorageService.loadPersistedProjectUrl();
    await SupabaseService.loadPersistedAnonKey();
  } catch (e) {
    print("StorageService / SupabaseService load persisted config failed: $e");
  }

  try {
    await SupabaseService.instance.initialize();
  } catch (e) {
    print("Supabase initialization failed: $e");
  }

  try {
    await OfflineAiAgent.instance.initialize();
  } catch (e) {
    print("OfflineAiAgent initialization failed: $e");
  }
  
  runApp(const SmartRuralEmergencyApp());
}

class SmartRuralEmergencyApp extends StatelessWidget {
  const SmartRuralEmergencyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: StorageService.navigatorKey,
      title: 'Smart Rural Emergency Healthcare System',
      debugShowCheckedModeBanner: false,
      
      // Accessible modern themes
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      
      builder: (context, child) => EmergencySirenOverlay(
        child: child ?? const SizedBox.shrink(),
      ),
      
      home: const InitialRouterWidget(),
    );
  }
}

/// Dynamic Initial Router Widget:
/// Checks if getDeviceOwner() returns null. If null, displays the RegistrationScreen.
/// Otherwise, routes directly to the registered role's dashboard.
class InitialRouterWidget extends StatelessWidget {
  const InitialRouterWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: DBHelper.instance.getDeviceOwner(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final owner = snapshot.data;

        // If no registered device owner exists, prompt initial manual registration
        if (owner == null) {
          return const RegistrationScreen();
        }

        final role = owner['role']?.toString() ?? 'Patient';

        switch (role) {
          case 'Patient':
            return PatientDashboard(owner: owner);
          case 'ASHA':
            return const HomeScreen(userRole: 'ASHA Worker');
          case 'Hospital_Admin':
            return const HomeScreen(userRole: 'Hospital Admin');
          default:
            return PatientDashboard(owner: owner);
        }
      },
    );
  }
}
