import 'dart:async';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';
import 'tts_service.dart';

/// Service managing loud audible emergency sirens, priority-based hardware vibration,
/// and live emergency alarm dispatch across both Hospital Responders and Personal Contacts.
class EmergencyAlarmService {
  static final EmergencyAlarmService instance = EmergencyAlarmService._internal();
  EmergencyAlarmService._internal() {
    _initAudioPlayer();
  }

  AudioPlayer? _audioPlayer;
  bool _isPlayingAudio = false;
  bool _isVibrating = false;

  /// Holds the currently active emergency alert payload triggering the siren
  final ValueNotifier<Map<String, dynamic>?> activeEmergencyAlertNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);

  /// Whether the alarm is currently sounding / vibrating
  bool get isAlarmActive => activeEmergencyAlertNotifier.value != null;
  bool get isAudioPlaying => _isPlayingAudio;
  bool get isVibrating => _isVibrating;

  /// Initializes the local AudioPlayer instance safely
  void _initAudioPlayer() {
    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) return;

    try {
      _audioPlayer = AudioPlayer();
      _audioPlayer?.setReleaseMode(ReleaseMode.loop);
    } catch (e) {
      debugPrint('⚠️ [EmergencyAlarmService] AudioPlayer initialization notice: $e');
    }
  }

  /// Returns the hardware vibration pattern based on emergency severity
  /// Pattern format: [waitMs, vibrateMs, pauseMs, vibrateMs, ...]
  List<int> getVibrationPatternForPriority(String priority) {
    switch (priority.toUpperCase()) {
      case 'RED':
        // Heavy, piercing repeated vibration pattern for critical life threats
        return [0, 800, 300, 800];
      case 'ORANGE':
        // Urgent double-pulse pattern
        return [0, 500, 200, 500];
      case 'YELLOW':
        // Moderate attention pulse
        return [0, 300, 200, 300];
      case 'GREEN':
      default:
        // Single alert buzz
        return [0, 200];
    }
  }

  /// Synthesizes a high-intensity 2-tone PCM WAV siren byte stream (960 Hz / 770 Hz warble)
  /// completely offline without relying on network or missing asset files.
  Uint8List generateSirenWavBytes({
    double durationSeconds = 1.5,
    int sampleRate = 8000,
  }) {
    final int numSamples = (durationSeconds * sampleRate).toInt();
    final int dataSize = numSamples * 2; // 16-bit mono
    final int fileSize = 44 + dataSize;

    final ByteData byteData = ByteData(fileSize);

    // 1. RIFF chunk descriptor
    byteData.setUint8(0, 0x52); // 'R'
    byteData.setUint8(1, 0x49); // 'I'
    byteData.setUint8(2, 0x46); // 'F'
    byteData.setUint8(3, 0x46); // 'F'
    byteData.setUint32(4, fileSize - 8, Endian.little);
    byteData.setUint8(8, 0x57);  // 'W'
    byteData.setUint8(9, 0x41);  // 'A'
    byteData.setUint8(10, 0x56); // 'V'
    byteData.setUint8(11, 0x45); // 'E'

    // 2. "fmt " sub-chunk
    byteData.setUint8(12, 0x66); // 'f'
    byteData.setUint8(13, 0x6D); // 'm'
    byteData.setUint8(14, 0x74); // 't'
    byteData.setUint8(15, 0x20); // ' '
    byteData.setUint32(16, 16, Endian.little); // Subchunk1Size for PCM
    byteData.setUint16(20, 1, Endian.little);  // AudioFormat: PCM = 1
    byteData.setUint16(22, 1, Endian.little);  // NumChannels: 1 (Mono)
    byteData.setUint32(24, sampleRate, Endian.little); // SampleRate
    byteData.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
    byteData.setUint16(32, 2, Endian.little);  // BlockAlign: 2 bytes
    byteData.setUint16(34, 16, Endian.little); // BitsPerSample: 16-bit

    // 3. "data" sub-chunk
    byteData.setUint8(36, 0x64); // 'd'
    byteData.setUint8(37, 0x61); // 'a'
    byteData.setUint8(38, 0x74); // 't'
    byteData.setUint8(39, 0x61); // 'a'
    byteData.setUint32(40, dataSize, Endian.little);

    // Generate dual-frequency warble siren wave (960Hz alternating to 770Hz every 0.25s)
    const double freq1 = 960.0;
    const double freq2 = 770.0;
    const double cycleDuration = 0.25;

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      final bool isToneA = (t % (cycleDuration * 2)) < cycleDuration;
      final double freq = isToneA ? freq1 : freq2;
      final double sample = math.sin(2.0 * math.pi * freq * t);
      final int sample16 = (sample * 30000).toInt().clamp(-32768, 32767);
      byteData.setInt16(44 + i * 2, sample16, Endian.little);
    }

    return byteData.buffer.asUint8List();
  }

  /// Triggers full emergency alarm suite:
  /// 1. Broadcasts alert to UI to show persistent flashing siren overlay
  /// 2. Plays continuous audible siren audio
  /// 3. Executes hardware vibration loop matching priority
  /// 4. Vocalizes vocal dispatch announcement
  Future<void> triggerIncomingEmergencyAlarm(Map<String, dynamic> alertData) async {
    activeEmergencyAlertNotifier.value = alertData;

    final priority = alertData['priority']?.toString().toUpperCase() ?? 'RED';
    final patient = alertData['patient_name']?.toString() ?? alertData['user_id']?.toString() ?? 'Unknown Patient';
    final emergency = alertData['emergency_type']?.toString() ?? 'Emergency';

    debugPrint('🚨 [EmergencyAlarmService] TRIGGERED ALARM ($priority): $patient - $emergency');

    // 1. Start Audio Siren
    await _playSirenAudio();

    // 2. Start Hardware Vibration
    await _startVibration(priority);

    // 3. Vocal Announcement
    final announcement = 'Critical emergency alert! Priority $priority $emergency for $patient. Check map and respond immediately.';
    TTSService.instance.speak(announcement);
  }

  /// Plays synthesized continuous siren audio loop
  Future<void> _playSirenAudio() async {
    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      _isPlayingAudio = true;
      return;
    }

    try {
      if (_audioPlayer == null) {
        _initAudioPlayer();
      }
      final wavBytes = generateSirenWavBytes();
      await _audioPlayer?.setVolume(1.0);
      await _audioPlayer?.play(BytesSource(wavBytes));
      _isPlayingAudio = true;
    } catch (e) {
      debugPrint('⚠️ [EmergencyAlarmService] Could not play synthesized siren: $e');
    }
  }

  /// Triggers hardware vibration based on priority
  Future<void> _startVibration(String priority) async {
    final isTest = !kIsWeb && io.Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      _isVibrating = true;
      return;
    }

    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        final pattern = getVibrationPatternForPriority(priority);
        final repeatIndex = (priority == 'RED' || priority == 'ORANGE') ? 0 : -1;

        if (await Vibration.hasCustomVibrationsSupport() == true) {
          await Vibration.vibrate(
            pattern: pattern,
            repeat: repeatIndex,
            intensities: [0, 255, 0, 255],
          );
        } else {
          await Vibration.vibrate(pattern: pattern, repeat: repeatIndex);
        }
        _isVibrating = true;
      }
    } catch (e) {
      debugPrint('⚠️ [EmergencyAlarmService] Vibration trigger notice: $e');
    }
  }

  /// Silences the audio and vibration while keeping the triage record in the active queue
  Future<void> silenceAlarm() async {
    debugPrint('🔇 [EmergencyAlarmService] Silencing alarm audio and vibration');
    try {
      await _audioPlayer?.stop();
      _isPlayingAudio = false;
    } catch (_) {}

    try {
      await Vibration.cancel();
      _isVibrating = false;
    } catch (_) {}
  }

  /// Acknowledges the alarm: stops audio, vibration, and closes the flashing siren overlay
  Future<void> acknowledgeAlarm() async {
    debugPrint('✅ [EmergencyAlarmService] Acknowledging and clearing emergency alarm');
    activeEmergencyAlertNotifier.value = null;
    await silenceAlarm();
  }
}
