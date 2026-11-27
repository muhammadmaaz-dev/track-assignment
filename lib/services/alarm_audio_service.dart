import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'native_alarm_service.dart';

/// Service responsible for persistent, looping alarm audio playback.
///
/// Features:
/// - Continuous looping audio until explicitly stopped by user.
/// - Android [AudioUsageType.alarm] routing so it sounds through the alarm stream
///   even if the ringer is set to silent/vibrate.
/// - Transient audio focus gain so competing audio is ducked/paused.
/// - Gentle volume ramp-up for pleasant wake-up.
/// - Periodic haptic feedback during ringing.
class AlarmAudioService {
  static final AlarmAudioService instance = AlarmAudioService._internal();
  AlarmAudioService._internal();

  AudioPlayer? _player;
  Timer? _vibrationTimer;
  Timer? _volumeRampTimer;

  final ValueNotifier<bool> isRingingNotifier = ValueNotifier<bool>(false);
  String? _activeTaskId;

  String? get activeTaskId => _activeTaskId;
  bool get isRinging => isRingingNotifier.value;

  /// Starts the alarm sound looping indefinitely.
  Future<void> startAlarm({
    required String taskId,
    String assetPath = 'audio/meow_meow_alarm.mp3',
  }) async {
    // Stop any existing Flutter player first (without killing an active native
    // foreground service if it's what woke us).
    final nativeAlreadyRinging =
        await NativeAlarmService.instance.isNativeAlarmRinging();
    if (nativeAlreadyRinging) {
      _activeTaskId = taskId;
      isRingingNotifier.value = true;
      return;
    }

    await stopAlarm();

    _activeTaskId = taskId;
    isRingingNotifier.value = true;

    try {
      _player = AudioPlayer();

      // Configure audio attributes for alarm behavior across Android and iOS
      final audioContext = AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: true,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.alarm,
          audioFocus: AndroidAudioFocus.gainTransientExclusive,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {
            AVAudioSessionOptions.duckOthers,
          },
        ),
      );

      await _player!.setAudioContext(audioContext);
      await _player!.setReleaseMode(ReleaseMode.loop);
      // Start slightly lower and ramp up smoothly to 1.0
      await _player!.setVolume(0.4);

      await _player!.play(AssetSource(assetPath));

      _startVolumeRamp();
      _startHapticVibration();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AlarmAudioService: Error starting alarm audio: $e');
      }
    }
  }

  /// Gently ramps audio volume from 0.4 to 1.0 over 3 seconds to avoid sudden loud spikes.
  void _startVolumeRamp() {
    _volumeRampTimer?.cancel();
    int step = 0;
    _volumeRampTimer = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      step++;
      final double volume = (0.4 + (step * 0.06)).clamp(0.4, 1.0);
      _player?.setVolume(volume);
      if (step >= 10) {
        timer.cancel();
      }
    });
  }

  /// Periodic haptic feedback while the alarm is ringing.
  void _startHapticVibration() {
    _vibrationTimer?.cancel();
    _triggerHapticPulse();
    _vibrationTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      _triggerHapticPulse();
    });
  }

  void _triggerHapticPulse() {
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  /// Stops the alarm audio, haptics, and resets ringing state.
  Future<void> stopAlarm() async {
    _volumeRampTimer?.cancel();
    _volumeRampTimer = null;

    _vibrationTimer?.cancel();
    _vibrationTimer = null;

    _activeTaskId = null;
    isRingingNotifier.value = false;

    await NativeAlarmService.instance.stopAlarmService();

    final player = _player;
    _player = null;

    if (player != null) {
      try {
        await player.stop();
        await player.dispose();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('AlarmAudioService: Handled player disposal: $e');
        }
      }
    }
  }
}
