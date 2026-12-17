import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../database/sync_manager.dart';

enum NetworkStatus { online, offline }

class NetworkService extends ChangeNotifier {
  static final NetworkService instance = NetworkService._internal();
  
  NetworkStatus _status = NetworkStatus.online;
  Timer? _timer;

  NetworkService._internal() {
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (!isTest) {
      _startMonitoring();
    }
  }

  NetworkStatus get status => _status;
  bool get isOnline => _status == NetworkStatus.online;

  void _startMonitoring() {
    // Poll host lookup every 8 seconds (highly reliable way to check true internet in rural areas)
    _timer = Timer.periodic(const Duration(seconds: 8), (timer) async {
      await checkConnection();
    });
    checkConnection();
  }

  Future<void> checkConnection() async {
    final prevStatus = _status;
    try {
      // In web, handle differently, for mobile try direct DNS lookup
      if (kIsWeb) {
        _status = NetworkStatus.online;
      } else {
        final result = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 4));
        if (result.isNotEmpty && result[0].rawAddress.isNotEmpty) {
          _status = NetworkStatus.online;
        } else {
          _status = NetworkStatus.offline;
        }
      }
    } catch (_) {
      _status = NetworkStatus.offline;
    }

    if (prevStatus != _status) {
      notifyListeners();
      if (_status == NetworkStatus.online) {
        // Trigger auto-sync immediately on connection restore
        SyncManager.instance.syncOfflineData();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
