import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import '../database/db_helper.dart';
import '../database/sync_manager.dart';
import 'network_service.dart';
import 'storage_service.dart';
import 'supabase_service.dart';

/// Background Sync Service
/// Monitors cellular/Wi-Fi connectivity and automatically syncs
/// offline SQLite records (user_profile, reports, emergencies) to Supabase cloud.
class SyncService {
  static final SyncService instance = SyncService._internal();
  SyncService._internal() {
    _initNetworkListener();
  }

  final ValueNotifier<bool> isSyncing = ValueNotifier<bool>(false);
  final ValueNotifier<DateTime?> lastSyncTime = ValueNotifier<DateTime?>(null);
  final ValueNotifier<String> syncStatusMessage = ValueNotifier<String>('Idle');

  void _initNetworkListener() {
    NetworkService.instance.addListener(() {
      if (NetworkService.instance.isOnline) {
        debugPrint('🌐 [SyncService] Network restored. Initiating automatic background sync...');
        syncAllPendingData();
      }
    });
  }

  /// Syncs all unsynced offline records from SQLite to Supabase
  Future<bool> syncAllPendingData() async {
    if (isSyncing.value) return false;
    isSyncing.value = true;
    syncStatusMessage.value = 'Syncing offline records...';

    int syncedCount = 0;

    try {
      final db = DBHelper.instance;

      // 1. Sync User Profiles
      final unsyncedProfiles = await db.getUnsyncedUserProfiles();
      for (final profile in unsyncedProfiles) {
        final userId = profile['user_id']?.toString() ?? '';
        if (userId.isNotEmpty) {
          final success = await SupabaseService.instance.saveUserProfile(userId, profile);
          if (success) {
            await db.markUserProfileSynced(userId);
            syncedCount++;
            debugPrint('✅ [SyncService] Synced user profile: $userId');
          }
        }
      }

      // 2. Sync Medical Reports (Upload file to Storage + save Metadata)
      final unsyncedReports = await db.getUnsyncedReports();
      for (final report in unsyncedReports) {
        final reportId = report['id']?.toString() ?? '';
        final localPath = report['file_path']?.toString() ?? '';
        if (reportId.isNotEmpty) {
          String activeCloudUrl = report['cloud_url']?.toString() ?? '';
          if (localPath.isNotEmpty) {
            final file = io.File(localPath);
            if (file.existsSync()) {
              try {
                final bytes = await file.readAsBytes();
                final uploadedUrl = await StorageService.instance.uploadMedicalReport(
                  userId: report['user_id']?.toString() ?? 'anonymous_patient',
                  fileName: report['file_name'] ?? file.path.split(RegExp(r'[/\\]')).last,
                  bytes: bytes,
                  file: file,
                );
                if (uploadedUrl.isNotEmpty && uploadedUrl.startsWith('http')) {
                  activeCloudUrl = uploadedUrl;
                }
              } catch (e) {
                debugPrint('⚠️ [SyncService] Failed to upload local report file to Supabase: $e');
              }
            }
          }
          final updatedReport = {
            ...report,
            'cloud_url': activeCloudUrl,
          };
          final success = await SupabaseService.instance.saveMedicalReport(updatedReport);
          if (success) {
            await db.markReportSynced(reportId);
            syncedCount++;
            debugPrint('✅ [SyncService] Synced medical report: $reportId');
          }
        }
      }

      // 3. Sync Emergencies (via SyncManager)
      await SyncManager.instance.syncOfflineData();

      lastSyncTime.value = DateTime.now();
      syncStatusMessage.value = syncedCount > 0
          ? 'Synced $syncedCount record(s) successfully'
          : 'All records are up to date';
      return true;
    } catch (e) {
      debugPrint('❌ [SyncService] Background sync encountered an error: $e');
      syncStatusMessage.value = 'Sync failed: $e';
      return false;
    } finally {
      isSyncing.value = false;
    }
  }
}
