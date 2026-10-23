import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'gabay_audio.dart';

/// Uses an installed, offline Android voice. Does not call a paid speech service.
class GabaySpeech {
  static const channel = MethodChannel('ph.edulearn/gabay_speech');
  static GabaySpeech? _active;
  static bool _attached = false;
  static int _sequence = 0;
  final playing = ValueNotifier(false);
  final GabayAudio _audio;
  final Future<List<dynamic>> Function()? _clipLoader;
  bool _disposed = false;
  int _generation = 0;
  final source = ValueNotifier('device');
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  GabaySpeech({GabayAudio? audio, Future<List<dynamic>> Function()? clipLoader})
    : _audio = audio ?? GabayAudio(),
      _clipLoader = clipLoader {
    _audio.playing.addListener(_recordingState);
    if (supported && !_attached) {
      _attached = true;
      channel.setMethodCallHandler((call) async {
        final owner = _active;
        if (call.method == 'speechState' &&
            owner != null &&
            !owner._disposed &&
            owner.source.value == 'device') {
          owner.playing.value = call.arguments == true;
        }
      });
    }
  }
  void _recordingState() {
    if (!_disposed && source.value == 'recording') {
      playing.value = _audio.playing.value;
    }
  }

  Future<void> read(
    String text, {
    bool english = false,
    bool slow = false,
    String? language,
  }) async {
    final request = ++_sequence;
    await stop();
    if (_disposed) return;
    final token = _generation;
    if (_active != null && _active != this) await _active!.stop();
    final locale = language ?? (english ? 'en-US' : 'fil-PH');
    // Exact text+locale matching prevents stale recordings after teacher edits.
    final List<dynamic> clips;
    if (_clipLoader != null) {
      clips = await _clipLoader();
    } else {
      final bytes = await rootBundle.load('assets/audio/gabay/narrations.json');
      clips =
          jsonDecode(
                utf8.decode(
                  bytes.buffer.asUint8List(
                    bytes.offsetInBytes,
                    bytes.lengthInBytes,
                  ),
                ),
              )['clips']
              as List;
    }
    final matches = clips.where(
      (c) => c['text'] == text && c['locale'] == locale,
    );
    if (token != _generation || _disposed || request != _sequence) return;
    _active = this;
    if (matches.isNotEmpty) {
      source.value = 'recording';
      try {
        await _audio.play(matches.first['asset'] as String, slow: slow);
        if (token != _generation || _disposed || request != _sequence) {
          await _audio.stop();
        }
        return;
      } catch (_) {
        await _audio.stop(); // Fall back to an installed voice if a clip fails.
      }
    }
    if (token != _generation || _disposed || request != _sequence) return;
    source.value = 'device';
    if (!supported) {
      throw StateError('Read aloud is available in the Android app.');
    }
    await channel.invokeMethod('read', {
      'text': text,
      'language': locale,
      'rate': slow ? .7 : .9,
    });
  }

  Future<void> stop() async {
    _generation++;
    await _audio.stop();
    if (supported && _active == this) {
      try {
        await channel.invokeMethod('stop');
      } catch (_) {}
    }
    if (_active == this) _active = null;
    if (!_disposed) playing.value = false;
  }

  Future<void> dispose() async {
    await stop();
    _disposed = true;
    _audio.playing.removeListener(_recordingState);
    await _audio.dispose();
    playing.dispose();
    source.dispose();
  }
}
