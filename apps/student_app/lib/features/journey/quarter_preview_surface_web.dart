import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'quarter_preview_bridge.dart';

class QuarterPreviewSurface extends StatefulWidget {
  const QuarterPreviewSurface({
    super.key,
    required this.bridge,
    required this.onMessage,
    this.entrypoint = 'index.html',
  });
  final QuarterPreviewBridge bridge;
  final String entrypoint;
  final QuarterPreviewMessage onMessage;
  @override
  State<QuarterPreviewSurface> createState() => _QuarterPreviewSurfaceState();
}

class _QuarterPreviewSurfaceState extends State<QuarterPreviewSurface> {
  static int counter = 0;
  late final String viewType = 'quarter-preview-surface-${counter++}';
  late final web.HTMLIFrameElement frame;
  late final JSFunction handler;
  @override
  void initState() {
    super.initState();
    frame = web.HTMLIFrameElement()
      ..src = 'assets/assets/village/previews/${widget.entrypoint}'
      ..title = widget.entrypoint == 'character.html'
          ? 'Character in a 3D environment'
          : 'Rotate the quarter map';
    frame.style
      ..width = '100%'
      ..height = '100%'
      ..border = '0';
    handler = ((web.Event event) {
      final e = event as web.MessageEvent;
      if (e.origin != Uri.base.origin ||
          e.source != frame.contentWindow ||
          !e.data.isA<JSString>()) {
        return;
      }
      try {
        final data = jsonDecode((e.data as JSString).toDart);
        if (data is Map<String, dynamic> && mounted) widget.onMessage(data);
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', handler);
    widget.bridge.sender = (data) => frame.contentWindow?.postMessage(
      jsonEncode(data).toJS,
      Uri.base.origin.toJS,
    );
    ui_web.platformViewRegistry.registerViewFactory(viewType, (_) => frame);
  }

  @override
  void dispose() {
    widget.bridge.sender = null;
    web.window.removeEventListener('message', handler);
    frame.src = 'about:blank';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: viewType);
}
