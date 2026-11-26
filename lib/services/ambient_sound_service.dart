import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum AmbientSoundType {
  none,
  rain,
  lofi,
  brownNoise,
  cafe,
}

extension AmbientSoundTypeX on AmbientSoundType {
  String get displayName {
    switch (this) {
      case AmbientSoundType.none:
        return 'None';
      case AmbientSoundType.rain:
        return 'Rain';
      case AmbientSoundType.lofi:
        return 'Lo-Fi';
      case AmbientSoundType.brownNoise:
        return 'Brown Noise';
      case AmbientSoundType.cafe:
        return 'Cafe';
    }
  }

  String get iconName {
    switch (this) {
      case AmbientSoundType.none:
        return 'speaker_slash';
      case AmbientSoundType.rain:
        return 'cloud_rain';
      case AmbientSoundType.lofi:
        return 'music_note';
      case AmbientSoundType.brownNoise:
        return 'waveform';
      case AmbientSoundType.cafe:
        return 'cup_and_saucer';
    }
  }

  /// High quality, reliable royalty-free ambient audio streams.
  String? get streamUrl {
    switch (this) {
      case AmbientSoundType.none:
        return null;
      case AmbientSoundType.rain:
        return 'https://actions.google.com/sounds/v1/weather/rain_heavy.ogg';
      case AmbientSoundType.lofi:
        return 'https://stream.zeno.fm/f3wvbbqmdg8uv';
      case AmbientSoundType.brownNoise:
        return 'https://actions.google.com/sounds/v1/water/stream_flowing.ogg';
      case AmbientSoundType.cafe:
        return 'https://actions.google.com/sounds/v1/ambiences/coffee_shop.ogg';
    }
  }
}

/// Service managing looping ambient background soundscapes during focus sessions.
class AmbientSoundService {
  static final AmbientSoundService instance = AmbientSoundService._internal();
  AmbientSoundService._internal();

  AudioPlayer? _player;
  AmbientSoundType _currentType = AmbientSoundType.none;
  double _volume = 0.5;
  bool _isPlaying = false;

  AmbientSoundType get currentType => _currentType;
  double get volume => _volume;
  bool get isPlaying => _isPlaying;

  Future<void> _initPlayerIfNeeded() async {
    if (_player == null) {
      try {
        _player = AudioPlayer();
        await _player!.setReleaseMode(ReleaseMode.loop);
        await _player!.setVolume(_volume);
      } catch (e) {
        debugPrint('AmbientSoundService init error: $e');
      }
    }
  }

  Future<void> setSoundType(AmbientSoundType type) async {
    _currentType = type;
    if (type == AmbientSoundType.none) {
      await stop();
    } else if (_isPlaying) {
      await play();
    }
  }

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    try {
      await _player?.setVolume(_volume);
    } catch (e) {
      debugPrint('AmbientSoundService setVolume error: $e');
    }
  }

  /// Starts or resumes playback of the active soundscape.
  Future<void> play() async {
    if (_currentType == AmbientSoundType.none) return;

    final url = _currentType.streamUrl;
    if (url == null) return;

    try {
      await _initPlayerIfNeeded();
      await _player?.setSourceUrl(url);
      await _player?.resume();
      _isPlaying = true;
    } catch (e) {
      debugPrint('Ambient sound play error (handled gracefully): $e');
      _isPlaying = false;
    }
  }

  /// Pauses the ambient soundscape (e.g. during breaks or timer pause).
  Future<void> pause() async {
    if (!_isPlaying) return;
    try {
      await _player?.pause();
      _isPlaying = false;
    } catch (e) {
      debugPrint('Ambient sound pause error: $e');
    }
  }

  /// Stops playback.
  Future<void> stop() async {
    try {
      await _player?.stop();
      _isPlaying = false;
    } catch (e) {
      debugPrint('Ambient sound stop error: $e');
    }
  }

  void dispose() {
    _player?.dispose();
    _player = null;
  }
}
