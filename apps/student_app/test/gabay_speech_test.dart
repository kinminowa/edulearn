import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/features/gabay/gabay_speech.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Mandarin locale and native playback remain owned by the active Gabay screen',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(GabaySpeech.channel, (call) async {
        calls.add(call);
        return null;
      });
      final parent = GabaySpeech(), child = GabaySpeech();
      try {
        await parent.read('Parent evidence', language: 'fil-PH');
        await child.read('普通话词语', language: 'zh-CN');
        expect(
          calls.where((c) => c.method == 'read').last.arguments['language'],
          'zh-CN',
        );
        final done = Completer<void>();
        messenger.handlePlatformMessage(
          'ph.edulearn/gabay_speech',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('speechState', true),
          ),
          (_) => done.complete(),
        );
        await done.future;
        expect(child.playing.value, isTrue);
        expect(parent.playing.value, isFalse);
        final stops = calls.where((c) => c.method == 'stop').length;
        await parent.dispose();
        expect(calls.where((c) => c.method == 'stop').length, stops);
        expect(child.playing.value, isTrue);
        await child.dispose();
        expect(calls.where((c) => c.method == 'stop').length, stops + 1);
      } finally {
        messenger.setMockMethodCallHandler(GabaySpeech.channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
