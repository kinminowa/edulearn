import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class GabayAudio {
  AudioPlayer? _player;
  bool _disposed = false;
  StreamSubscription<PlayerState>? _subscription;
  final playing = ValueNotifier(false);
  Future<void> play(String asset, {bool slow = false}) async {
    if (_disposed) return;
    if (_player == null) {
      _player = AudioPlayer();
      _subscription = _player!.onPlayerStateChanged.listen((state) {
        if (!_disposed) playing.value = state == PlayerState.playing;
      });
    }
    await _player!.stop();
    if (_disposed) return;
    await _player!.setSource(AssetSource(asset));
    if (_disposed) return;
    await _player!.setPlaybackRate(slow ? .75 : 1);
    if (_disposed) return;
    await _player!.resume();
  }

  Future<void> stop() async {
    if (_disposed) return;
    await _player?.stop();
    if (!_disposed) playing.value = false;
  }

  Future<void> dispose() async {
    _disposed = true;
    await _subscription?.cancel();
    await _player?.dispose();
    playing.dispose();
  }
}
