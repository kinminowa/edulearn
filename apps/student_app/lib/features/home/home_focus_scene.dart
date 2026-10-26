import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../journey/quarter_preview_bridge.dart';
import '../journey/quarter_preview_surface.dart';
import 'characters.dart';
import '../gabay/gabay_speech.dart';

/// Shares the existing local Three.js/WebView transport with the map preview.
/// Only the selected hero rotates; its Blender environment stays in place.
class HomeFocusScene extends StatefulWidget {
  const HomeFocusScene({
    super.key,
    required this.character,
    required this.onBackdropTap,
  });
  final HomeCharacter character;
  final VoidCallback onBackdropTap;
  @override
  State<HomeFocusScene> createState() => _HomeFocusSceneState();
}

class _HomeFocusSceneState extends State<HomeFocusScene> {
  final _bridge = QuarterPreviewBridge();
  final _speech = GabaySpeech();
  bool _ready = false, _failed = false, _loaded = false;
  double _angle = 0;
  bool get _supported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  void _configure() {
    setState(() => _loaded = false);
    _bridge.send({
      'type': 'character',
      'id': widget.character.id,
      'name': widget.character.name,
      'reduceMotion': MediaQuery.disableAnimationsOf(context),
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ModalRoute.isCurrentOf(context) ?? true;
    if (_ready) _bridge.send({'type': 'pause', 'value': !active});
    if (!active) unawaited(_speech.stop());
  }

  @override
  void didUpdateWidget(covariant HomeFocusScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.character.id != widget.character.id) {
      _angle = 0;
      if (_ready) _configure();
    }
  }

  void _rotate(double degrees) {
    setState(() => _angle = degrees % 360);
    _bridge.send({'type': 'rotate', 'degrees': _angle});
  }

  Future<void> _sayHello() async {
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    try {
      await _speech.read(
        'Kumusta! Ako si ${widget.character.name}. Tara, matuto.',
        language: 'fil-PH',
      );
    } on PlatformException catch (error) {
      if (error.code != 'voice-unavailable' ||
          !mounted ||
          !(ModalRoute.isCurrentOf(context) ?? true)) {
        return;
      }
      try {
        await _speech.read(
          'Hi! I am ${widget.character.name}. Let us learn together!',
          english: true,
        );
      } catch (_) {
        // Keep the visible greeting if no offline voice is installed.
      }
    } catch (_) {
      // The visible greeting also works on platforms without device speech.
    }
  }

  @override
  void dispose() {
    unawaited(_speech.dispose());
    super.dispose();
  }

  void _receive(Map<String, dynamic> message) {
    switch (message['type']) {
      case 'ready':
        _ready = true;
        _configure();
      case 'hello':
        unawaited(_sayHello());
      case 'loaded':
        if (mounted) {
          setState(() => _loaded = true);
          _bridge.send({
            'type': 'pause',
            'value': !(ModalRoute.isCurrentOf(context) ?? true),
          });
        }
      case 'angle':
        final value = message['degrees'];
        if (value is num && mounted) {
          setState(() => _angle = value.toDouble() % 360);
        }
      case 'error':
        if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: _failed || !_supported
            ? Center(
                child: Text(
                  'The 3D environment is unavailable. Please reopen this view.',
                  textAlign: TextAlign.center,
                ),
              )
            : QuarterPreviewSurface(
                bridge: _bridge,
                onMessage: _receive,
                entrypoint: 'character.html',
              ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Rotate character left',
            onPressed: _loaded ? () => _rotate(_angle - 30) : null,
            icon: const Icon(Icons.rotate_left, color: Color(0xFF1E6B2E)),
          ),
          IconButton(
            tooltip: 'Rotate character right',
            onPressed: _loaded ? () => _rotate(_angle + 30) : null,
            icon: const Icon(Icons.rotate_right, color: Color(0xFF1E6B2E)),
          ),
        ],
      ),
    ],
  );
}
