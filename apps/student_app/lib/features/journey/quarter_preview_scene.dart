import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import 'curriculum.dart';
import 'quarter_preview_bridge.dart';
import 'quarter_preview_surface.dart';

class QuarterPreviewScene extends StatefulWidget {
  const QuarterPreviewScene({
    super.key,
    required this.quarter,
    required this.store,
    required this.levels,
    required this.resetVersion,
    required this.onLevel,
    required this.onUnavailable,
  });
  final int quarter, resetVersion;
  final StudentStore store;
  final List<LearningDay> levels;
  final ValueChanged<String> onLevel;
  final VoidCallback onUnavailable;
  @override
  State<QuarterPreviewScene> createState() => _QuarterPreviewSceneState();
}

class _QuarterPreviewSceneState extends State<QuarterPreviewScene> {
  final _bridge = QuarterPreviewBridge();
  bool _ready = false;
  String? _sent;
  Map<String, dynamic> get _configuration => {
    'type': 'configure',
    'quarter': widget.quarter,
    'avatar': widget.store.character.previewMarkerUrl,
    'chapters': [
      for (final day in widget.levels)
        {
          'id': day.id,
          'title': day.title,
          'number':
              widget.store.curriculum!.days.toList().indexWhere(
                (d) => d.id == day.id,
              ) +
              1,
          'active': widget.store.journey!.currentDayId == day.id,
          'status': widget.store.journey!.completed.contains(day.id)
              ? 'complete'
              : widget.store.journey!.unlocked(day.id)
              ? 'unlocked'
              : 'locked',
        },
    ],
  };
  void _configure() {
    final config = _configuration, encoded = jsonEncode(_configuration);
    if (_ready && encoded != _sent) {
      _bridge.send(config);
      _sent = encoded;
    }
  }

  @override
  void didUpdateWidget(covariant QuarterPreviewScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
    if (_ready && widget.resetVersion != oldWidget.resetVersion) {
      _bridge.send({'type': 'reset'});
    }
  }

  void _receive(Map<String, dynamic> data) {
    if (!mounted) return;
    switch (data['type']) {
      case 'ready':
        _ready = true;
        _sent = null;
        _configure();
      case 'chapter':
        final id = data['id'];
        if (id is String && widget.levels.any((d) => d.id == id)) {
          widget.onLevel(id);
        }
      case 'error':
        widget.onUnavailable();
    }
  }

  @override
  Widget build(BuildContext context) =>
      QuarterPreviewSurface(bridge: _bridge, onMessage: _receive);
}
